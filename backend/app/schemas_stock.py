"""Request / response models for stock and refills."""
import uuid
from datetime import date, datetime, time, timezone

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    field_serializer,
    field_validator,
    model_validator,
)

from app.schemas_health import (
    NearestRunOut,
    PositiveQty,
    Qty,
    QtyOut,
    StockUnit,
    _clean,
    _minute,
)


class StockUpdate(BaseModel):
    """Partial update from the "Update stock" screen. `stock_quantity` is a
    manual count; send it only when the user actually changed it."""

    stock_quantity: Qty | None = None
    note: str | None = Field(default=None, max_length=300)
    low_stock_threshold: Qty | None = None
    stock_unit: StockUnit | None = None
    units_per_dose: PositiveQty | None = None
    refill_reminder_enabled: bool | None = None
    refill_reminder_time: time | None = None  # null turns the phone alert off

    @field_validator("note")
    @classmethod
    def _note(cls, v: str | None) -> str | None:
        return _clean(v)

    @field_validator("refill_reminder_time")
    @classmethod
    def _alert_time(cls, v: time | None) -> time | None:
        return _minute(v)

    @model_validator(mode="after")
    def _shape(self) -> "StockUpdate":
        sent = self.model_fields_set - {"note"}
        if not sent:
            raise ValueError("Send at least one field to update.")
        for name in sent - {"refill_reminder_time"}:
            if getattr(self, name) is None:
                raise ValueError(f"{name} cannot be null.")
        return self


class RefillCreate(BaseModel):
    quantity: PositiveQty
    refill_date: date | None = None  # default: the caller's today
    notes: str | None = Field(default=None, max_length=300)

    @field_validator("notes")
    @classmethod
    def _notes(cls, v: str | None) -> str | None:
        return _clean(v)


class RefillUpdate(BaseModel):
    quantity: PositiveQty | None = None
    refill_date: date | None = None
    notes: str | None = Field(default=None, max_length=300)

    @field_validator("notes")
    @classmethod
    def _notes(cls, v: str | None) -> str | None:
        return _clean(v)

    @model_validator(mode="after")
    def _shape(self) -> "RefillUpdate":
        if not self.model_fields_set:
            raise ValueError("Send at least one field to update.")
        for name in self.model_fields_set - {"notes"}:
            if getattr(self, name) is None:
                raise ValueError(f"{name} cannot be null.")
        return self


class RefillOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    medication_id: uuid.UUID
    quantity: QtyOut
    refill_date: date
    notes: str | None


class RefillList(BaseModel):
    items: list[RefillOut]
    count: int


class TransactionOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    kind: str
    change: QtyOut
    balance_after: QtyOut
    scheduled_date: date | None
    note: str | None
    created_at: datetime

    @field_serializer("created_at")
    def _utc(self, v: datetime) -> datetime:
        return v.astimezone(timezone.utc)


class TransactionList(BaseModel):
    items: list[TransactionOut]
    count: int
    total: int


class StockItemOut(BaseModel):
    medication_id: uuid.UUID
    name: str
    dosage: str
    form: str
    is_active: bool
    stock_quantity: QtyOut
    stock_unit: str
    units_per_dose: QtyOut
    low_stock_threshold: QtyOut
    status: str  # out | nearly_finished | low | ok
    deducts_automatically: bool
    estimate_status: str
    daily_consumption: QtyOut | None
    run_out_date: date | None
    days_left: int | None
    refill_reminder_enabled: bool
    refill_reminder_time: str | None


class StockList(BaseModel):
    items: list[StockItemOut]
    count: int
    low_count: int
    nearest_run_out: NearestRunOut | None


class StockDetailOut(StockItemOut):
    total_purchased: QtyOut
    refill_count: int
    last_updated_at: datetime | None

    @field_serializer("last_updated_at")
    def _utc(self, v: datetime | None) -> datetime | None:
        return None if v is None else v.astimezone(timezone.utc)


class RefillAlertOut(BaseModel):
    medication_id: uuid.UUID
    name: str
    stock_quantity: QtyOut
    stock_unit: str
    alert_at: datetime

    @field_serializer("alert_at")
    def _utc(self, v: datetime) -> datetime:
        return v.astimezone(timezone.utc)


class RefillAlertList(BaseModel):
    items: list[RefillAlertOut]
