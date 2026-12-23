"""Request / response models for medications, doses, appointments,
notifications and the dashboard."""
import uuid
from datetime import date, datetime, time
from typing import Literal

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    field_serializer,
    field_validator,
    model_validator,
)

MedicationForm = Literal["tablet", "capsule", "syrup", "injection", "drops", "other"]
DoseStatus = Literal["pending", "taken", "skipped", "missed"]


def _clean(v: str | None) -> str | None:
    if v is None:
        return None
    v = " ".join(v.split())
    return v or None


# ---------------- medications ----------------
def _normalize_times(v: list[time]) -> list[time]:
    v = [t.replace(second=0, microsecond=0, tzinfo=None) for t in v]
    if len(set(v)) != len(v):
        raise ValueError("Each intake time must be different.")
    return sorted(v)


class MedicationCreate(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    dosage: str = Field(min_length=1, max_length=50)
    form: MedicationForm = "tablet"
    instructions: str | None = Field(default=None, max_length=300)
    times: list[time] = Field(min_length=1, max_length=10)
    start_date: date | None = None
    end_date: date | None = None
    stock_quantity: int = Field(default=0, ge=0, le=100_000)
    low_stock_threshold: int = Field(default=5, ge=0, le=100_000)

    @field_validator("name", "dosage")
    @classmethod
    def _text(cls, v: str) -> str:
        v = " ".join(v.split())
        if not v:
            raise ValueError("This field cannot be empty.")
        return v

    @field_validator("instructions")
    @classmethod
    def _instr(cls, v: str | None) -> str | None:
        return _clean(v)

    @field_validator("times")
    @classmethod
    def _times(cls, v: list[time]) -> list[time]:
        return _normalize_times(v)

    @model_validator(mode="after")
    def _dates(self) -> "MedicationCreate":
        if self.start_date and self.end_date and self.end_date < self.start_date:
            raise ValueError("End date cannot be before the start date.")
        return self


class MedicationUpdate(BaseModel):
    """Partial update: only the fields that are sent are changed.

    `instructions` and `end_date` may be sent as null to clear them.
    The owner (user_id), start_date and activity flags cannot be changed here;
    unknown fields are ignored, so they can never be mass-assigned.
    """

    name: str | None = Field(default=None, min_length=1, max_length=100)
    dosage: str | None = Field(default=None, min_length=1, max_length=50)
    form: MedicationForm | None = None
    instructions: str | None = Field(default=None, max_length=300)
    times: list[time] | None = Field(default=None, min_length=1, max_length=10)
    end_date: date | None = None
    stock_quantity: int | None = Field(default=None, ge=0, le=100_000)
    low_stock_threshold: int | None = Field(default=None, ge=0, le=100_000)

    @field_validator("name", "dosage")
    @classmethod
    def _text(cls, v: str | None) -> str | None:
        if v is None:
            return v
        v = " ".join(v.split())
        if not v:
            raise ValueError("This field cannot be empty.")
        return v

    @field_validator("instructions")
    @classmethod
    def _instr(cls, v: str | None) -> str | None:
        return _clean(v)

    @field_validator("times")
    @classmethod
    def _times(cls, v: list[time] | None) -> list[time] | None:
        return None if v is None else _normalize_times(v)

    @model_validator(mode="after")
    def _shape(self) -> "MedicationUpdate":
        if not self.model_fields_set:
            raise ValueError("Send at least one field to update.")
        for field in (
            "name", "dosage", "form", "times", "stock_quantity", "low_stock_threshold"
        ):
            if field in self.model_fields_set and getattr(self, field) is None:
                raise ValueError(f"{field} cannot be null.")
        return self


class MedicationStockUpdate(BaseModel):
    stock_quantity: int = Field(ge=0, le=100_000)


class ScheduleOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    time_of_day: time

    @field_serializer("time_of_day")
    def _t(self, v: time) -> str:
        return v.strftime("%H:%M")


class MedicationOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    dosage: str
    form: str
    instructions: str | None
    start_date: date
    end_date: date | None
    stock_quantity: int
    low_stock_threshold: int
    is_active: bool
    schedules: list[ScheduleOut]
    created_at: datetime
    updated_at: datetime


class MedicationList(BaseModel):
    items: list[MedicationOut]
    count: int


# ---------------- doses ----------------
class DoseStatusUpdate(BaseModel):
    status: Literal["taken", "skipped", "pending"]


class TodayDoseOut(BaseModel):
    schedule_id: uuid.UUID
    medication_id: uuid.UUID
    medication_name: str
    dosage: str
    form: str
    time: str  # "HH:MM"
    status: DoseStatus
    recorded_at: datetime | None = None


class AdherenceOut(BaseModel):
    total: int
    taken: int
    skipped: int
    missed: int
    pending: int
    percent: int


class TodayOut(BaseModel):
    date: date
    items: list[TodayDoseOut]
    adherence: AdherenceOut


# ---------------- appointments ----------------
class AppointmentCreate(BaseModel):
    title: str = Field(min_length=1, max_length=120)
    doctor_name: str | None = Field(default=None, max_length=100)
    location: str | None = Field(default=None, max_length=200)
    notes: str | None = Field(default=None, max_length=500)
    starts_at: datetime

    @field_validator("title")
    @classmethod
    def _title(cls, v: str) -> str:
        v = " ".join(v.split())
        if not v:
            raise ValueError("Title cannot be empty.")
        return v

    @field_validator("doctor_name", "location", "notes")
    @classmethod
    def _opt(cls, v: str | None) -> str | None:
        return _clean(v)

    @field_validator("starts_at")
    @classmethod
    def _aware(cls, v: datetime) -> datetime:
        if v.tzinfo is None:
            raise ValueError("starts_at must include a time zone, e.g. 2026-12-20T10:30:00+05:30.")
        return v


class AppointmentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    title: str
    doctor_name: str | None
    location: str | None
    notes: str | None
    starts_at: datetime


class AppointmentList(BaseModel):
    items: list[AppointmentOut]
    count: int


# ---------------- notifications ----------------
class NotificationOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    kind: str
    title: str
    body: str
    is_read: bool
    created_at: datetime


class NotificationList(BaseModel):
    items: list[NotificationOut]
    count: int
    unread_count: int


# ---------------- dashboard ----------------
class DashboardUser(BaseModel):
    id: uuid.UUID
    full_name: str


class LowStockOut(BaseModel):
    medication_id: uuid.UUID
    name: str
    dosage: str
    stock_quantity: int
    low_stock_threshold: int


class DashboardSummary(BaseModel):
    user: DashboardUser
    date: date
    adherence: AdherenceOut
    next_dose: TodayDoseOut | None
    today: list[TodayDoseOut]
    low_stock: list[LowStockOut]
    upcoming_appointments: list[AppointmentOut]
    unread_notifications: int
