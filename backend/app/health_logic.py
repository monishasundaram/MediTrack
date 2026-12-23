
"""Pure-ish business rules shared by the dashboard and medication routers.

Scheduling rules (nothing here changes what the user saved):
  * a medicine produces one dose per saved time, every day from its start date
    to its end date (inclusive), while it is active;
  * a dose is pending until MISSED_AFTER past its time (a snooze can extend
    that), then missed. Taken / skipped come only from what the user recorded.
"""
from datetime import date, datetime, time, timedelta, timezone

from sqlalchemy import or_, select
from sqlalchemy.orm import Session, selectinload

from app.clock import ClientClock
from app.models import DoseLog, DoseSnooze, Medication, MedicationSchedule, Notification
from app.schemas_health import AdherenceOut, TodayDoseOut

# A dose still counts as "pending" this long after its scheduled time.
MISSED_AFTER = timedelta(minutes=60)


# ---------------- time helpers ----------------
def period_of(t: time) -> str:
    """Display grouping: morning 05:00-11:59, afternoon 12:00-16:59,
    evening 17:00-20:59, night 21:00-04:59."""
    h = t.hour
    if 5 <= h < 12:
        return "morning"
    if 12 <= h < 17:
        return "afternoon"
    if 17 <= h < 21:
        return "evening"
    return "night"


def to_local(dt: datetime, clock: ClientClock) -> datetime:
    """UTC instant -> the caller's naive wall-clock time."""
    return dt.astimezone(timezone.utc).replace(tzinfo=None) + timedelta(
        minutes=clock.utc_offset
    )


def to_utc(local: datetime, clock: ClientClock) -> datetime:
    """Caller's naive wall-clock time -> UTC instant."""
    return (local - timedelta(minutes=clock.utc_offset)).replace(tzinfo=timezone.utc)


# ---------------- status ----------------
def _status_on(
    day: date,
    schedule: MedicationSchedule,
    log: DoseLog | None,
    snooze: DoseSnooze | None,
    clock: ClientClock,
) -> str:
    if log is not None:
        return log.status
    if day > clock.today:
        return "pending"
    if day < clock.today:
        return "missed"
    deadline = datetime.combine(day, schedule.time_of_day) + MISSED_AFTER
    if snooze is not None:
        deadline = max(deadline, to_local(snooze.snoozed_until, clock))
    return "missed" if clock.now > deadline else "pending"


def dose_status(
    schedule: MedicationSchedule,
    log: DoseLog | None,
    clock: ClientClock,
    snooze: DoseSnooze | None = None,
) -> str:
    return _status_on(clock.today, schedule, log, snooze, clock)


def to_today_dose(
    med: Medication,
    schedule: MedicationSchedule,
    log: DoseLog | None,
    clock: ClientClock,
    snooze: DoseSnooze | None = None,
    day: date | None = None,
) -> TodayDoseOut:
    day = day or clock.today
    return TodayDoseOut(
        schedule_id=schedule.id,
        medication_id=med.id,
        medication_name=med.name,
        dosage=med.dosage,
        form=med.form,
        time=schedule.time_of_day.strftime("%H:%M"),
        status=_status_on(day, schedule, log, snooze, clock),  # type: ignore[arg-type]
        recorded_at=log.recorded_at if log else None,
        scheduled_date=day,
        period=period_of(schedule.time_of_day),  # type: ignore[arg-type]
        snoozed_until=snooze.snoozed_until if snooze else None,
        snooze_count=snooze.snooze_count if snooze else 0,
    )


# ---------------- generating doses ----------------
def doses_for_date(db: Session, user_id, day: date, clock: ClientClock) -> list[TodayDoseOut]:
    """Every dose the user's ACTIVE medicines produce on `day`."""
    meds = db.scalars(
        select(Medication)
        .options(selectinload(Medication.schedules))
        .where(
            Medication.user_id == user_id,
            Medication.is_active.is_(True),
            Medication.start_date <= day,
            or_(Medication.end_date.is_(None), Medication.end_date >= day),
        )
    ).all()
    logs = {
        log.schedule_id: log
        for log in db.scalars(
            select(DoseLog).where(DoseLog.user_id == user_id, DoseLog.scheduled_date == day)
        )
    }
    snoozes = {
        s.schedule_id: s
        for s in db.scalars(
            select(DoseSnooze).where(
                DoseSnooze.user_id == user_id, DoseSnooze.scheduled_date == day
            )
        )
    }
    doses = [
        to_today_dose(m, s, logs.get(s.id), clock, snoozes.get(s.id), day)
        for m in meds
        for s in m.schedules
    ]
    doses.sort(key=lambda d: (d.time, d.medication_name.lower()))
    return doses


def todays_doses(db: Session, user_id, clock: ClientClock) -> list[TodayDoseOut]:
    return doses_for_date(db, user_id, clock.today, clock)


def remind_at(dose: TodayDoseOut, clock: ClientClock) -> datetime:
    """Local wall-clock moment the user should next be reminded."""
    h, m = dose.time.split(":")
    due = datetime.combine(dose.scheduled_date or clock.today, time(int(h), int(m)))
    if dose.snoozed_until is not None:
        return max(due, to_local(dose.snoozed_until, clock))
    return due


def upcoming_doses(
    db: Session, user_id, clock: ClientClock, hours: int
) -> list[TodayDoseOut]:
    """Pending doses whose reminder time is in the future, within `hours`."""
    horizon = clock.now + timedelta(hours=hours)
    found: list[tuple[datetime, TodayDoseOut]] = []
    for offset in range((horizon.date() - clock.today).days + 1):
        day = clock.today + timedelta(days=offset)
        for dose in doses_for_date(db, user_id, day, clock):
            if dose.status != "pending":
                continue
            when = remind_at(dose, clock)
            if clock.now < when <= horizon:
                found.append((when, dose))
    found.sort(key=lambda p: (p[0], p[1].medication_name.lower()))
    return [d for _, d in found]


def history_doses(
    db: Session,
    user_id,
    start: date,
    end: date,
    clock: ClientClock,
    medication_id=None,
) -> list[TodayDoseOut]:
    """Doses whose outcome is known: taken, skipped, or missed. Newest first.

    A missed dose is a scheduled dose with no record once its time has passed.
    Doses of deactivated medicines appear only when they were actually recorded
    (we do not know from when a medicine was inactive)."""
    end = min(end, clock.today)
    if end < start:
        return []
    query = (
        select(Medication)
        .options(selectinload(Medication.schedules))
        .where(
            Medication.user_id == user_id,
            Medication.start_date <= end,
            or_(Medication.end_date.is_(None), Medication.end_date >= start),
        )
    )
    if medication_id is not None:
        query = query.where(Medication.id == medication_id)
    meds = db.scalars(query).all()

    logs = {
        (log.schedule_id, log.scheduled_date): log
        for log in db.scalars(
            select(DoseLog).where(
                DoseLog.user_id == user_id,
                DoseLog.scheduled_date >= start,
                DoseLog.scheduled_date <= end,
            )
        )
    }
    snoozes = {
        (s.schedule_id, s.scheduled_date): s
        for s in db.scalars(
            select(DoseSnooze).where(
                DoseSnooze.user_id == user_id,
                DoseSnooze.scheduled_date >= start,
                DoseSnooze.scheduled_date <= end,
            )
        )
    }

    days = [start + timedelta(days=i) for i in range((end - start).days + 1)]
    items: list[TodayDoseOut] = []
    for med in meds:
        for sched in med.schedules:
            for day in days:
                key = (sched.id, day)
                log = logs.get(key)
                applies = med.start_date <= day and (
                    med.end_date is None or day <= med.end_date
                )
                if log is None and not (applies and med.is_active):
                    continue
                dose = to_today_dose(med, sched, log, clock, snoozes.get(key), day)
                if dose.status != "pending":
                    items.append(dose)
    items.sort(
        key=lambda d: (d.scheduled_date, d.time, d.medication_name.lower()), reverse=True
    )
    return items


# ---------------- adherence ----------------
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
                body=f"Only {med.stock_quantity:g} {med.stock_unit} left. Time to refill.",
            )
        )
        med.low_stock_notified = True
    elif not low and med.low_stock_notified:
        med.low_stock_notified = False
