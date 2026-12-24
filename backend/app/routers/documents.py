import logging
import uuid
from datetime import date, datetime, time, timedelta
from urllib.parse import quote

from fastapi import APIRouter, Depends, File, Form, Query, Response, UploadFile, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.clock import ClientClock, get_client_clock
from app.config import get_settings
from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.health_logic import to_utc
from app.models import Document, Medication, User
from app.prescription_assist import extract_prescription_text
from app.schemas_prescription_assist import PrescriptionMedicineSearchIn, PrescriptionOcrOut
from app.medicine_reference.service import search_medicine_reference
from app.medicine_reference.schemas import MedicineSearchOut
from app.schemas_documents import (
    CATEGORIES,
    Category,
    DocumentList,
    DocumentOut,
    DocumentSummary,
    DocumentUpdate,
    clean_title,
)
from app.storage import DocumentStorage, get_storage
from app.upload_checks import check_file, safe_file_name

router = APIRouter(prefix="/api/documents", tags=["documents"])
log = logging.getLogger(__name__)


def _owned(db: Session, user: User, document_id: uuid.UUID) -> Document:
    # Another user's id looks exactly like a missing one.
    document = db.scalar(
        select(Document).where(Document.id == document_id, Document.user_id == user.id)
    )
    if document is None:
        raise AppError(404, "not_found", "Document not found.")
    return document


def _check_medication(db: Session, user: User, medication_id: uuid.UUID | None) -> None:
    if medication_id is None:
        return
    found = db.scalar(
        select(Medication.id).where(
            Medication.id == medication_id, Medication.user_id == user.id
        )
    )
    if found is None:
        raise AppError(404, "medication_not_found", "Medication not found.")


@router.post("", response_model=DocumentOut, status_code=status.HTTP_201_CREATED)
def upload_document(
    file: UploadFile = File(...),
    title: str = Form(..., max_length=120),
    category: Category = Form(...),
    description: str | None = Form(None, max_length=500),
    medication_id: uuid.UUID | None = Form(None),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    storage: DocumentStorage = Depends(get_storage),
) -> Document:
    try:
        title = clean_title(title)
    except ValueError as e:
        raise AppError(422, "validation_error", str(e), fields={"title": str(e)})
    _check_medication(db, user, medication_id)

    name = safe_file_name(file.filename)
    max_bytes = get_settings().max_upload_bytes
    data = file.file.read(max_bytes + 1)
    extension, content_type = check_file(name, data, max_bytes)

    key = f"{user.id.hex}/{uuid.uuid4().hex}.{extension}"
    try:
        storage.save(key, data)
    except OSError:
        log.exception("Could not store an upload")
        raise AppError(503, "storage_unavailable", "The file could not be saved. Try again.")

    document = Document(
        user_id=user.id,
        title=title,
        description=(description or "").strip() or None,
        category=category,
        file_name=name,
        storage_key=key,
        content_type=content_type,
        file_size=len(data),
        medication_id=medication_id,
    )
    try:
        db.add(document)
        db.commit()
    except Exception:
        db.rollback()
        storage.delete(key)  # no row, so no file
        raise
    db.refresh(document)
    return document


@router.get("", response_model=DocumentList)
def list_documents(
    category: Category | None = None,
    q: str | None = Query(None, max_length=120, description="Part of the title"),
    date_from: date | None = None,
    date_to: date | None = None,
    medication_id: uuid.UUID | None = None,
    limit: int = Query(50, ge=1, le=100),
    offset: int = Query(0, ge=0),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    clock: ClientClock = Depends(get_client_clock),
) -> DocumentList:
    if date_from and date_to and date_to < date_from:
        raise AppError(422, "validation_error", "End date cannot be before the start date.")
    where = [Document.user_id == user.id]
    if category:
        where.append(Document.category == category)
    if q and q.strip():
        # autoescape: "%" and "_" typed by the user are matched literally
        where.append(Document.title.icontains(q.strip(), autoescape=True))
    if medication_id:
        where.append(Document.medication_id == medication_id)
    # Dates are the caller's local calendar days.
    if date_from:
        where.append(Document.created_at >= to_utc(datetime.combine(date_from, time.min), clock))
    if date_to:
        end = datetime.combine(date_to + timedelta(days=1), time.min)
        where.append(Document.created_at < to_utc(end, clock))

    total = db.scalar(select(func.count()).select_from(Document).where(*where)) or 0
    items = db.scalars(
        select(Document)
        .where(*where)
        .order_by(Document.created_at.desc(), Document.id)
        .limit(limit)
        .offset(offset)
    ).all()
    return DocumentList(items=items, count=total)  # type: ignore[arg-type]


# Declared before "/{document_id}".
@router.get("/summary", response_model=DocumentSummary)
def document_summary(
    user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> DocumentSummary:
    counts = dict(
        db.execute(
            select(Document.category, func.count())
            .where(Document.user_id == user.id)
            .group_by(Document.category)
        ).all()
    )
    recent = db.scalars(
        select(Document)
        .where(Document.user_id == user.id)
        .order_by(Document.created_at.desc(), Document.id)
        .limit(3)
    ).all()
    return DocumentSummary(
        total=sum(counts.values()),
        by_category={c: counts.get(c, 0) for c in CATEGORIES},
        recent=recent,  # type: ignore[arg-type]
    )


@router.get("/{document_id}", response_model=DocumentOut)
def get_document(
    document_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Document:
    return _owned(db, user, document_id)


@router.get("/{document_id}/file")
def download_document(
    document_id: uuid.UUID,
    download: bool = False,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    storage: DocumentStorage = Depends(get_storage),
) -> Response:
    document = _owned(db, user, document_id)
    try:
        data = storage.read(document.storage_key)
    except FileNotFoundError:
        raise AppError(404, "file_missing", "The stored file is missing.")
    except OSError:
        log.exception("Could not read a stored document")
        raise AppError(503, "storage_unavailable", "The file could not be read. Try again.")
    disposition = "attachment" if download else "inline"
    return Response(
        content=data,
        media_type=document.content_type,
        headers={
            "Content-Disposition": f"{disposition}; filename*=UTF-8''{quote(document.file_name, safe='')}",
            "Cache-Control": "private, no-store",
            "X-Content-Type-Options": "nosniff",
        },
    )


@router.patch("/{document_id}", response_model=DocumentOut)
def update_document(
    document_id: uuid.UUID,
    body: DocumentUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Document:
    document = _owned(db, user, document_id)
    changes = body.model_dump(exclude_unset=True)
    _check_medication(db, user, changes.get("medication_id"))
    for field, value in changes.items():
        setattr(document, field, value)
    document.updated_at = func.now()
    db.commit()
    db.refresh(document)
    return document


@router.delete("/{document_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_document(
    document_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    storage: DocumentStorage = Depends(get_storage),
) -> Response:
    document = _owned(db, user, document_id)
    key = document.storage_key
    db.delete(document)
    db.commit()
    # Row first: a failure here leaves an unreachable file, never a broken entry.
    try:
        storage.delete(key)
    except OSError:
        log.error("Orphaned file left in document storage: %s", key)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/{document_id}/prescription-ocr", response_model=PrescriptionOcrOut)
def prescription_ocr(
    document_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    storage: DocumentStorage = Depends(get_storage),
) -> PrescriptionOcrOut:
    """Extract text locally from an owned prescription; always require review."""
    document = _owned(db, user, document_id)
    if document.category != "prescription":
        raise AppError(422, "not_a_prescription",
                       "Only documents categorized as prescriptions can be processed.")
    try:
        data = storage.read(document.storage_key)
    except FileNotFoundError:
        raise AppError(404, "file_missing", "The stored file is missing.")
    except OSError:
        log.exception("Could not read a prescription document")
        raise AppError(503, "storage_unavailable", "The file could not be read. Try again.")
    extracted, method = extract_prescription_text(data, document.content_type)
    return PrescriptionOcrOut(
        document_id=str(document.id),
        extraction_method=method,
        status="review_required" if extracted else "no_text_found",
        extracted_text=extracted,
    )


@router.post(
    "/{document_id}/prescription-search",
    response_model=MedicineSearchOut,
)
async def search_from_reviewed_prescription(
    document_id: uuid.UUID,
    payload: PrescriptionMedicineSearchIn,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MedicineSearchOut:
    """Search only a medicine name explicitly reviewed and submitted by the user."""
    document = _owned(db, user, document_id)
    if document.category != "prescription":
        raise AppError(422, "not_a_prescription",
                       "Only documents categorized as prescriptions can be used here.")
    from app.routers.medicine_reference import _enforce_search_rate_limit

    _enforce_search_rate_limit(str(user.id))
    return await search_medicine_reference(payload.medicine_name, limit=10)
