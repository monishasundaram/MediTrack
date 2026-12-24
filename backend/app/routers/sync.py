"""Authenticated, idempotent ingestion for supported offline dose actions."""
import hashlib
import json
import uuid
from typing import Literal

from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.clock import ClientClock, get_client_clock
from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.models import SyncOperation, User
from app.routers.medications import set_dose_status
from app.schemas_health import DoseStatusUpdate

router = APIRouter(prefix="/api/sync", tags=["sync"])


class OfflineDoseAction(BaseModel):
    model_config = ConfigDict(extra="forbid")
    operation_id: uuid.UUID
    type: Literal["dose_status"]
    schedule_id: uuid.UUID
    status: Literal["taken", "skipped"]


class PushRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    operations: list[OfflineDoseAction] = Field(min_length=1, max_length=50)


@router.post("/push")
def push_operations(
    body: PushRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> dict:
    """Apply dose status actions once per user-scoped operation UUID.

    The existing medication handler remains the single source of truth for
    ownership, current-day validation, and stock accounting.
    """
    results = []
    for operation in body.operations:
        payload = {"type": operation.type, "schedule_id": str(operation.schedule_id), "status": operation.status}
        digest = hashlib.sha256(json.dumps(payload, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
        existing = db.scalar(select(SyncOperation).where(
            SyncOperation.user_id == user.id, SyncOperation.operation_id == operation.operation_id
        ))
        if existing is not None:
            if existing.payload_hash != digest:
                results.append({"operation_id": str(operation.operation_id), "status": "conflict", "code": "operation_id_reused"})
            elif existing.status == "applied":
                results.append({"operation_id": str(operation.operation_id), "status": "synced", "result": existing.result})
            elif existing.status == "rejected":
                results.append({"operation_id": str(operation.operation_id), "status": "rejected", "result": existing.result})
            else:
                results.append({"operation_id": str(operation.operation_id), "status": "retry", "code": "operation_in_progress"})
            continue

        receipt = SyncOperation(user_id=user.id, operation_id=operation.operation_id,
            operation_type=operation.type, payload_hash=digest, status="processing", result={})
        db.add(receipt)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            results.append({"operation_id": str(operation.operation_id), "status": "retry", "code": "duplicate_in_flight"})
            continue

        try:
            outcome = set_dose_status(operation.schedule_id, DoseStatusUpdate(status=operation.status), user, db, clock)
            result = {"schedule_id": str(operation.schedule_id), "status": outcome.status, "scheduled_date": str(outcome.scheduled_date)}
            receipt = db.scalar(select(SyncOperation).where(
                SyncOperation.user_id == user.id, SyncOperation.operation_id == operation.operation_id
            ))
            receipt.status = "applied"
            receipt.result = result
            db.commit()
            results.append({"operation_id": str(operation.operation_id), "status": "synced", "result": result})
        except AppError as exc:
            db.rollback()
            receipt = db.scalar(select(SyncOperation).where(
                SyncOperation.user_id == user.id, SyncOperation.operation_id == operation.operation_id
            ))
            if receipt is not None:
                receipt.status = "rejected"
                receipt.result = {"code": exc.code, "message": exc.message}
                db.commit()
            results.append({"operation_id": str(operation.operation_id), "status": "rejected", "code": exc.code, "message": exc.message})
        except Exception:
            db.rollback()
            # Leave the durable receipt as processing. A later client retry is
            # explicitly told to retry; it is never silently marked successful.
            results.append({"operation_id": str(operation.operation_id), "status": "retry", "code": "temporary_failure"})
    return {"items": results, "count": len(results)}
