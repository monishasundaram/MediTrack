"""Stock, refills and stock history. Every query is scoped to the signed-in
user; another user's id looks exactly like a missing one (404)."""
import uuid
from datetime import date

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session, selectinload

from app import stock_service as stock
from app.clock import ClientClock, get_client_clock
from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.models import Medication, Refill, StockTransaction, User
from app.schemas_health import NearestRunOut
from app.schemas_stock import (
    RefillAlertList,
    RefillAlertOut,
    RefillCreate,
    RefillList,
    RefillOut,
    RefillUpdate,
    StockDetailOut,
    StockItemOut,
    StockList,
    StockUpdate,
    TransactionList,
)

router = APIRouter(prefix="/api/stock", tags=["stock"])


def _owned(db: Session, user: User, med_id: uuid.UUID) -> Medication:
    # Paused medicines still have stock the user can manage.
    med = db.scalar(
        select(Medication)
        .options(selectinload(Medication.schedules))
        .where(Medication.id == med_id, Medication.user_id == user.id)
    )
    if med is None:
        raise AppError(404, "not_found", "Medication not found.")
    return med


def _owned_refill(db: Session, med: Medication, refill_id: uuid.UUID) -> Refill:
    refill = db.scalar(
        select(Refill).where(Refill.id == refill_id, Refill.medication_id == med.id)
    )
    if refill is None:
        raise AppError(404, "not_found", "Refill not found.")
    return refill


def _check_date(value: date, clock: ClientClock) -> None:
    if value > clock.today:
        message = "The refill date cannot be in the future."
        raise AppError(422, "validation_error", message, fields={"refill_date": message})


def _item(med: Medication, est: stock.Estimate) -> dict:
    at = med.refill_reminder_time
    return dict(
        medication_id=med.id,
        name=med.name,
        dosage=med.dosage,
        form=med.form,
        is_active=med.is_active,
        stock_quantity=med.stock_quantity,
        stock_unit=med.stock_unit,
        units_per_dose=med.units_per_dose,
        low_stock_threshold=med.low_stock_threshold,
        status=stock.stock_status(med, est),
        deducts_automatically=stock.deducts_automatically(med),
        estimate_status=est.status,
        daily_consumption=est.daily_consumption,
        run_out_date=est.run_out_date,
        days_left=est.days_left,
        refill_reminder_enabled=med.refill_reminder_enabled,
        refill_reminder_time=None if at is None else at.strftime("%H:%M"),
    )


def _detail(db: Session, user: User, med: Medication, clock: ClientClock) -> StockDetailOut:
    est = stock.estimates_for(db, user.id, [med], clock)[med.id]
    refill_count = db.scalar(
        select(func.count()).select_from(Refill).where(Refill.medication_id == med.id)
    )
    last = db.scalar(
        select(func.max(StockTransaction.created_at)).where(
            StockTransaction.medication_id == med.id
        )
    )
    return StockDetailOut(
        **_item(med, est),
        total_purchased=stock.total_purchased(db, med),
        refill_count=refill_count or 0,
        last_updated_at=last,
    )


@router.get("", response_model=StockList)
def stock_overview(
    low_only: bool = Query(False),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> StockList:
    meds = stock.user_medications(db, user.id)
    estimates = stock.estimates_for(db, user.id, meds, clock)
    items = [StockItemOut(**_item(m, estimates[m.id])) for m in meds]
    # "Low" means an ACTIVE medicine that needs attention.
    low = [i for i in items if i.is_active and i.status != "ok"]
    dated = sorted(
        (i for i in items if i.run_out_date is not None),
        key=lambda i: (i.run_out_date, i.name.lower()),
    )
    nearest = dated[0] if dated else None
    shown = low if low_only else items
    return StockList(
        items=shown,
        count=len(shown),
        low_count=len(low),
        nearest_run_out=None if nearest is None else NearestRunOut(
            medication_id=nearest.medication_id,
            name=nearest.name,
            run_out_date=nearest.run_out_date,
        ),
    )


# POST, not GET: it records when each alert was scheduled.
@router.post("/alerts/sync", response_model=RefillAlertList)
def sync_refill_alerts(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> RefillAlertList:
    due = stock.arm_refill_alerts(db, user.id, clock)
    items = [
        RefillAlertOut(
            medication_id=m.id,
            name=m.name,
            stock_quantity=m.stock_quantity,
            stock_unit=m.stock_unit,
            alert_at=m.refill_alert_at,
        )
        for m in due
    ]
    db.commit()
    return RefillAlertList(items=items)


@router.get("/{med_id}", response_model=StockDetailOut)
def stock_details(
    med_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> StockDetailOut:
    return _detail(db, user, _owned(db, user, med_id), clock)


@router.patch("/{med_id}", response_model=StockDetailOut)
def update_stock(
    med_id: uuid.UUID,
    body: StockUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> StockDetailOut:
    med = _owned(db, user, med_id)
    stock.lock(db, med)
    changes = body.model_dump(exclude_unset=True)
    note = changes.pop("note", None)
    new_quantity = changes.pop("stock_quantity", None)
    if changes.get("refill_reminder_time", med.refill_reminder_time) != med.refill_reminder_time:
        med.refill_alert_at = None  # reschedule at the new time
    for name, value in changes.items():
        setattr(med, name, value)
    if new_quantity is not None:
        stock.set_stock(db, med, new_quantity, note)
    med.updated_at = func.now()
    stock.sync_alerts(db, med)
    db.commit()
    db.refresh(med)
    return _detail(db, user, med, clock)


@router.get("/{med_id}/history", response_model=TransactionList)
def stock_history(
    med_id: uuid.UUID,
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> TransactionList:
    med = _owned(db, user, med_id)
    where = StockTransaction.medication_id == med.id
    total = db.scalar(select(func.count()).select_from(StockTransaction).where(where))
    rows = db.scalars(
        select(StockTransaction)
        .where(where)
        .order_by(StockTransaction.created_at.desc(), StockTransaction.id)
        .limit(limit)
        .offset(offset)
    ).all()
    return TransactionList(items=rows, count=len(rows), total=total or 0)  # type: ignore[arg-type]


@router.get("/{med_id}/refills", response_model=RefillList)
def list_refills(
    med_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> RefillList:
    med = _owned(db, user, med_id)
    rows = db.scalars(
        select(Refill)
        .where(Refill.medication_id == med.id)
        .order_by(Refill.refill_date.desc(), Refill.created_at.desc())
    ).all()
    return RefillList(items=rows, count=len(rows))  # type: ignore[arg-type]


@router.post(
    "/{med_id}/refills", response_model=RefillOut, status_code=status.HTTP_201_CREATED
)
def add_refill(
    med_id: uuid.UUID,
    body: RefillCreate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> Refill:
    med = _owned(db, user, med_id)
    stock.lock(db, med)
    day = body.refill_date or clock.today
    _check_date(day, clock)
    refill = Refill(
        id=uuid.uuid4(),
        user_id=user.id,
        medication_id=med.id,
        quantity=body.quantity,
        refill_date=day,
        notes=body.notes,
    )
    db.add(refill)
    stock.change_stock(db, med, body.quantity, "refill", refill_id=refill.id)
    stock.sync_alerts(db, med)
    db.commit()
    db.refresh(refill)
    return refill


@router.patch("/{med_id}/refills/{refill_id}", response_model=RefillOut)
def edit_refill(
    med_id: uuid.UUID,
    refill_id: uuid.UUID,
    body: RefillUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> Refill:
    med = _owned(db, user, med_id)
    stock.lock(db, med)
    refill = _owned_refill(db, med, refill_id)
    changes = body.model_dump(exclude_unset=True)
    if "refill_date" in changes:
        _check_date(changes["refill_date"], clock)
    delta = stock.qty(changes.get("quantity", refill.quantity) - refill.quantity)
    for name, value in changes.items():
        setattr(refill, name, value)
    # Raises (and nothing is saved) if the stock would become negative.
    stock.change_stock(db, med, delta, "refill_edit", refill_id=refill.id)
    stock.sync_alerts(db, med)
    db.commit()
    db.refresh(refill)
    return refill


@router.delete("/{med_id}/refills/{refill_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_refill(
    med_id: uuid.UUID,
    refill_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Response:
    med = _owned(db, user, med_id)
    stock.lock(db, med)
    refill = _owned_refill(db, med, refill_id)
    stock.change_stock(db, med, -refill.quantity, "refill_delete", refill_id=refill.id)
    db.delete(refill)
    stock.sync_alerts(db, med)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
