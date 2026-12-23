
import uuid
from datetime import date, datetime, time, timedelta, timezone

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy import func
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app import stock_service as stock
from app.clock import ClientClock, get_client_clock
from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.health_logic import (
    adherence,
    dose_status,
    history_doses,
    to_today_dose,
    to_utc,
    todays_doses,
    upcoming_doses,
)
from app.models import DoseLog, DoseSnooze, Medication, MedicationSchedule, User
from app.schemas_health import (
    AdherenceHistoryOut,
    DayAdherenceOut,
    DoseStatusUpdate,
    HistoryOut,
    MedicationCreate,
    MedicationList,
    MedicationOut,
    MedicationUpdate,
    SnoozeOut,
    SnoozeRequest,
    TodayDoseOut,
    TodayOut,
    UpcomingOut,
)

router = APIRouter(prefix="/api/medications", tags=["medications"])

MAX_HISTORY_DAYS = 92


def _owned_medication(
    db: Session, user: User, med_id: uuid.UUID, include_inactive: bool = False
) -> Medication:
    # Filtering on user_id means another user's id is indistinguishable from a
    # missing one (404, never 403), so existence is not leaked.
    query = (
        select(Medication)
        .options(selectinload(Medication.schedules))
        .where(Medication.id == med_id, Medication.user_id == user.id)
    )
    if not include_inactive:
        query = query.where(Medication.is_active.is_(True))
    med = db.scalar(query)
    if med is None:
        raise AppError(404, "not_found", "Medication not found.")
    return med


def _owned_schedule(db: Session, user: User, schedule_id: uuid.UUID) -> MedicationSchedule:
    schedule = db.scalar(
        select(MedicationSchedule)
        .join(Medication, Medication.id == MedicationSchedule.medication_id)
        .where(
            MedicationSchedule.id == schedule_id,
            Medication.user_id == user.id,
            Medication.is_active.is_(True),
        )
    )
    if schedule is None:
        raise AppError(404, "not_found", "Scheduled dose not found.")
    return schedule


@router.get("", response_model=MedicationList)
def list_medications(
    include_inactive: bool = Query(False),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MedicationList:
    query = (
        select(Medication)
        .options(selectinload(Medication.schedules))
        .where(Medication.user_id == user.id)
        .order_by(Medication.name)
    )
    if not include_inactive:
        query = query.where(Medication.is_active.is_(True))
    meds = db.scalars(query).all()
    return MedicationList(items=meds, count=len(meds))  # type: ignore[arg-type]


@router.post("", response_model=MedicationOut, status_code=status.HTTP_201_CREATED)
def create_medication(
    body: MedicationCreate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> Medication:
    med = Medication(
        user_id=user.id,
        name=body.name,
        dosage=body.dosage,
        form=body.form,
        instructions=body.instructions,
        start_date=body.start_date or clock.today,
        end_date=body.end_date,
        stock_quantity=body.stock_quantity,
        low_stock_threshold=body.low_stock_threshold,
        stock_unit=body.stock_unit or stock.default_unit(body.form),
        units_per_dose=body.units_per_dose,
        refill_reminder_enabled=body.refill_reminder_enabled,
        refill_reminder_time=body.refill_reminder_time,
        schedules=[MedicationSchedule(time_of_day=t) for t in body.times],
    )
    db.add(med)
    db.flush()
    stock.record(db, med, "opening", med.stock_quantity)
    stock.sync_alerts(db, med)
    db.commit()
    db.refresh(med)
    return med


# NOTE: every static path below is declared before "/{med_id}".
@router.get("/today", response_model=TodayOut)
def medications_today(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> TodayOut:
    doses = todays_doses(db, user.id, clock)
    return TodayOut(date=clock.today, items=doses, adherence=adherence(doses))


@router.get("/adherence", response_model=AdherenceHistoryOut)
def adherence_history(
    days: int = Query(7, ge=1, le=MAX_HISTORY_DAYS),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> AdherenceHistoryOut:
    """Per-day and overall adherence for the last `days` days (today included).
    Only doses with a known outcome count: taken, skipped, missed. Doses that
    are still pending are left out, so they never lower the percentage."""
    end = clock.today
    start = end - timedelta(days=days - 1)
    items = history_doses(db, user.id, start, end, clock)
    by_day: dict[date, list[TodayDoseOut]] = {}
    for dose in items:
        by_day.setdefault(dose.scheduled_date, []).append(dose)  # type: ignore[arg-type]
    daily = [
        DayAdherenceOut(date=day, **adherence(by_day.get(day, [])).model_dump())
        for day in (start + timedelta(days=i) for i in range(days))
    ]
    return AdherenceHistoryOut(
        days=days, start=start, end=end, summary=adherence(items), items=daily
    )


@router.get("/doses/upcoming", response_model=UpcomingOut)
def upcoming(
    hours: int = Query(24, ge=1, le=336),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> UpcomingOut:
    items = upcoming_doses(db, user.id, clock, hours)
    return UpcomingOut(hours=hours, items=items, count=len(items))


@router.get("/doses/history", response_model=HistoryOut)
def dose_history(
    start: date | None = None,
    end: date | None = None,
    medication_id: uuid.UUID | None = None,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> HistoryOut:
    end = end or clock.today
    start = start or (end - timedelta(days=6))
    if end < start:
        raise AppError(
            422, "validation_error", "End date cannot be before the start date.",
            fields={"end": "End date cannot be before the start date."},
        )
    if (end - start).days + 1 > MAX_HISTORY_DAYS:
        raise AppError(
            422, "validation_error", f"Choose a range of at most {MAX_HISTORY_DAYS} days.",
            fields={"start": f"Choose a range of at most {MAX_HISTORY_DAYS} days."},
        )
    items = history_doses(db, user.id, start, end, clock, medication_id)
    return HistoryOut(
        start=start, end=min(end, clock.today), items=items,
        adherence=adherence(items), count=len(items),
    )


@router.put("/doses/{schedule_id}", response_model=TodayDoseOut)
def set_dose_status(
    schedule_id: uuid.UUID,
    body: DoseStatusUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> TodayDoseOut:
    """Marks today's dose taken / skipped, or back to pending (undo).
    Becoming "taken" uses the medicine's units per dose; leaving "taken" returns
    exactly what that dose used. Skip and snooze never touch stock.
    This only records what the user did; it never suggests a dose."""
    schedule = _owned_schedule(db, user, schedule_id)
    med = schedule.medication
    # One writer at a time per medicine: no duplicate records, no double stock use.
    stock.lock(db, med)

    log = db.scalar(
        select(DoseLog).where(
            DoseLog.schedule_id == schedule.id, DoseLog.scheduled_date == clock.today
        )
    )
    used = log.deducted if log else 0
    previous = log.status if log else None
    new = body.status

    if new == "pending":
        if log is not None:
            db.delete(log)
            log = None
    elif log is None:
        log = DoseLog(
            user_id=user.id,
            schedule_id=schedule.id,
            scheduled_date=clock.today,
            status=new,
        )
        db.add(log)
    elif log.status != new:
        log.status = new
        log.recorded_at = datetime.now(timezone.utc)  # time of the latest action

    if new == "taken" and previous != "taken":
        stock.use_dose(db, med, log, clock.today)
    elif previous == "taken" and new != "taken":
        stock.return_dose(db, med, schedule.id, clock.today, used)
        if log is not None:
            log.deducted = 0
    stock.sync_alerts(db, med)

    db.commit()
    if log is not None:
        db.refresh(log)
    snooze = db.scalar(
        select(DoseSnooze).where(
            DoseSnooze.schedule_id == schedule.id, DoseSnooze.scheduled_date == clock.today
        )
    )
    return to_today_dose(med, schedule, log, clock, snooze)


@router.post("/doses/{schedule_id}/snooze", response_model=SnoozeOut)
def snooze_dose(
    schedule_id: uuid.UUID,
    body: SnoozeRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> SnoozeOut:
    """"Remind me later". Stores only a reminder time; it never creates a dose
    record, and snoozing again just moves that time."""
    schedule = _owned_schedule(db, user, schedule_id)
    med = schedule.medication
    db.refresh(med, with_for_update=True)
    today = clock.today

    if not (med.start_date <= today and (med.end_date is None or med.end_date >= today)):
        raise AppError(409, "not_scheduled_today", "This medicine is not scheduled for today.")

    log = db.scalar(
        select(DoseLog).where(
            DoseLog.schedule_id == schedule.id, DoseLog.scheduled_date == today
        )
    )
    if log is not None:
        raise AppError(
            409, "dose_already_recorded", "This dose is already marked as taken or skipped."
        )
    snooze = db.scalar(
        select(DoseSnooze).where(
            DoseSnooze.schedule_id == schedule.id, DoseSnooze.scheduled_date == today
        )
    )
    if dose_status(schedule, None, clock, snooze) == "missed":
        raise AppError(
            409, "dose_missed",
            "This dose is past its reminder window, so it can no longer be snoozed.",
        )

    until_local = clock.now + timedelta(minutes=body.minutes)
    if until_local >= datetime.combine(today + timedelta(days=1), time.min):
        raise AppError(
            422, "snooze_too_late", "A reminder can only be snoozed within the same day.",
            fields={"minutes": "That would go past midnight."},
        )
    until_utc = to_utc(until_local, clock)

    if snooze is None:
        snooze = DoseSnooze(
            user_id=user.id, schedule_id=schedule.id, scheduled_date=today,
            snoozed_until=until_utc, snooze_count=1,
        )
        db.add(snooze)
    else:
        snooze.snoozed_until = until_utc
        snooze.snooze_count += 1
    db.commit()
    db.refresh(snooze)
    return SnoozeOut(
        schedule_id=schedule.id, scheduled_date=today,
        snoozed_until=snooze.snoozed_until, snooze_count=snooze.snooze_count,
        status="pending",
    )


@router.get("/{med_id}", response_model=MedicationOut)
def get_medication(
    med_id: uuid.UUID,
    include_inactive: bool = Query(False),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Medication:
    return _owned_medication(db, user, med_id, include_inactive)


@router.patch("/{med_id}", response_model=MedicationOut)
def update_medication(
    med_id: uuid.UUID,
    body: MedicationUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Medication:
    """Partial update (edit form). A changed stock figure is logged as a correction."""
    med = _owned_medication(db, user, med_id)
    stock.lock(db, med)
    changes = body.model_dump(exclude_unset=True)
    new_times = changes.pop("times", None)

    end_date = changes.get("end_date", med.end_date)
    if end_date is not None and end_date < med.start_date:
        raise AppError(
            422,
            "validation_error",
            "End date cannot be before the start date.",
            fields={"end_date": "End date cannot be before the start date."},
        )

    new_quantity = changes.pop("stock_quantity", None)
    if changes.get("refill_reminder_time", med.refill_reminder_time) != med.refill_reminder_time:
        med.refill_alert_at = None
    for field, value in changes.items():
        setattr(med, field, value)
    if new_quantity is not None:
        stock.set_stock(db, med, new_quantity)

    if new_times is not None:
        # Keep schedules whose time is unchanged (they own today's dose logs);
        # only removed times lose their history and only new times are added.
        wanted = set(new_times)
        for schedule in list(med.schedules):
            if schedule.time_of_day not in wanted:
                med.schedules.remove(schedule)
        have = {s.time_of_day for s in med.schedules}
        for t in sorted(wanted - have):
            med.schedules.append(MedicationSchedule(time_of_day=t))

    med.updated_at = func.now()
    stock.sync_alerts(db, med)
    db.commit()
    db.refresh(med)
    return med


@router.post("/{med_id}/deactivate", response_model=MedicationOut)
def deactivate_medication(
    med_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Medication:
    """Stops scheduling and reminders but keeps the medicine and its history."""
    med = _owned_medication(db, user, med_id, include_inactive=True)
    med.is_active = False
    med.updated_at = func.now()
    stock.sync_alerts(db, med)
    db.commit()
    db.refresh(med)
    return med


@router.post("/{med_id}/activate", response_model=MedicationOut)
def activate_medication(
    med_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Medication:
    med = _owned_medication(db, user, med_id, include_inactive=True)
    med.is_active = True
    med.updated_at = func.now()
    stock.sync_alerts(db, med)
    db.commit()
    db.refresh(med)
    return med


@router.delete("/{med_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_medication(
    med_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Response:
    med = _owned_medication(db, user, med_id)
    db.delete(med)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
