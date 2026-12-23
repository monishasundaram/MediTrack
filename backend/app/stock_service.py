"""Every stock rule lives here. Routers only look things up and commit.

Rules:
  * callers lock the medicine row (`lock`) before changing its stock, so two
    requests can never both start from the same balance;
  * every change writes a StockTransaction in the same database transaction;
  * stock never goes below zero;
  * nothing here interprets the dosage text: consumption is the number of saved
    dose times multiplied by the user's own "units per dose".
"""
import math
import uuid
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta, timezone

from sqlalchemy import func, select
from sqlalchemy.orm import Session, selectinload

from app.clock import ClientClock
from app.errors import AppError
from app.health_logic import dose_status, sync_low_stock_notification, to_utc
from app.models import (
    DoseLog,
    DoseSnooze,
    Medication,
    Refill,
    StockTransaction,
)
from app.schemas_health import MAX_STOCK

# A medicine that runs out within this many days is "nearly finished".
NEARLY_FINISHED_DAYS = 3
# Beyond this an exact date would be meaningless.
MAX_ESTIMATE_DAYS = 3650


def qty(value: float) -> float:
    return round(float(value), 2) + 0.0


def default_unit(form: str) -> str:
    return {"tablet": "tablets", "capsule": "capsules", "syrup": "ml", "drops": "ml"}.get(
        form, "units"
    )


def deducts_automatically(med: Medication) -> bool:
    # One dose is not "a bottle", so bottles are counted by hand.
    return med.stock_unit != "bottles"


def lock(db: Session, med: Medication) -> None:
    db.refresh(med, with_for_update=True)


def record(
    db: Session, med: Medication, kind: str, change: float, **details
) -> StockTransaction:
    row = StockTransaction(
        user_id=med.user_id,
        medication_id=med.id,
        kind=kind,
        change=qty(change),
        balance_after=qty(med.stock_quantity),
        created_at=datetime.now(timezone.utc),
        **details,
    )
    db.add(row)
    return row


def change_stock(db: Session, med: Medication, delta: float, kind: str, **details) -> None:
    new = qty(med.stock_quantity + delta)
    if new < 0:
        raise AppError(
            409, "refill_in_use",
            "Part of this refill has already been used, so the stock would drop "
            "below zero. Correct the current stock first.",
        )
    if new > MAX_STOCK:
        raise AppError(409, "stock_limit", f"Stock cannot be more than {MAX_STOCK}.")
    change = qty(new - med.stock_quantity)
    if change == 0:
        return
    med.stock_quantity = new
    record(db, med, kind, change, **details)


def set_stock(db: Session, med: Medication, new: float, note: str | None = None) -> None:
    """A manual count by the user."""
    change_stock(db, med, qty(new - med.stock_quantity), "correction", note=note)


def use_dose(db: Session, med: Medication, log: DoseLog, day: date) -> None:
    """Called only when a dose BECOMES taken. Uses what is there, never more."""
    used = 0.0
    if deducts_automatically(med):
        used = qty(min(med.units_per_dose, med.stock_quantity))
    log.deducted = used
    change_stock(db, med, -used, "dose", schedule_id=log.schedule_id, scheduled_date=day)


def return_dose(
    db: Session, med: Medication, schedule_id: uuid.UUID, day: date, used: float
) -> None:
    """Called only when a taken dose stops being taken."""
    used = qty(min(used, MAX_STOCK - med.stock_quantity))
    change_stock(
        db, med, used, "dose_reversal", schedule_id=schedule_id, scheduled_date=day
    )


def is_low(med: Medication) -> bool:
    return med.stock_quantity <= med.low_stock_threshold


def sync_alerts(db: Session, med: Medication) -> None:
    """Call after any change to stock, threshold, settings or active state."""
    sync_low_stock_notification(db, med)
    if not (
        med.is_active
        and med.refill_reminder_enabled
        and med.refill_reminder_time is not None
        and is_low(med)
    ):
        med.refill_alert_at = None


def arm_refill_alerts(db: Session, user_id, clock: ClientClock) -> list[Medication]:
    """Gives each newly-low medicine one alert instant in the caller's time zone
    and returns the alerts that are still in the future."""
    meds = db.scalars(
        select(Medication)
        .where(Medication.user_id == user_id)
        .order_by(Medication.name)
        .with_for_update()
    ).all()
    now = to_utc(clock.now, clock)
    due: list[Medication] = []
    for med in meds:
        sync_alerts(db, med)
        if med.end_date is not None and med.end_date < clock.today:
            continue
        if not (
            med.is_active
            and med.refill_reminder_enabled
            and med.refill_reminder_time is not None
            and is_low(med)
        ):
            continue
        if med.refill_alert_at is None:
            when = datetime.combine(clock.today, med.refill_reminder_time)
            if when <= clock.now:
                when += timedelta(days=1)
            med.refill_alert_at = to_utc(when, clock)
        if med.refill_alert_at > now:
            due.append(med)
    return due


# ---------------- estimates ----------------
@dataclass(frozen=True)
class Estimate:
    # ok | covers_course | long | not_tracked | paused | ended | no_schedule
    status: str
    daily_consumption: float | None = None
    run_out_date: date | None = None
    days_left: int | None = None


def estimate(med: Medication, clock: ClientClock, pending_today: int) -> Estimate:
    """First day on which a scheduled dose can no longer be covered, assuming
    every remaining dose is taken."""
    today = clock.today
    if not deducts_automatically(med):
        return Estimate("not_tracked")
    if not med.schedules:
        return Estimate("no_schedule")
    per_day = len(med.schedules)
    daily = qty(per_day * med.units_per_dose)
    if not med.is_active:
        return Estimate("paused", daily)
    if med.end_date is not None and med.end_date < today:
        return Estimate("ended", daily)

    # Whole doses left, computed in hundredths to avoid float rounding.
    doses = math.floor(round(med.stock_quantity * 100) / round(med.units_per_dose * 100))
    first_day = max(today, med.start_date)
    first_day_doses = pending_today if first_day == today else per_day
    if doses < first_day_doses:
        run_out = first_day
    else:
        full_days = (doses - first_day_doses) // per_day
        if full_days > MAX_ESTIMATE_DAYS:
            return Estimate("covers_course" if med.end_date else "long", daily)
        run_out = first_day + timedelta(days=1 + full_days)

    if med.end_date is not None and run_out > med.end_date:
        return Estimate("covers_course", daily)
    return Estimate("ok", daily, run_out, (run_out - today).days)


def estimates_for(
    db: Session, user_id, meds: list[Medication], clock: ClientClock
) -> dict[uuid.UUID, Estimate]:
    today = clock.today
    logs = {
        log.schedule_id: log
        for log in db.scalars(
            select(DoseLog).where(
                DoseLog.user_id == user_id, DoseLog.scheduled_date == today
            )
        )
    }
    snoozes = {
        s.schedule_id: s
        for s in db.scalars(
            select(DoseSnooze).where(
                DoseSnooze.user_id == user_id, DoseSnooze.scheduled_date == today
            )
        )
    }
    result = {}
    for med in meds:
        pending = sum(
            1
            for s in med.schedules
            if dose_status(s, logs.get(s.id), clock, snoozes.get(s.id)) == "pending"
        )
        result[med.id] = estimate(med, clock, pending)
    return result


def stock_status(med: Medication, est: Estimate) -> str:
    """out | nearly_finished | low | ok"""
    enough_for_one = (
        med.units_per_dose if deducts_automatically(med) else 0.01
    )
    if med.stock_quantity < enough_for_one:
        return "out"
    if est.days_left is not None and est.days_left <= NEARLY_FINISHED_DAYS:
        return "nearly_finished"
    if is_low(med):
        return "low"
    return "ok"


def user_medications(db: Session, user_id) -> list[Medication]:
    return list(
        db.scalars(
            select(Medication)
            .options(selectinload(Medication.schedules))
            .where(Medication.user_id == user_id)
            .order_by(Medication.name)
        )
    )


def total_purchased(db: Session, med: Medication) -> float:
    opening = db.scalar(
        select(func.coalesce(func.sum(StockTransaction.change), 0)).where(
            StockTransaction.medication_id == med.id, StockTransaction.kind == "opening"
        )
    )
    refills = db.scalar(
        select(func.coalesce(func.sum(Refill.quantity), 0)).where(
            Refill.medication_id == med.id
        )
    )
    return qty(float(opening) + float(refills))
