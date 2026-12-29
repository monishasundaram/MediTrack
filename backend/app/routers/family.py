"""Consent-first family sharing and caregiver access.

All authorization is enforced here on the server. Circle membership alone never
exposes a member's medical records: the record owner must separately opt in.
"""
import hashlib
import secrets
import uuid
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, selectinload

from app import appointment_service, stock_service
from app.clock import ClientClock, get_client_clock
from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.schemas_appointments import AppointmentUpdate
from app.schemas_health import MedicationUpdate
from app.models import (
    Appointment, DoseLog, FamilyAuditEvent, FamilyCircle, FamilyDependent,
    FamilyInvitation, FamilyMember, Medication, MedicationSchedule, Notification,
    User, Document,
)
from app.schemas_family import (
    AuditEventOut, CircleCreate, CircleOut, ConsentUpdate, DependentCreate,
    DependentOut, DependentUpdate, InvitationAccept, InvitationCreate,
    InvitationCreated, InvitationOut, MemberOut, MemberPermissionsUpdate,
    SharedAdherenceOut, SharedAppointmentOut, SharedDocumentOut,
    SharedMedicationOut,
)

router = APIRouter(prefix="/api/family", tags=["family"])
_PERMISSION_FIELDS = (
    "can_view_medications", "can_manage_medications",
    "can_view_appointments", "can_manage_appointments",
    "can_view_documents", "can_view_dependents", "can_view_adherence",
)
_SHARE_FIELDS = (
    "share_medications", "share_appointments",
    "share_documents", "share_adherence",
)


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _digest(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def _audit(db: Session, circle_id, actor: User, action: str,
           resource_type: str, resource_id=None, target_user_id=None, **details) -> None:
    # Never put invitation tokens, health values, notes or document names in audit details.
    db.add(FamilyAuditEvent(
        circle_id=circle_id, actor_user_id=actor.id, target_user_id=target_user_id,
        action=action, resource_type=resource_type,
        resource_id=str(resource_id) if resource_id else None, details=details,
    ))


def _active_circle(db: Session, circle_id: uuid.UUID, lock: bool = False) -> FamilyCircle | None:
    """The circle, unless it was deleted. With lock=True the row stays locked
    until commit, so a write cannot slip in while the circle is being deleted."""
    query = select(FamilyCircle).where(
        FamilyCircle.id == circle_id, FamilyCircle.deleted_at.is_(None)
    )
    if lock:
        query = query.with_for_update()
    return db.scalar(query)


def _member(db: Session, circle_id: uuid.UUID, user: User, lock: bool = False) -> FamilyMember:
    # Always lock the circle before anything inside it, to avoid deadlocks.
    if _active_circle(db, circle_id, lock) is None:
        raise AppError(404, "family_not_found", "Family circle not found.")
    query = select(FamilyMember).where(
        FamilyMember.circle_id == circle_id,
        FamilyMember.user_id == user.id,
        FamilyMember.status == "ACTIVE",
    )
    if lock:
        query = query.with_for_update()
    member = db.scalar(query)
    if member is None:
        raise AppError(404, "family_not_found", "Family circle not found.")
    return member


def _owner(db: Session, circle_id: uuid.UUID, user: User, lock: bool = False) -> tuple[FamilyCircle, FamilyMember]:
    circle = _active_circle(db, circle_id, lock)
    if circle is None or circle.owner_user_id != user.id:
        raise AppError(404, "family_not_found", "Family circle not found.")
    return circle, _member(db, circle_id, user, lock=lock)


def _circle_out(db: Session, circle: FamilyCircle, member: FamilyMember) -> dict:
    count = db.scalar(select(func.count()).select_from(FamilyMember).where(
        FamilyMember.circle_id == circle.id, FamilyMember.status == "ACTIVE"
    )) or 0
    return {
        "id": circle.id, "name": circle.name, "role": member.role,
        "member_count": count, "created_at": circle.created_at,
    }


def _invitation_status(invite: FamilyInvitation) -> str:
    if invite.accepted_at:
        return "Accepted"
    if invite.rejected_at:
        return "Rejected"
    if invite.revoked_at:
        return "Revoked"
    expiry = invite.expires_at
    if expiry.tzinfo is None:
        expiry = expiry.replace(tzinfo=timezone.utc)
    if expiry <= _now():
        return "Expired"
    return "Pending"


def _invitation_out(invite: FamilyInvitation) -> dict:
    return {
        "id": invite.id, "email": invite.email, "role": invite.role,
        "status": _invitation_status(invite), "expires_at": invite.expires_at,
        "created_at": invite.created_at,
    }


def _member_out(db: Session, member: FamilyMember) -> dict:
    user = db.get(User, member.user_id)
    return {
        "id": member.id, "user_id": member.user_id,
        "full_name": user.full_name if user else "Unavailable member",
        "email": user.email if user else "",
        **{field: getattr(member, field) for field in (
            "role", "status", *_PERMISSION_FIELDS, *_SHARE_FIELDS, "joined_at"
        )},
    }


def _shared_user_ids(db: Session, circle_id: uuid.UUID, viewer: FamilyMember,
                     category: str) -> list[uuid.UUID]:
    permission = {
        "medications": "can_view_medications",
        "appointments": "can_view_appointments",
        "documents": "can_view_documents",
        "adherence": "can_view_adherence",
    }[category]
    share = {
        "medications": "share_medications",
        "appointments": "share_appointments",
        "documents": "share_documents",
        "adherence": "share_adherence",
    }[category]
    if not getattr(viewer, permission):
        raise AppError(403, "family_permission_denied", "You do not have permission to view this information.")
    members = db.scalars(select(FamilyMember).where(
        FamilyMember.circle_id == circle_id,
        FamilyMember.status == "ACTIVE",
    )).all()
    # A person can always see their own records. Every other member must opt in.
    return [
        m.user_id for m in members
        if m.user_id == viewer.user_id or getattr(m, share)
    ]


def _member_for_user(db: Session, circle_id: uuid.UUID, user_id: uuid.UUID) -> FamilyMember | None:
    return db.scalar(select(FamilyMember).where(
        FamilyMember.circle_id == circle_id,
        FamilyMember.user_id == user_id,
        FamilyMember.status == "ACTIVE",
    ))


@router.post("/circles", response_model=CircleOut, status_code=status.HTTP_201_CREATED)
def create_circle(body: CircleCreate, user: User = Depends(get_current_user),
                  db: Session = Depends(get_db)) -> dict:
    circle = FamilyCircle(owner_user_id=user.id, name=body.name)
    db.add(circle)
    db.flush()
    owner = FamilyMember(
        circle_id=circle.id, user_id=user.id, role="OWNER", status="ACTIVE",
        can_view_medications=True, can_manage_medications=True,
        can_view_appointments=True, can_manage_appointments=True,
        can_view_documents=True, can_view_adherence=True,
    )
    db.add(owner)
    _audit(db, circle.id, user, "circle.created", "circle", circle.id)
    db.commit()
    db.refresh(circle)
    db.refresh(owner)
    return _circle_out(db, circle, owner)


@router.get("/circles", response_model=list[CircleOut])
def list_circles(user: User = Depends(get_current_user),
                 db: Session = Depends(get_db)) -> list[dict]:
    rows = db.execute(
        select(FamilyCircle, FamilyMember)
        .join(FamilyMember, FamilyMember.circle_id == FamilyCircle.id)
        .where(FamilyMember.user_id == user.id, FamilyMember.status == "ACTIVE",
               FamilyCircle.deleted_at.is_(None))
        .order_by(FamilyCircle.created_at.desc())
    ).all()
    return [_circle_out(db, circle, member) for circle, member in rows]


@router.get("/circles/{circle_id}", response_model=CircleOut)
def get_circle(circle_id: uuid.UUID, user: User = Depends(get_current_user),
               db: Session = Depends(get_db)) -> dict:
    member = _member(db, circle_id, user)
    circle = db.get(FamilyCircle, circle_id)
    return _circle_out(db, circle, member)


@router.patch("/circles/{circle_id}", response_model=CircleOut)
def rename_circle(circle_id: uuid.UUID, body: CircleCreate,
                  user: User = Depends(get_current_user),
                  db: Session = Depends(get_db)) -> dict:
    circle, member = _owner(db, circle_id, user, lock=True)
    circle.name = body.name
    circle.updated_at = func.now()
    _audit(db, circle_id, user, "circle.renamed", "circle", circle_id)
    db.commit()
    db.refresh(circle)
    return _circle_out(db, circle, member)


@router.delete("/circles/{circle_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_circle(circle_id: uuid.UUID, user: User = Depends(get_current_user),
                  db: Session = Depends(get_db)) -> Response:
    """Owner only. Marks the circle deleted; nothing is physically removed, so the
    append-only audit trail stays intact. Repeating the request is a no-op."""
    circle = db.scalar(
        select(FamilyCircle).where(FamilyCircle.id == circle_id).with_for_update()
    )
    if circle is None or circle.owner_user_id != user.id:
        raise AppError(404, "family_not_found", "Family circle not found.")
    if circle.deleted_at is None:
        circle.deleted_at = _now()
        _audit(db, circle_id, user, "circle.deleted", "circle", circle_id)
        db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/circles/{circle_id}/invitations", response_model=InvitationCreated,
             status_code=status.HTTP_201_CREATED)
def create_invitation(circle_id: uuid.UUID, body: InvitationCreate,
                      user: User = Depends(get_current_user),
                      db: Session = Depends(get_db)) -> dict:
    circle, _ = _owner(db, circle_id, user, lock=True)
    email = str(body.email).strip().lower()
    existing_user = db.scalar(select(User).where(User.email == email))
    if existing_user and _member_for_user(db, circle_id, existing_user.id):
        raise AppError(409, "already_a_member", "This person is already a member.")
    pending = db.scalars(select(FamilyInvitation).where(
        FamilyInvitation.circle_id == circle_id,
        FamilyInvitation.email == email,
        FamilyInvitation.accepted_at.is_(None),
        FamilyInvitation.rejected_at.is_(None),
        FamilyInvitation.revoked_at.is_(None),
        FamilyInvitation.expires_at > _now(),
    )).first()
    if pending:
        raise AppError(409, "invitation_pending", "A pending invitation already exists for this email.")
    token = secrets.token_urlsafe(32)
    invite = FamilyInvitation(
        circle_id=circle_id, invited_by_user_id=user.id, email=email,
        role=body.role, permissions=body.permissions.model_dump(),
        token_hash=_digest(token), expires_at=_now() + timedelta(hours=body.expires_in_hours),
    )
    db.add(invite)
    if existing_user:
        db.add(Notification(
            user_id=existing_user.id, kind="family",
            title="Family invitation",
            body="You have a family invitation waiting. Open MediTrack to review it.",
        ))
    _audit(db, circle_id, user, "invitation.created", "invitation", invite.id,
           target_user_id=existing_user.id if existing_user else None, role=body.role)
    db.commit()
    db.refresh(invite)
    return {**_invitation_out(invite), "token": token}


@router.get("/circles/{circle_id}/invitations", response_model=list[InvitationOut])
def list_invitations(circle_id: uuid.UUID, user: User = Depends(get_current_user),
                     db: Session = Depends(get_db)) -> list[dict]:
    _owner(db, circle_id, user)
    invites = db.scalars(select(FamilyInvitation).where(
        FamilyInvitation.circle_id == circle_id
    ).order_by(FamilyInvitation.created_at.desc()).limit(100)).all()
    return [_invitation_out(i) for i in invites]


@router.get("/invitations/pending", response_model=list[InvitationOut])
def pending_invitations(user: User = Depends(get_current_user),
                        db: Session = Depends(get_db)) -> list[dict]:
    invites = db.scalars(select(FamilyInvitation).join(
        FamilyCircle, FamilyCircle.id == FamilyInvitation.circle_id
    ).where(
        FamilyCircle.deleted_at.is_(None),
        FamilyInvitation.email == user.email,
        FamilyInvitation.accepted_at.is_(None),
        FamilyInvitation.rejected_at.is_(None),
        FamilyInvitation.revoked_at.is_(None),
        FamilyInvitation.expires_at > _now(),
    ).order_by(FamilyInvitation.created_at.desc()).limit(50)).all()
    return [_invitation_out(i) for i in invites]


def _locked_invitation(db: Session, token: str) -> FamilyInvitation | None:
    """Locks the invitation's circle, then the invitation (same order as revoke)."""
    matches = FamilyInvitation.token_hash == _digest(token)
    circle_id = db.scalar(select(FamilyInvitation.circle_id).where(matches))
    if circle_id is None:
        return None
    _active_circle(db, circle_id, lock=True)
    return db.scalar(select(FamilyInvitation).where(matches).with_for_update())


@router.post("/invitations/accept", response_model=MemberOut)
def accept_invitation(body: InvitationAccept, user: User = Depends(get_current_user),
                      db: Session = Depends(get_db)) -> dict:
    invite = _locked_invitation(db, body.token)
    if invite is None:
        raise AppError(404, "invitation_not_found", "Invitation not found.")
    if invite.email.lower() != user.email.lower():
        raise AppError(403, "invitation_email_mismatch", "Sign in with the email address that received this invitation.")
    if _active_circle(db, invite.circle_id) is None or _invitation_status(invite) != "Pending":
        raise AppError(409, "invitation_not_pending", "This invitation is no longer available.")
    existing = db.scalar(select(FamilyMember).where(
        FamilyMember.circle_id == invite.circle_id,
        FamilyMember.user_id == user.id,
    ).with_for_update())
    if existing is not None and existing.status == "ACTIVE":
        raise AppError(409, "already_a_member", "You are already a member of this circle.")
    grants = invite.permissions or {}
    values = {
        "role": invite.role,
        "status": "ACTIVE",
        **{field: bool(grants.get(field, False)) for field in _PERMISSION_FIELDS},
        "share_medications": body.share_medications,
        "share_appointments": body.share_appointments,
        "share_documents": body.share_documents,
        "share_adherence": body.share_adherence,
        "joined_at": _now(),
    }
    if existing is None:
        member = FamilyMember(
            circle_id=invite.circle_id, user_id=user.id, **values,
        )
        db.add(member)
    else:
        member = existing
        for field, value in values.items():
            setattr(member, field, value)
    invite.accepted_at = _now()
    _audit(db, invite.circle_id, user, "invitation.accepted", "invitation", invite.id)
    db.commit()
    db.refresh(member)
    return _member_out(db, member)


@router.post("/invitations/reject", response_model=InvitationOut)
def reject_invitation(body: InvitationAccept, user: User = Depends(get_current_user),
                      db: Session = Depends(get_db)) -> dict:
    invite = _locked_invitation(db, body.token)
    if invite is None or invite.email.lower() != user.email.lower():
        raise AppError(404, "invitation_not_found", "Invitation not found.")
    if _active_circle(db, invite.circle_id) is None or _invitation_status(invite) != "Pending":
        raise AppError(409, "invitation_not_pending", "This invitation is no longer available.")
    invite.rejected_at = _now()
    _audit(db, invite.circle_id, user, "invitation.rejected", "invitation", invite.id)
    db.commit()
    db.refresh(invite)
    return _invitation_out(invite)


@router.post("/circles/{circle_id}/invitations/{invitation_id}/revoke",
             response_model=InvitationOut)
def revoke_invitation(circle_id: uuid.UUID, invitation_id: uuid.UUID,
                      user: User = Depends(get_current_user),
                      db: Session = Depends(get_db)) -> dict:
    _owner(db, circle_id, user, lock=True)
    invite = db.scalar(select(FamilyInvitation).where(
        FamilyInvitation.id == invitation_id,
        FamilyInvitation.circle_id == circle_id,
    ).with_for_update())
    if invite is None:
        raise AppError(404, "invitation_not_found", "Invitation not found.")
    if _invitation_status(invite) != "Pending":
        raise AppError(409, "invitation_not_pending", "Only pending invitations can be revoked.")
    invite.revoked_at = _now()
    _audit(db, circle_id, user, "invitation.revoked", "invitation", invite.id)
    db.commit()
    db.refresh(invite)
    return _invitation_out(invite)


@router.get("/circles/{circle_id}/members", response_model=list[MemberOut])
def list_members(circle_id: uuid.UUID, limit: int = Query(50, ge=1, le=100),
                 offset: int = Query(0, ge=0),
                 user: User = Depends(get_current_user),
                 db: Session = Depends(get_db)) -> list[dict]:
    _member(db, circle_id, user)
    rows = db.scalars(select(FamilyMember).where(
        FamilyMember.circle_id == circle_id,
        FamilyMember.status == "ACTIVE",
    ).order_by(FamilyMember.joined_at).limit(limit).offset(offset)).all()
    return [_member_out(db, row) for row in rows]


@router.patch("/circles/{circle_id}/members/{member_id}", response_model=MemberOut)
def update_member(circle_id: uuid.UUID, member_id: uuid.UUID,
                  body: MemberPermissionsUpdate,
                  user: User = Depends(get_current_user),
                  db: Session = Depends(get_db)) -> dict:
    _owner(db, circle_id, user, lock=True)
    target = db.scalar(select(FamilyMember).where(
        FamilyMember.id == member_id, FamilyMember.circle_id == circle_id,
        FamilyMember.status == "ACTIVE",
    ).with_for_update())
    if target is None or target.role == "OWNER":
        raise AppError(404, "member_not_found", "Member not found.")
    changes = body.model_dump(exclude_unset=True)
    role = changes.pop("role", None)
    for field in _PERMISSION_FIELDS:
        if field in changes:
            setattr(target, field, changes[field])
    if target.can_manage_medications and not target.can_view_medications:
        raise AppError(422, "invalid_permissions", "Medication management requires medication viewing.")
    if target.can_manage_appointments and not target.can_view_appointments:
        raise AppError(422, "invalid_permissions", "Appointment management requires appointment viewing.")
    if (role or target.role) == "VIEWER" and (
        target.can_manage_medications or target.can_manage_appointments
    ):
        raise AppError(422, "invalid_permissions", "A viewer cannot manage medications or appointments.")
    if role:
        target.role = role
    _audit(db, circle_id, user, "member.permissions_updated", "member",
           target.id, target_user_id=target.user_id, role=target.role)
    db.commit()
    db.refresh(target)
    return _member_out(db, target)


@router.delete("/circles/{circle_id}/members/me", status_code=status.HTTP_204_NO_CONTENT)
def leave_circle(circle_id: uuid.UUID, user: User = Depends(get_current_user),
                 db: Session = Depends(get_db)) -> Response:
    member = _member(db, circle_id, user, lock=True)
    if member.role == "OWNER":
        raise AppError(409, "owner_cannot_leave", "The circle owner must delete the circle or transfer ownership before leaving.")
    member.status = "REMOVED"
    member.share_medications = False
    member.share_appointments = False
    member.share_documents = False
    member.share_adherence = False
    _audit(db, circle_id, user, "member.left", "member", member.id)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)



@router.delete("/circles/{circle_id}/members/{member_id}", status_code=status.HTTP_204_NO_CONTENT)
def remove_member(circle_id: uuid.UUID, member_id: uuid.UUID,
                  user: User = Depends(get_current_user),
                  db: Session = Depends(get_db)) -> Response:
    _owner(db, circle_id, user, lock=True)
    target = db.scalar(select(FamilyMember).where(
        FamilyMember.id == member_id, FamilyMember.circle_id == circle_id,
        FamilyMember.status == "ACTIVE",
    ).with_for_update())
    if target is None or target.role == "OWNER":
        raise AppError(404, "member_not_found", "Member not found.")
    target.status = "REMOVED"
    target.share_medications = False
    target.share_appointments = False
    target.share_documents = False
    target.share_adherence = False
    _audit(db, circle_id, user, "member.removed", "member",
           target.id, target_user_id=target.user_id)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.patch("/circles/{circle_id}/consent", response_model=MemberOut)
def update_consent(circle_id: uuid.UUID, body: ConsentUpdate,
                   user: User = Depends(get_current_user),
                   db: Session = Depends(get_db)) -> dict:
    member = _member(db, circle_id, user, lock=True)
    for field, value in body.model_dump().items():
        setattr(member, field, value)
    _audit(db, circle_id, user, "consent.updated", "member", member.id,
           share_medications=body.share_medications,
           share_appointments=body.share_appointments,
           share_documents=body.share_documents,
           share_adherence=body.share_adherence)
    db.commit()
    db.refresh(member)
    return _member_out(db, member)


@router.post("/circles/{circle_id}/dependents", response_model=DependentOut,
             status_code=status.HTTP_201_CREATED)
def create_dependent(circle_id: uuid.UUID, body: DependentCreate,
                     user: User = Depends(get_current_user),
                     db: Session = Depends(get_db)) -> FamilyDependent:
    _owner(db, circle_id, user, lock=True)
    dependent = FamilyDependent(circle_id=circle_id, created_by_user_id=user.id,
                                **body.model_dump())
    db.add(dependent)
    db.flush()
    _audit(db, circle_id, user, "dependent.created", "dependent", dependent.id)
    db.commit()
    db.refresh(dependent)
    return dependent


@router.get("/circles/{circle_id}/dependents", response_model=list[DependentOut])
def list_dependents(circle_id: uuid.UUID, user: User = Depends(get_current_user),
                    db: Session = Depends(get_db)) -> list[FamilyDependent]:
    member = _member(db, circle_id, user)
    if member.role != "OWNER" and not member.can_view_dependents:
        raise AppError(403, "family_permission_denied", "You do not have permission to view dependent profiles.")
    return list(db.scalars(select(FamilyDependent).where(
        FamilyDependent.circle_id == circle_id
    ).order_by(FamilyDependent.created_at.desc()).limit(100)))


@router.patch("/circles/{circle_id}/dependents/{dependent_id}", response_model=DependentOut)
def update_dependent(circle_id: uuid.UUID, dependent_id: uuid.UUID,
                     body: DependentUpdate, user: User = Depends(get_current_user),
                     db: Session = Depends(get_db)) -> FamilyDependent:
    _owner(db, circle_id, user, lock=True)
    dependent = db.scalar(select(FamilyDependent).where(
        FamilyDependent.id == dependent_id, FamilyDependent.circle_id == circle_id
    ).with_for_update())
    if dependent is None:
        raise AppError(404, "dependent_not_found", "Dependent profile not found.")
    for key, value in body.model_dump(exclude_unset=True).items():
        setattr(dependent, key, value)
    dependent.updated_at = func.now()
    _audit(db, circle_id, user, "dependent.updated", "dependent", dependent.id)
    db.commit()
    db.refresh(dependent)
    return dependent


@router.delete("/circles/{circle_id}/dependents/{dependent_id}",
               status_code=status.HTTP_204_NO_CONTENT)
def delete_dependent(circle_id: uuid.UUID, dependent_id: uuid.UUID,
                     user: User = Depends(get_current_user),
                     db: Session = Depends(get_db)) -> Response:
    _owner(db, circle_id, user, lock=True)
    dependent = db.scalar(select(FamilyDependent).where(
        FamilyDependent.id == dependent_id, FamilyDependent.circle_id == circle_id
    ).with_for_update())
    if dependent is None:
        raise AppError(404, "dependent_not_found", "Dependent profile not found.")
    _audit(db, circle_id, user, "dependent.deleted", "dependent", dependent.id)
    db.delete(dependent)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/circles/{circle_id}/shared/medications",
            response_model=list[SharedMedicationOut])
def shared_medications(circle_id: uuid.UUID, limit: int = Query(50, ge=1, le=100),
                       offset: int = Query(0, ge=0),
                       user: User = Depends(get_current_user),
                       db: Session = Depends(get_db)) -> list[dict]:
    viewer = _member(db, circle_id, user)
    user_ids = _shared_user_ids(db, circle_id, viewer, "medications")
    rows = db.scalars(select(Medication).options(selectinload(Medication.schedules))
        .where(Medication.user_id.in_(user_ids))
        .order_by(Medication.name, Medication.id).limit(limit).offset(offset)).all()
    users = {u.id: u.full_name for u in db.scalars(select(User).where(User.id.in_(user_ids))).all()}
    result = []
    for med in rows:
        source = _member_for_user(db, circle_id, med.user_id)
        if source and (med.user_id == user.id or source.share_medications):
            result.append({
                "id": med.id, "owner_user_id": med.user_id, "owner_name": users.get(med.user_id, ""),
                "name": med.name, "dosage": med.dosage, "form": med.form,
                "instructions": med.instructions, "start_date": med.start_date,
                "end_date": med.end_date, "is_active": med.is_active,
                "schedules": [s.time_of_day.strftime("%H:%M") for s in med.schedules],
            })
    return result


@router.patch("/circles/{circle_id}/shared/medications/{medication_id}")
def manage_shared_medication(circle_id: uuid.UUID, medication_id: uuid.UUID,
                             body: MedicationUpdate,
                             user: User = Depends(get_current_user),
                             db: Session = Depends(get_db)) -> dict:
    viewer = _member(db, circle_id, user, lock=True)
    if viewer.role == "VIEWER" or not viewer.can_manage_medications:
        raise AppError(403, "family_permission_denied", "You do not have permission to manage medications.")
    med = db.scalar(select(Medication).options(selectinload(Medication.schedules)).where(
        Medication.id == medication_id
    ).with_for_update())
    if med is None:
        raise AppError(404, "not_found", "Medication not found.")
    source = _member_for_user(db, circle_id, med.user_id)
    if source is None or (med.user_id != user.id and not source.share_medications):
        raise AppError(404, "not_found", "Medication not found.")
    stock_service.lock(db, med)
    changes = body.model_dump(exclude_unset=True)
    new_times = changes.pop("times", None)
    end_date = changes.get("end_date", med.end_date)
    if end_date is not None and end_date < med.start_date:
        raise AppError(422, "validation_error", "End date cannot be before the start date.")
    new_quantity = changes.pop("stock_quantity", None)
    if changes.get("refill_reminder_time", med.refill_reminder_time) != med.refill_reminder_time:
        med.refill_alert_at = None
    for field, value in changes.items():
        setattr(med, field, value)
    if new_quantity is not None:
        stock_service.set_stock(db, med, new_quantity)
    if new_times is not None:
        wanted = set(new_times)
        for schedule in list(med.schedules):
            if schedule.time_of_day not in wanted:
                med.schedules.remove(schedule)
        have = {s.time_of_day for s in med.schedules}
        for item in sorted(wanted - have):
            med.schedules.append(MedicationSchedule(time_of_day=item))
    med.updated_at = func.now()
    stock_service.sync_alerts(db, med)
    _audit(db, circle_id, user, "shared_medication.updated", "medication",
           med.id, target_user_id=med.user_id)
    db.commit()
    db.refresh(med)
    return {"id": str(med.id), "updated": True}


@router.get("/circles/{circle_id}/shared/appointments",
            response_model=list[SharedAppointmentOut])
def shared_appointments(circle_id: uuid.UUID, limit: int = Query(50, ge=1, le=100),
                        offset: int = Query(0, ge=0),
                        user: User = Depends(get_current_user),
                        db: Session = Depends(get_db)) -> list[dict]:
    viewer = _member(db, circle_id, user)
    user_ids = _shared_user_ids(db, circle_id, viewer, "appointments")
    rows = db.scalars(select(Appointment).where(Appointment.user_id.in_(user_ids))
        .order_by(Appointment.starts_at.desc(), Appointment.id).limit(limit).offset(offset)).all()
    users = {u.id: u.full_name for u in db.scalars(select(User).where(User.id.in_(user_ids))).all()}
    return [{
        "id": a.id, "owner_user_id": a.user_id, "owner_name": users.get(a.user_id, ""),
        "title": a.title, "doctor_name": a.doctor_name, "location": a.location,
        "starts_at": a.starts_at, "speciality": a.speciality,
        "appointment_type": a.appointment_type, "status": a.status,
    } for a in rows if (a.user_id == user.id or (
        (m := _member_for_user(db, circle_id, a.user_id)) is not None and m.share_appointments
    ))]


@router.patch("/circles/{circle_id}/shared/appointments/{appointment_id}")
def manage_shared_appointment(circle_id: uuid.UUID, appointment_id: uuid.UUID,
                              body: AppointmentUpdate,
                              user: User = Depends(get_current_user),
                              db: Session = Depends(get_db),
                              clock: ClientClock = Depends(get_client_clock)) -> dict:
    viewer = _member(db, circle_id, user, lock=True)
    if viewer.role == "VIEWER" or not viewer.can_manage_appointments:
        raise AppError(403, "family_permission_denied", "You do not have permission to manage appointments.")
    appt = db.scalar(select(Appointment).where(
        Appointment.id == appointment_id
    ).with_for_update())
    if appt is None:
        raise AppError(404, "not_found", "Appointment not found.")
    source = _member_for_user(db, circle_id, appt.user_id)
    if source is None or (appt.user_id != user.id and not source.share_appointments):
        raise AppError(404, "not_found", "Appointment not found.")
    changes = body.model_dump(exclude_unset=True)
    minutes = changes.pop("reminder_minutes", None)
    starts_at = changes.get("starts_at")
    if starts_at is not None and starts_at != appt.starts_at:
        if appt.status == "scheduled":
            appointment_service.check_future(starts_at)
        elif appt.status == "completed":
            appointment_service.check_can_complete(starts_at, clock)
    if appt.status == "scheduled" and changes.keys() & {"title", "doctor_name", "starts_at"}:
        appointment_service.check_not_duplicate(
            db, appt.user_id, changes.get("title", appt.title),
            changes.get("doctor_name", appt.doctor_name) or "",
            starts_at or appt.starts_at, ignore=appt.id,
        )
    for key, value in changes.items():
        setattr(appt, key, value)
    if minutes is not None:
        appt.reminder_minutes = minutes
    appt.updated_at = func.now()
    _audit(db, circle_id, user, "shared_appointment.updated", "appointment",
           appt.id, target_user_id=appt.user_id)
    db.commit()
    return {"id": str(appt.id), "updated": True}


@router.get("/circles/{circle_id}/shared/documents",
            response_model=list[SharedDocumentOut])
def shared_documents(circle_id: uuid.UUID, limit: int = Query(50, ge=1, le=100),
                     offset: int = Query(0, ge=0),
                     user: User = Depends(get_current_user),
                     db: Session = Depends(get_db)) -> list[dict]:
    viewer = _member(db, circle_id, user)
    user_ids = _shared_user_ids(db, circle_id, viewer, "documents")
    rows = db.scalars(select(Document).where(Document.user_id.in_(user_ids))
        .order_by(Document.created_at.desc(), Document.id).limit(limit).offset(offset)).all()
    users = {u.id: u.full_name for u in db.scalars(select(User).where(User.id.in_(user_ids))).all()}
    return [{
        "id": d.id, "owner_user_id": d.user_id, "owner_name": users.get(d.user_id, ""),
        "title": d.title, "category": d.category, "content_type": d.content_type,
        "file_size": d.file_size, "created_at": d.created_at,
    } for d in rows if (d.user_id == user.id or (
        (m := _member_for_user(db, circle_id, d.user_id)) is not None and m.share_documents
    ))]


@router.get("/circles/{circle_id}/shared/adherence",
            response_model=list[SharedAdherenceOut])
def shared_adherence(circle_id: uuid.UUID, user: User = Depends(get_current_user),
                     db: Session = Depends(get_db),
                     clock: ClientClock = Depends(get_client_clock)) -> list[dict]:
    viewer = _member(db, circle_id, user)
    user_ids = _shared_user_ids(db, circle_id, viewer, "adherence")
    if not user_ids:
        return []
    users = db.scalars(select(User).where(User.id.in_(user_ids))).all()
    result = []
    today = clock.today
    for person in users:
        total = db.scalar(select(func.count()).select_from(MedicationSchedule)
            .join(Medication, Medication.id == MedicationSchedule.medication_id)
            .where(
                Medication.user_id == person.id, Medication.is_active.is_(True),
                Medication.start_date <= today,
                or_(Medication.end_date.is_(None), Medication.end_date >= today),
            )) or 0
        logs = db.scalars(select(DoseLog).where(
            DoseLog.user_id == person.id, DoseLog.scheduled_date == today
        )).all()
        taken = sum(1 for row in logs if row.status == "taken")
        skipped = sum(1 for row in logs if row.status == "skipped")
        result.append({
            "user_id": person.id, "full_name": person.full_name,
            "scheduled": int(total), "taken": taken, "skipped": skipped,
            "adherence_percent": round((taken / total) * 100, 1) if total else 0.0,
        })
    return result


@router.get("/circles/{circle_id}/audit", response_model=list[AuditEventOut])
def list_audit_events(circle_id: uuid.UUID, limit: int = Query(50, ge=1, le=100),
                      offset: int = Query(0, ge=0),
                      user: User = Depends(get_current_user),
                      db: Session = Depends(get_db)) -> list[FamilyAuditEvent]:
    _owner(db, circle_id, user)
    return list(db.scalars(select(FamilyAuditEvent).where(
        FamilyAuditEvent.circle_id == circle_id
    ).order_by(FamilyAuditEvent.created_at.desc(), FamilyAuditEvent.id)
      .limit(limit).offset(offset)))
