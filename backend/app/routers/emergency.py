"""Emergency contacts and SOS history. Every query filters on the signed-in user.

The server never calls or messages anyone: the phone opens its own dialer or SMS
app, and this API only stores contacts and records what was opened.
"""
import uuid
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, Query, Response
from sqlalchemy import func, select, update
from sqlalchemy.orm import Session

from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.models import EmergencyAlert, EmergencyContact, User
from app.schemas_emergency import (
    AlertIn,
    AlertList,
    AlertOut,
    ContactIn,
    ContactList,
    ContactOut,
)

router = APIRouter(prefix="/api/emergency", tags=["emergency"])

MAX_CONTACTS = 10
MAX_ALERTS_PER_HOUR = 60


def _lock_user(db: Session, user: User) -> None:
    """Serialises one user's contact changes (limit, duplicates, primary)."""
    db.execute(select(User.id).where(User.id == user.id).with_for_update())


def _contacts(db: Session, user: User) -> list[EmergencyContact]:
    return list(
        db.scalars(
            select(EmergencyContact)
            .where(EmergencyContact.user_id == user.id)
            .order_by(
                EmergencyContact.is_primary.desc(),
                EmergencyContact.created_at,
                EmergencyContact.id,
            )
        )
    )


def _owned_contact(db: Session, user: User, contact_id: uuid.UUID) -> EmergencyContact:
    contact = db.scalar(
        select(EmergencyContact).where(
            EmergencyContact.id == contact_id, EmergencyContact.user_id == user.id
        )
    )
    if contact is None:
        raise AppError(404, "not_found", "Contact not found.")
    return contact


def _check_duplicate(others: list[EmergencyContact], phone_key: str) -> None:
    if any(c.phone_key == phone_key for c in others):
        raise AppError(
            409, "duplicate_contact", "This phone number is already saved.",
            fields={"phone_number": "This phone number is already saved."},
        )


def _clear_primary(db: Session, user: User) -> None:
    db.execute(
        update(EmergencyContact)
        .where(EmergencyContact.user_id == user.id, EmergencyContact.is_primary.is_(True))
        .values(is_primary=False)
    )


@router.get("/contacts", response_model=ContactList)
def list_contacts(
    user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> ContactList:
    return ContactList(items=_contacts(db, user))  # type: ignore[arg-type]


@router.post("/contacts", response_model=ContactOut, status_code=201)
def create_contact(
    body: ContactIn,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> EmergencyContact:
    _lock_user(db, user)
    existing = _contacts(db, user)
    if len(existing) >= MAX_CONTACTS:
        raise AppError(409, "contact_limit", f"You can save up to {MAX_CONTACTS} contacts.")
    phone_key = body.phone_number[-10:]
    _check_duplicate(existing, phone_key)
    primary = body.is_primary or not any(c.is_primary for c in existing)
    if primary:
        _clear_primary(db, user)
    contact = EmergencyContact(
        user_id=user.id,
        contact_name=body.contact_name,
        phone_number=body.phone_number,
        phone_key=phone_key,
        relation=body.relationship,
        is_primary=primary,
        is_active=body.is_active,
    )
    db.add(contact)
    db.commit()
    db.refresh(contact)
    return contact


@router.put("/contacts/{contact_id}", response_model=ContactOut)
def update_contact(
    contact_id: uuid.UUID,
    body: ContactIn,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> EmergencyContact:
    _lock_user(db, user)
    contact = _owned_contact(db, user, contact_id)
    phone_key = body.phone_number[-10:]
    _check_duplicate([c for c in _contacts(db, user) if c.id != contact.id], phone_key)
    if body.is_primary and not contact.is_primary:
        _clear_primary(db, user)
    contact.contact_name = body.contact_name
    contact.phone_number = body.phone_number
    contact.phone_key = phone_key
    contact.relation = body.relationship
    # The primary stays primary until another contact is chosen.
    contact.is_primary = body.is_primary or contact.is_primary
    contact.is_active = body.is_active
    db.commit()
    db.refresh(contact)
    return contact


@router.delete("/contacts/{contact_id}", status_code=204)
def delete_contact(
    contact_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Response:
    _lock_user(db, user)
    contact = _owned_contact(db, user, contact_id)
    was_primary = contact.is_primary
    db.delete(contact)
    db.flush()
    if was_primary:
        remaining = _contacts(db, user)
        if remaining:
            remaining[0].is_primary = True
    db.commit()
    return Response(status_code=204)


@router.post("/alerts", response_model=AlertOut, status_code=201)
def create_alert(
    body: AlertIn,
    response: Response,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> EmergencyAlert:
    _lock_user(db, user)
    if body.id is not None:
        existing = db.get(EmergencyAlert, body.id)
        if existing is not None:
            if existing.user_id != user.id:
                raise AppError(409, "alert_id_conflict", "Please try again.")
            response.status_code = 200
            return existing

    now = datetime.now(timezone.utc)
    recent = db.scalar(
        select(func.count())
        .select_from(EmergencyAlert)
        .where(
            EmergencyAlert.user_id == user.id,
            EmergencyAlert.created_at > now - timedelta(hours=1),
        )
    )
    if (recent or 0) >= MAX_ALERTS_PER_HOUR:
        # Only history is limited. Calling and SMS happen on the phone.
        raise AppError(429, "too_many_requests", "Too many records. Try again later.")

    happened = body.created_at
    if happened is None or not now - timedelta(days=30) <= happened <= now:
        happened = now
    alert = EmergencyAlert(
        user_id=user.id,
        created_at=happened,
        **body.model_dump(exclude={"id", "created_at"}),
    )
    if body.id is not None:
        alert.id = body.id
    db.add(alert)
    db.commit()
    db.refresh(alert)
    return alert


@router.get("/alerts", response_model=AlertList)
def list_alerts(
    limit: int = Query(20, ge=1, le=100),
    offset: int = Query(0, ge=0),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AlertList:
    mine = EmergencyAlert.user_id == user.id
    total = db.scalar(select(func.count()).select_from(EmergencyAlert).where(mine)) or 0
    items = db.scalars(
        select(EmergencyAlert)
        .where(mine)
        .order_by(EmergencyAlert.created_at.desc(), EmergencyAlert.id)
        .limit(limit)
        .offset(offset)
    ).all()
    return AlertList(items=items, total=total, limit=limit, offset=offset)  # type: ignore[arg-type]


@router.get("/alerts/{alert_id}", response_model=AlertOut)
def read_alert(
    alert_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> EmergencyAlert:
    alert = db.scalar(
        select(EmergencyAlert).where(
            EmergencyAlert.id == alert_id, EmergencyAlert.user_id == user.id
        )
    )
    if alert is None:
        raise AppError(404, "not_found", "Alert not found.")
    return alert
