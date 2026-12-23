
"""Request / response models for medications, doses, appointments,
notifications and the dashboard."""
import uuid
from datetime import date, datetime, time, timezone
from typing import Annotated, Literal

from pydantic import (
    AfterValidator,
    BaseModel,
    ConfigDict,
    Field,
    PlainSerializer,
    field_serializer,
    field_validator,
    model_validator,
)

MedicationForm = Literal["tablet", "capsule", "syrup", "injection", "drops", "other"]
DoseStatus = Literal["pending", "taken", "skipped", "missed"]
# NEW: display grouping only (see health_logic.period_of)
Period = Literal["morning", "afternoon", "evening", "night"]


StockUnit = Literal["tablets", "capsules", "ml", "drops", "bottles", "units"]

MAX_STOCK = 100_000


def _two_places(v: float) -> float:
    if abs(round(v, 2) - v) > 1e-9:
        raise ValueError("Use at most 2 decimal places.")
    return round(v, 2)


def _plain_number(v: float) -> int | float:
    """30.0 is sent as 30, 2.5 stays 2.5."""
    return int(v) if v == int(v) else round(v, 2)


QtyOut = Annotated[float, PlainSerializer(_plain_number)]
Qty = Annotated[
    float, Field(ge=0, le=MAX_STOCK, allow_inf_nan=False), AfterValidator(_two_places)
]
PositiveQty = Annotated[
    float, Field(gt=0, le=MAX_STOCK, allow_inf_nan=False), AfterValidator(_two_places)
]


def _minute(t: time | None) -> time | None:
    return None if t is None else t.replace(second=0, microsecond=0, tzinfo=None)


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
    stock_quantity: Qty = 0
    low_stock_threshold: Qty = 5
    stock_unit: StockUnit | None = None  # None = follow the form
    units_per_dose: PositiveQty = 1
    refill_reminder_enabled: bool = True
    refill_reminder_time: time | None = None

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

    @field_validator("refill_reminder_time")
    @classmethod
    def _alert_time(cls, v: time | None) -> time | None:
        return _minute(v)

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
    stock_quantity: Qty | None = None
    low_stock_threshold: Qty | None = None
    stock_unit: StockUnit | None = None
    units_per_dose: PositiveQty | None = None
    refill_reminder_enabled: bool | None = None
    refill_reminder_time: time | None = None  # null turns the phone alert off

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

    @field_validator("refill_reminder_time")
    @classmethod
    def _alert_time(cls, v: time | None) -> time | None:
        return _minute(v)

    @field_validator("times")
    @classmethod
    def _times(cls, v: list[time] | None) -> list[time] | None:
        return None if v is None else _normalize_times(v)

    @model_validator(mode="after")
    def _shape(self) -> "MedicationUpdate":
        if not self.model_fields_set:
            raise ValueError("Send at least one field to update.")
        for field in (
            "name", "dosage", "form", "times", "stock_quantity", "low_stock_threshold",
            "stock_unit", "units_per_dose", "refill_reminder_enabled",
        ):
            if field in self.model_fields_set and getattr(self, field) is None:
                raise ValueError(f"{field} cannot be null.")
        return self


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
    stock_quantity: QtyOut
    low_stock_threshold: QtyOut
    stock_unit: str
    units_per_dose: QtyOut
    refill_reminder_enabled: bool
    refill_reminder_time: time | None
    is_active: bool
    schedules: list[ScheduleOut]
    created_at: datetime
    updated_at: datetime

    @field_serializer("refill_reminder_time")
    def _refill_time(self, v: time | None) -> str | None:
        return None if v is None else v.strftime("%H:%M")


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
    time: str  # "HH:MM" wall-clock time, exactly as saved
    status: DoseStatus
    recorded_at: datetime | None = None  # when taken / skipped was recorded
    # NEW (all optional, so existing clients keep working)
    scheduled_date: date | None = None
    period: Period | None = None
    snoozed_until: datetime | None = None  # UTC instant; set while a snooze exists
    snooze_count: int = 0

    @field_serializer("snoozed_until")
    def _snoozed_utc(self, v: datetime | None) -> datetime | None:
        # Whatever time zone the database session uses, clients always get UTC.
        return None if v is None else v.astimezone(timezone.utc)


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


# ---------------- NEW: snooze / upcoming / history ----------------
class SnoozeRequest(BaseModel):
    minutes: int = Field(ge=1, le=120)


class SnoozeOut(BaseModel):
    schedule_id: uuid.UUID
    scheduled_date: date
    snoozed_until: datetime  # UTC instant
    snooze_count: int
    status: DoseStatus

    @field_serializer("snoozed_until")
    def _snoozed_utc(self, v: datetime) -> datetime:
        return v.astimezone(timezone.utc)


class UpcomingOut(BaseModel):
    hours: int
    items: list[TodayDoseOut]
    count: int


class HistoryOut(BaseModel):
    start: date
    end: date
    items: list[TodayDoseOut]
    adherence: AdherenceOut
    count: int


class DayAdherenceOut(AdherenceOut):
    date: date


class AdherenceHistoryOut(BaseModel):
    days: int
    start: date
    end: date
    summary: AdherenceOut
    items: list[DayAdherenceOut]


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
    stock_quantity: QtyOut
    low_stock_threshold: QtyOut
    stock_unit: str = "units"
    run_out_date: date | None = None


class NearestRunOut(BaseModel):
    medication_id: uuid.UUID
    name: str
    run_out_date: date


class DashboardSummary(BaseModel):
    user: DashboardUser
    date: date
    adherence: AdherenceOut
    next_dose: TodayDoseOut | None
    today: list[TodayDoseOut]
    low_stock: list[LowStockOut]
    nearest_run_out: NearestRunOut | None = None
    upcoming_appointments: list[AppointmentOut]
    unread_notifications: int
