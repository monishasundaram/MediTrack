import uuid
from datetime import date

from fastapi import APIRouter, Depends, Response, status
from sqlalchemy import func
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.clock import ClientClock, get_client_clock
from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.health_logic import (
    adherence,
    sync_low_stock_notification,
    to_today_dose,
    todays_doses,
)
from app.models import DoseLog, Medication, MedicationSchedule, User
from app.schemas_health import (
    DoseStatusUpdate,
    MedicationCreate,
    MedicationList,
    MedicationOut,
    MedicationUpdate,
    TodayDoseOut,
    TodayOut,
)

router = APIRouter(prefix="/api/medications", tags=["medications"])


def _owned_medication(db: Session, user: User, med_id: uuid.UUID) -> Medication:
    # Filtering on user_id means another user's id is indistinguishable from a
    # missing one (404, never 403), so existence is not leaked.
    med = db.scalar(
        select(Medication)
        .options(selectinload(Medication.schedules))
        .where(
            Medication.id == med_id,
            Medication.user_id == user.id,
            Medication.is_active.is_(True),
        )
    )
    if med is None:
        raise AppError(404, "not_found", "Medication not found.")
    return med


@router.get("", response_model=MedicationList)
def list_medications(
    user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> MedicationList:
    meds = db.scalars(
        select(Medication)
        .options(selectinload(Medication.schedules))
        .where(Medication.user_id == user.id, Medication.is_active.is_(True))
        .order_by(Medication.name)
    ).all()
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
        schedules=[MedicationSchedule(time_of_day=t) for t in body.times],
    )
    db.add(med)
    sync_low_stock_notification(db, med)
    db.commit()
    db.refresh(med)
    return med


# NOTE: static paths are declared before "/{med_id}".
@router.get("/today", response_model=TodayOut)
def medications_today(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> TodayOut:
    doses = todays_doses(db, user.id, clock)
    return TodayOut(date=clock.today, items=doses, adherence=adherence(doses))


@router.put("/doses/{schedule_id}", response_model=TodayDoseOut)
def set_dose_status(
    schedule_id: uuid.UUID,
    body: DoseStatusUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> TodayDoseOut:
    """Marks today's dose taken / skipped, or back to pending (undo).
    Taking a dose uses one unit of stock; undoing it gives the unit back."""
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
    med = schedule.medication

    log = db.scalar(
        select(DoseLog).where(
            DoseLog.schedule_id == schedule.id, DoseLog.scheduled_date == clock.today
        )
    )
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
    else:
        log.status = new

    if new == "taken" and previous != "taken":
        med.stock_quantity = max(0, med.stock_quantity - 1)
    elif previous == "taken" and new != "taken":
        med.stock_quantity += 1
    sync_low_stock_notification(db, med)

    db.commit()
    if log is not None:
        db.refresh(log)
    return to_today_dose(med, schedule, log, clock)


@router.get("/{med_id}", response_model=MedicationOut)
def get_medication(
    med_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Medication:
    return _owned_medication(db, user, med_id)


@router.patch("/{med_id}", response_model=MedicationOut)
def update_medication(
    med_id: uuid.UUID,
    body: MedicationUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Medication:
    """Partial update (edit form, or just a stock refill)."""
    med = _owned_medication(db, user, med_id)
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

    for field, value in changes.items():
        setattr(med, field, value)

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
    sync_low_stock_notification(db, med)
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
