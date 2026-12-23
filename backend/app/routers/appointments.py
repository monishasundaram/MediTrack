import uuid
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, Response, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.models import Appointment, Notification, User
from app.schemas_health import AppointmentCreate, AppointmentList, AppointmentOut

router = APIRouter(prefix="/api/appointments", tags=["appointments"])


def _owned(db: Session, user: User, appointment_id: uuid.UUID) -> Appointment:
    appt = db.scalar(
        select(Appointment).where(
            Appointment.id == appointment_id, Appointment.user_id == user.id
        )
    )
    if appt is None:
        raise AppError(404, "not_found", "Appointment not found.")
    return appt


@router.post("", response_model=AppointmentOut, status_code=status.HTTP_201_CREATED)
def create_appointment(
    body: AppointmentCreate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Appointment:
    appt = Appointment(
        user_id=user.id,
        title=body.title,
        doctor_name=body.doctor_name,
        location=body.location,
        notes=body.notes,
        starts_at=body.starts_at,
    )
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


@router.get("/upcoming", response_model=AppointmentList)
def upcoming_appointments(
    limit: int = 20,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AppointmentList:
    limit = max(1, min(limit, 50))
    items = db.scalars(
        select(Appointment)
        .where(
            Appointment.user_id == user.id,
            Appointment.starts_at >= datetime.now(timezone.utc),
        )
        .order_by(Appointment.starts_at)
        .limit(limit)
    ).all()
    return AppointmentList(items=items, count=len(items))  # type: ignore[arg-type]


@router.get("/{appointment_id}", response_model=AppointmentOut)
def get_appointment(
    appointment_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Appointment:
    return _owned(db, user, appointment_id)


@router.delete("/{appointment_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_appointment(
    appointment_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Response:
    db.delete(_owned(db, user, appointment_id))
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
