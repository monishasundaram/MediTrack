"""Appointments. Every query is scoped to the signed-in user; another user's id
looks exactly like a missing one (404). Notes are never written to logs."""
import uuid
from datetime import date

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app import appointment_service as service
from app.clock import ClientClock, get_client_clock
from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.models import Appointment, Notification, User
from app.schemas_appointments import (
    AppointmentCreate,
    AppointmentList,
    AppointmentOut,
    AppointmentStatus,
    AppointmentStatusUpdate,
    AppointmentType,
    AppointmentUpdate,
    SpecialityList,
)

router = APIRouter(prefix="/api/appointments", tags=["appointments"])


def _owned(
    db: Session, user: User, appointment_id: uuid.UUID, lock: bool = False
) -> Appointment:
    query = select(Appointment).where(
        Appointment.id == appointment_id, Appointment.user_id == user.id
    )
    if lock:
        query = query.with_for_update()
    appt = db.scalar(query)
    if appt is None:
        raise AppError(404, "not_found", "Appointment not found.")
    return appt


class Filters:
    def __init__(
        self,
        status_: AppointmentStatus | None = Query(None, alias="status"),
        doctor: str | None = Query(None, max_length=100),
        speciality: str | None = Query(None, max_length=60),
        appointment_type: AppointmentType | None = Query(None, alias="type"),
        on: date | None = Query(None, alias="date"),
        date_from: date | None = None,
        date_to: date | None = None,
        limit: int = Query(20, ge=1, le=50),
        offset: int = Query(0, ge=0),
    ):
        self.values = dict(
            status=status_,
            doctor=doctor,
            speciality=speciality,
            appointment_type=appointment_type,
            date_from=on or date_from,
            date_to=on or date_to,
        )
        self.limit = limit
        self.offset = offset


def _list(
    db: Session, user: User, clock: ClientClock, filters: Filters, view: str
) -> AppointmentList:
    where = service.conditions(user.id, clock, view, **filters.values)
    items, total = service.page(
        db, where, filters.limit, filters.offset, ascending=view == "upcoming"
    )
    return AppointmentList(items=items, count=len(items), total=total)  # type: ignore[arg-type]


@router.post("", response_model=AppointmentOut, status_code=status.HTTP_201_CREATED)
def create_appointment(
    body: AppointmentCreate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Appointment:
    service.check_future(body.starts_at)
    service.check_not_duplicate(
        db, user.id, body.title, body.doctor_name, body.starts_at
    )
    values = body.model_dump()
    minutes = values.pop("reminder_minutes")
    appt = Appointment(user_id=user.id, **values)
    appt.reminder_minutes = minutes
    db.add(appt)
    db.add(
        Notification(
            user_id=user.id,
            kind="appointment",
            title="Appointment added",
            body=f"{body.title} is on your calendar.",
        )
    )
    db.commit()
    db.refresh(appt)
    return appt


@router.get("", response_model=AppointmentList)
def list_appointments(
    filters: Filters = Depends(),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> AppointmentList:
    return _list(db, user, clock, filters, "all")


# NOTE: static paths are declared before "/{appointment_id}".
@router.get("/upcoming", response_model=AppointmentList)
def upcoming_appointments(
    filters: Filters = Depends(),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> AppointmentList:
    return _list(db, user, clock, filters, "upcoming")


@router.get("/history", response_model=AppointmentList)
def appointment_history(
    filters: Filters = Depends(),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> AppointmentList:
    return _list(db, user, clock, filters, "history")


@router.get("/specialities", response_model=SpecialityList)
def specialities(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> SpecialityList:
    """The user's own specialities, for the filter list."""
    rows = db.scalars(
        select(func.min(Appointment.speciality))
        .where(Appointment.user_id == user.id, Appointment.speciality.is_not(None))
        .group_by(func.lower(Appointment.speciality))
        .order_by(func.lower(Appointment.speciality))
    ).all()
    return SpecialityList(items=list(rows))


@router.get("/{appointment_id}", response_model=AppointmentOut)
def get_appointment(
    appointment_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Appointment:
    return _owned(db, user, appointment_id)


@router.patch("/{appointment_id}", response_model=AppointmentOut)
def update_appointment(
    appointment_id: uuid.UUID,
    body: AppointmentUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> Appointment:
    appt = _owned(db, user, appointment_id, lock=True)
    changes = body.model_dump(exclude_unset=True)
    minutes = changes.pop("reminder_minutes", None)
    starts_at = changes.get("starts_at")
    if starts_at is not None and starts_at != appt.starts_at:
        if appt.status == "scheduled":
            service.check_future(starts_at)
        elif appt.status == "completed":
            service.check_can_complete(starts_at, clock)
    if appt.status == "scheduled" and changes.keys() & {"title", "doctor_name", "starts_at"}:
        service.check_not_duplicate(
            db,
            user.id,
            changes.get("title", appt.title),
            changes.get("doctor_name", appt.doctor_name) or "",
            starts_at or appt.starts_at,
            ignore=appt.id,
        )
    for name, value in changes.items():
        setattr(appt, name, value)
    if minutes is not None:
        appt.reminder_minutes = minutes
    appt.updated_at = func.now()
    db.commit()
    db.refresh(appt)
    return appt


@router.patch("/{appointment_id}/status", response_model=AppointmentOut)
def set_status(
    appointment_id: uuid.UUID,
    body: AppointmentStatusUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> Appointment:
    appt = _owned(db, user, appointment_id, lock=True)
    if body.status != appt.status:
        if body.status == "completed":
            service.check_can_complete(appt.starts_at, clock)
        appt.status = body.status
        appt.updated_at = func.now()
    db.commit()
    db.refresh(appt)
    return appt


@router.delete("/{appointment_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_appointment(
    appointment_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Response:
    db.delete(_owned(db, user, appointment_id))
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
