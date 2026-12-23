from datetime import datetime, timezone

from fastapi import APIRouter, Depends
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app import stock_service as stock
from app.clock import ClientClock, get_client_clock
from app.database import get_db
from app.deps import get_current_user
from app.health_logic import adherence, todays_doses
from app.models import Appointment, Medication, Notification, User
from app.schemas_health import (
    AppointmentOut,
    DashboardSummary,
    DashboardUser,
    LowStockOut,
    NearestRunOut,
)

router = APIRouter(prefix="/api/dashboard", tags=["dashboard"])


@router.get("/summary", response_model=DashboardSummary)
def dashboard_summary(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> DashboardSummary:
    """Everything the home screen needs in ONE request."""
    doses = todays_doses(db, user.id, clock)
    next_dose = next((d for d in doses if d.status == "pending"), None)

    low_stock = db.scalars(
        select(Medication)
        .where(
            Medication.user_id == user.id,
            Medication.is_active.is_(True),
            Medication.stock_quantity <= Medication.low_stock_threshold,
        )
        .order_by(Medication.stock_quantity, Medication.name)
    ).all()

    appointments = db.scalars(
        select(Appointment)
        .where(
            Appointment.user_id == user.id,
            Appointment.starts_at >= datetime.now(timezone.utc),
        )
        .order_by(Appointment.starts_at)
        .limit(3)
    ).all()

    unread = (
        db.scalar(
            select(func.count())
            .select_from(Notification)
            .where(Notification.user_id == user.id, Notification.is_read.is_(False))
        )
        or 0
    )

    meds = stock.user_medications(db, user.id)
    estimates = stock.estimates_for(db, user.id, meds, clock)
    dated = sorted(
        (m for m in meds if estimates[m.id].run_out_date is not None),
        key=lambda m: (estimates[m.id].run_out_date, m.name.lower()),
    )

    return DashboardSummary(
        user=DashboardUser(id=user.id, full_name=user.full_name),
        date=clock.today,
        adherence=adherence(doses),
        next_dose=next_dose,
        today=doses,
        low_stock=[
            LowStockOut(
                medication_id=m.id,
                name=m.name,
                dosage=m.dosage,
                stock_quantity=m.stock_quantity,
                low_stock_threshold=m.low_stock_threshold,
                stock_unit=m.stock_unit,
                run_out_date=estimates[m.id].run_out_date,
            )
            for m in low_stock
        ],
        nearest_run_out=NearestRunOut(
            medication_id=dated[0].id,
            name=dated[0].name,
            run_out_date=estimates[dated[0].id].run_out_date,
        ) if dated else None,
        upcoming_appointments=[AppointmentOut.model_validate(a) for a in appointments],
        unread_notifications=unread,
    )
