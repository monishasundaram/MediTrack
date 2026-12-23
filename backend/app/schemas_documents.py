import uuid
from datetime import datetime, timezone
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_serializer, field_validator, model_validator

Category = Literal["prescription", "lab_report", "medical_record", "doctor_note", "other"]
CATEGORIES: tuple[str, ...] = Category.__args__  # type: ignore[attr-defined]


def clean_title(v: str) -> str:
    v = " ".join(v.split())
    if not v:
        raise ValueError("Title cannot be empty.")
    return v


class DocumentUpdate(BaseModel):
    """Only the fields that are sent change. description / medication_id may be
    sent as null to clear them. The file itself cannot be replaced."""

    title: str | None = Field(default=None, max_length=120)
    description: str | None = Field(default=None, max_length=500)
    category: Category | None = None
    medication_id: uuid.UUID | None = None

    @field_validator("title")
    @classmethod
    def _title(cls, v: str | None) -> str | None:
        return None if v is None else clean_title(v)

    @field_validator("description")
    @classmethod
    def _description(cls, v: str | None) -> str | None:
        return (v or "").strip() or None

    @model_validator(mode="after")
    def _shape(self) -> "DocumentUpdate":
        if not self.model_fields_set:
            raise ValueError("Send at least one field to update.")
        for field in ("title", "category"):
            if field in self.model_fields_set and getattr(self, field) is None:
                raise ValueError(f"{field} cannot be null.")
        return self


class DocumentOut(BaseModel):
    """The storage key is deliberately not exposed."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    title: str
    description: str | None
    category: str
    file_name: str
    content_type: str
    file_size: int
    medication_id: uuid.UUID | None
    created_at: datetime  # upload date
    updated_at: datetime

    @field_serializer("created_at", "updated_at")
    def _utc(self, v: datetime) -> datetime:
        return v.astimezone(timezone.utc)


class DocumentList(BaseModel):
    items: list[DocumentOut]
    count: int  # total matching, not just this page


class DocumentSummary(BaseModel):
    total: int
    by_category: dict[str, int]
    recent: list[DocumentOut]
