"""Pure-ish business rules shared by the dashboard and medication routers."""
from datetime import datetime, timedelta

from sqlalchemy import or_, select
from sqlalchemy.orm import Session, selectinload

from app.clock import ClientClock
from app.models import DoseLog, Medication, MedicationSchedule, Notification
from app.schemas_health import AdherenceOut, TodayDoseOut

# A dose still counts as "pending" this long after its scheduled time.
MISSED_AFTER = timedelta(minutes=60)


def dose_status(schedule: MedicationSchedule, log: DoseLog | None, clock: ClientClock) -> str:
    if log is not None:
        return log.status
    due = datetime.combine(clock.today, schedule.time_of_day)
    return "missed" if clock.now > due + MISSED_AFTER else "pending"


def to_today_dose(
    med: Medication, schedule: MedicationSchedule, log: DoseLog | None, clock: ClientClock
) -> TodayDoseOut:
    return TodayDoseOut(
        schedule_id=schedule.id,
        medication_id=med.id,
        medication_name=med.name,
        dosage=med.dosage,
        form=med.form,
        time=schedule.time_of_day.strftime("%H:%M"),
        status=dose_status(schedule, log, clock),  # type: ignore[arg-type]
        recorded_at=log.recorded_at if log else None,
    )


def todays_doses(db: Session, user_id, clock: ClientClock) -> list[TodayDoseOut]:
    today = clock.today
    meds = db.scalars(
        select(Medication)
        .options(selectinload(Medication.schedules))
        .where(
            Medication.user_id == user_id,
            Medication.is_active.is_(True),
            Medication.start_date <= today,
            or_(Medication.end_date.is_(None), Medication.end_date >= today),
        )
    ).all()
    logs = {
        log.schedule_id: log
        for log in db.scalars(
            select(DoseLog).where(
                DoseLog.user_id == user_id, DoseLog.scheduled_date == today
            )
        )
    }
    doses = [
        to_today_dose(m, s, logs.get(s.id), clock) for m in meds for s in m.schedules
    ]
    doses.sort(key=lambda d: (d.time, d.medication_name.lower()))
    return doses


def adherence(doses: list[TodayDoseOut]) -> AdherenceOut:
    count = lambda s: sum(1 for d in doses if d.status == s)  # noqa: E731
    total = len(doses)
    taken = count("taken")
    return AdherenceOut(
        total=total,
        taken=taken,
        skipped=count("skipped"),
        missed=count("missed"),
        pending=count("pending"),
        percent=round(100 * taken / total) if total else 0,
    )


def sync_low_stock_notification(db: Session, med: Medication) -> None:
    """Creates at most one notification per low-stock episode."""
    low = med.stock_quantity <= med.low_stock_threshold
    if low and not med.low_stock_notified:
        db.add(
            Notification(
                user_id=med.user_id,
                kind="low_stock",
                title=f"Low stock: {med.name}",
                body=f"Only {med.stock_quantity} left. Time to refill.",
            )
        )
        med.low_stock_notified = True
    elif not low and med.low_stock_notified:
        med.low_stock_notified = False
