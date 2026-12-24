"""Request / response models for appointments."""
import re
import uuid
from datetime import datetime, timezone
from typing import Literal

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    field_serializer,
    field_validator,
    model_validator,
)

AppointmentType = Literal[
    "general", "follow_up", "dental", "eye", "lab_test", "specialist", "other"
]
AppointmentStatus = Literal["scheduled", "completed", "cancelled"]
ReminderMinutes = Literal[1440, 60, 30]

_PHONE = re.compile(r"^\+?[0-9 ()\-]{6,20}$")
_REQUIRED_TEXT = ("title", "doctor_name", "location", "speciality", "reason")


def _clean(v: str | None) -> str | None:
    return " ".join(v.split()) or None if v is not None else None


def _required(v: str | None) -> str | None:
    if v is None:
        return None
    v = " ".join(v.split())
    if not v:
        raise ValueError("This field cannot be empty.")
    return v


def _phone(v: str | None) -> str | None:
    v = _clean(v)
    if v is None:
        return None
    if not _PHONE.match(v) or sum(c.isdigit() for c in v) < 6:
        raise ValueError("Enter a valid contact number.")
    return v


def _aware(v: datetime | None) -> datetime | None:
    if v is None:
        return None
    if v.tzinfo is None:
        raise ValueError(
            "starts_at must include a time zone, e.g. 2026-12-20T10:30:00+05:30."
        )
    return v.astimezone(timezone.utc).replace(second=0, microsecond=0)


class _Fields(BaseModel):
    @field_validator(*_REQUIRED_TEXT, check_fields=False)
    @classmethod
    def _text(cls, v: str | None) -> str | None:
        return _required(v)

    @field_validator("notes", check_fields=False)
    @classmethod
    def _notes(cls, v: str | None) -> str | None:
        # Line breaks are kept: notes are free text.
        return (v or "").strip() or None

    @field_validator("contact_number", check_fields=False)
    @classmethod
    def _contact(cls, v: str | None) -> str | None:
        return _phone(v)

    @field_validator("starts_at", check_fields=False)
    @classmethod
    def _starts(cls, v: datetime | None) -> datetime | None:
        return _aware(v)

    @field_validator("reminder_minutes", check_fields=False)
    @classmethod
    def _reminders(cls, v: list[int] | None) -> list[int] | None:
        return None if v is None else sorted(set(v), reverse=True)


class AppointmentCreate(_Fields):
    title: str = Field(max_length=120)
    doctor_name: str = Field(max_length=100)
    location: str = Field(max_length=200)  # hospital or clinic
    speciality: str = Field(max_length=60)
    reason: str = Field(max_length=300)
    appointment_type: AppointmentType
    starts_at: datetime
    notes: str | None = Field(default=None, max_length=500)
    contact_number: str | None = Field(default=None, max_length=30)
    reminder_minutes: list[ReminderMinutes] = []


class AppointmentUpdate(_Fields):
    """Partial update. Only notes and contact_number can be cleared."""

    title: str | None = Field(default=None, max_length=120)
    doctor_name: str | None = Field(default=None, max_length=100)
    location: str | None = Field(default=None, max_length=200)
    speciality: str | None = Field(default=None, max_length=60)
    reason: str | None = Field(default=None, max_length=300)
    appointment_type: AppointmentType | None = None
    starts_at: datetime | None = None
    notes: str | None = Field(default=None, max_length=500)
    contact_number: str | None = Field(default=None, max_length=30)
    reminder_minutes: list[ReminderMinutes] | None = None

    @model_validator(mode="after")
    def _shape(self) -> "AppointmentUpdate":
        if not self.model_fields_set:
            raise ValueError("Send at least one field to update.")
        for name in self.model_fields_set - {"notes", "contact_number"}:
            if getattr(self, name) is None:
                raise ValueError(f"{name} cannot be null.")
        return self


class AppointmentStatusUpdate(BaseModel):
    status: AppointmentStatus


class AppointmentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    title: str
    doctor_name: str | None
    location: str | None
    speciality: str | None
    reason: str | None
    appointment_type: str
    status: str
    starts_at: datetime
    notes: str | None
    contact_number: str | None
    reminder_minutes: list[int]
    created_at: datetime
    updated_at: datetime

    @field_serializer("starts_at", "created_at", "updated_at")
    def _utc(self, v: datetime) -> datetime:
        return v.astimezone(timezone.utc)


class AppointmentList(BaseModel):
    items: list[AppointmentOut]
    count: int
    total: int


class SpecialityList(BaseModel):
    items: list[str]
