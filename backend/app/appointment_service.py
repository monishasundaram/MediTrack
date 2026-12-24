"""Appointment queries and date rules, shared by the router and the dashboard."""
import uuid
from datetime import date, datetime, time, timedelta, timezone

from sqlalchemy import and_, func, or_, select
from sqlalchemy.orm import Session

from app.clock import ClientClock
from app.errors import AppError
from app.health_logic import to_local, to_utc
from app.models import Appointment, User

# Small allowance for the time spent filling in the form.
PAST_GRACE = timedelta(minutes=5)
MAX_AHEAD = timedelta(days=3650)


def _field_error(message: str) -> AppError:
    return AppError(422, "validation_error", message, fields={"starts_at": message})


def check_future(starts_at: datetime) -> None:
    now = datetime.now(timezone.utc)
    if starts_at < now - PAST_GRACE:
        raise _field_error("Choose a date and time in the future.")
    if starts_at > now + MAX_AHEAD:
        raise _field_error("Choose a date within the next 10 years.")


def check_can_complete(starts_at: datetime, clock: ClientClock) -> None:
    if to_local(starts_at, clock).date() > clock.today:
        raise AppError(
            409, "appointment_not_due",
            "A visit can be marked completed only on or after its day.",
        )


def check_not_duplicate(
    db: Session,
    user_id,
    title: str,
    doctor: str,
    starts_at: datetime,
    ignore: uuid.UUID | None = None,
) -> None:
    # Locking the user row makes two identical submissions run one after another.
    db.scalar(select(User.id).where(User.id == user_id).with_for_update())
    query = select(Appointment.id).where(
        Appointment.user_id == user_id,
        Appointment.status == "scheduled",
        Appointment.starts_at == starts_at,
        func.lower(Appointment.title) == title.lower(),
        func.lower(func.coalesce(Appointment.doctor_name, "")) == doctor.lower(),
    )
    if ignore is not None:
        query = query.where(Appointment.id != ignore)
    if db.scalar(query.limit(1)) is not None:
        raise AppError(
            409, "duplicate_appointment", "This appointment has already been saved."
        )


def conditions(
    user_id,
    clock: ClientClock,
    view: str = "all",
    status: str | None = None,
    doctor: str | None = None,
    speciality: str | None = None,
    appointment_type: str | None = None,
    date_from: date | None = None,
    date_to: date | None = None,
) -> list:
    """`upcoming` = still scheduled and not yet started. `history` = the rest:
    completed, cancelled, or scheduled but already past."""
    where = [Appointment.user_id == user_id]
    now = datetime.now(timezone.utc)
    upcoming = and_(Appointment.status == "scheduled", Appointment.starts_at >= now)
    if view == "upcoming":
        where.append(upcoming)
    elif view == "history":
        where.append(or_(Appointment.status != "scheduled", Appointment.starts_at < now))
    if status:
        where.append(Appointment.status == status)
    if doctor and doctor.strip():
        where.append(Appointment.doctor_name.icontains(doctor.strip(), autoescape=True))
    if speciality and speciality.strip():
        where.append(func.lower(Appointment.speciality) == speciality.strip().lower())
    if appointment_type:
        where.append(Appointment.appointment_type == appointment_type)
    if date_from and date_to and date_to < date_from:
        message = "End date cannot be before the start date."
        raise AppError(422, "validation_error", message, fields={"date_to": message})
    # Dates are the caller's local days.
    if date_from:
        where.append(
            Appointment.starts_at >= to_utc(datetime.combine(date_from, time.min), clock)
        )
    if date_to:
        where.append(
            Appointment.starts_at
            < to_utc(datetime.combine(date_to + timedelta(days=1), time.min), clock)
        )
    return where


def page(
    db: Session, where: list, limit: int, offset: int, ascending: bool
) -> tuple[list[Appointment], int]:
    total = db.scalar(select(func.count()).select_from(Appointment).where(*where)) or 0
    order = Appointment.starts_at.asc() if ascending else Appointment.starts_at.desc()
    items = db.scalars(
        select(Appointment)
        .where(*where)
        .order_by(order, Appointment.id)
        .limit(limit)
        .offset(offset)
    ).all()
    return list(items), total
