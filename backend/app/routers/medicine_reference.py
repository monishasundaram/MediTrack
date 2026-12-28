"""Authenticated public medicine-reference search endpoints."""

from collections import defaultdict, deque
from threading import Lock
from time import monotonic

from fastapi import APIRouter, Depends, Query

from app.deps import get_current_user
from app.errors import AppError
from app.models import User
from app.medicine_reference.schemas import MedicineSearchOut, MedicineExplanationRequest, MedicineExplanationOut
from app.medicine_reference.explanations import explain_medicine_reference
from app.medicine_reference.service import search_medicine_reference
from app.medicine_reference.safety import get_medicine_safety_information
from app.medicine_reference.schemas import MedicineSafetyOut

router = APIRouter(prefix="/api/medicine-reference", tags=["medicine-reference"])

# Process-local abuse guard. Deployments with multiple workers should also apply
# a shared gateway/API-management rate limit; this intentionally stores no DB data.
_SEARCH_WINDOW_SECONDS = 60.0
_SEARCH_REQUESTS_PER_WINDOW = 30
_SEARCH_REQUESTS: dict[str, deque[float]] = defaultdict(deque)
_SEARCH_LOCK = Lock()


def _enforce_search_rate_limit(user_id: str) -> None:
    now = monotonic()
    with _SEARCH_LOCK:
        attempts = _SEARCH_REQUESTS[user_id]
        while attempts and now - attempts[0] >= _SEARCH_WINDOW_SECONDS:
            attempts.popleft()
        if len(attempts) >= _SEARCH_REQUESTS_PER_WINDOW:
            retry_after = max(1, int(_SEARCH_WINDOW_SECONDS - (now - attempts[0])))
            raise AppError(
                429,
                "rate_limited",
                "Too many medicine searches. Please wait before trying again.",
                headers={"Retry-After": str(retry_after)},
            )
        attempts.append(now)


@router.get("/search", response_model=MedicineSearchOut)
async def search_medicines(
    q: str = Query(
        ...,
        min_length=2,
        max_length=100,
        description="Medicine name, generic name, or brand name",
    ),
    limit: int = Query(10, ge=1, le=10),
    _user: User = Depends(get_current_user),
) -> MedicineSearchOut:
    """Search public reference databases using only the supplied medicine term."""
    cleaned = "".join(ch for ch in q if ch >= " " and ch != "\x7f").strip()
    if len(cleaned) < 2:
        raise AppError(
            422,
            "validation_error",
            "Please enter at least 2 characters for medicine search.",
            fields={"q": "Enter at least 2 non-whitespace characters."},
        )
    _enforce_search_rate_limit(str(_user.id))
    return await search_medicine_reference(cleaned, limit)



@router.post("/explain", response_model=MedicineExplanationOut)
async def explain_medicine(
    payload: MedicineExplanationRequest,
    _user: User = Depends(get_current_user),
) -> MedicineExplanationOut:
    """Explain retrieved public reference material after explicit user consent."""
    if payload.consent is not True:
        raise AppError(403, "medicine_ai_consent_required",
                       "Explicit consent is required before sending public reference material to the AI provider.")
    cleaned = "".join(ch for ch in payload.query if ch >= " " and ch != "\x7f").strip()
    if len(cleaned) < 2:
        raise AppError(422, "validation_error",
                       "Please enter at least 2 characters for medicine explanation.",
                       fields={"query": "Enter at least 2 non-whitespace characters."})
    _enforce_search_rate_limit(str(_user.id))
    return await explain_medicine_reference(cleaned)


@router.get("/safety", response_model=MedicineSafetyOut)
async def medicine_safety_information(
    q: str = Query(..., min_length=2, max_length=100, description="Medicine name, generic name, or brand name"),
    _user: User = Depends(get_current_user),
) -> MedicineSafetyOut:
    """Return public FDA label safety sections; never assess an individual patient."""
    cleaned = "".join(ch for ch in q if ch >= " " and ch != "\x7f").strip()
    if len(cleaned) < 2:
        raise AppError(422, "validation_error",
                       "Please enter at least 2 characters for medicine safety lookup.",
                       fields={"q": "Enter at least 2 non-whitespace characters."})
    _enforce_search_rate_limit(str(_user.id))
    return await get_medicine_safety_information(cleaned)
