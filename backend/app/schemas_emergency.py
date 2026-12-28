"""Request and response shapes for the emergency (SOS) endpoints."""
import re
import uuid
from datetime import datetime
from typing import Literal

from pydantic import (
    AwareDatetime,
    BaseModel,
    ConfigDict,
    Field,
    field_validator,
    model_validator,
)

_SEPARATORS = re.compile(r"[\s\-().]")
_CONTACT_PHONE = re.compile(r"\+?[0-9]{10,15}")
# History may also record short emergency numbers such as 112.
_ANY_PHONE = re.compile(r"\+?[0-9]{3,15}")

AlertType = Literal["sms", "call", "location_share"]
AlertStatus = Literal[
    "prepared",
    "user_confirmed",
    "sms_composer_opened",
    "call_dialer_opened",
    "cancelled",
    "failed",
]


def _clean(value: str) -> str:
    return " ".join(value.split())


class ContactIn(BaseModel):
    contact_name: str = Field(max_length=100)
    phone_number: str = Field(max_length=30)
    relationship: str | None = Field(default=None, max_length=50)
    is_primary: bool = False
    is_active: bool = True

    @field_validator("contact_name")
    @classmethod
    def _name(cls, v: str) -> str:
        v = _clean(v)
        if len(v) < 2:
            raise ValueError("Name must be at least 2 characters.")
        return v

    @field_validator("phone_number")
    @classmethod
    def _phone(cls, v: str) -> str:
        v = _SEPARATORS.sub("", v)
        if not _CONTACT_PHONE.fullmatch(v):
            raise ValueError("Enter a valid phone number (10-15 digits, optional leading +).")
        return v

    @field_validator("relationship")
    @classmethod
    def _relationship(cls, v: str | None) -> str | None:
        return _clean(v) or None if v else None


class ContactOut(BaseModel):
    model_config = ConfigDict(from_attributes=True, populate_by_name=True)

    id: uuid.UUID
    contact_name: str
    phone_number: str
    relationship: str | None = Field(default=None, validation_alias="relation")
    is_primary: bool
    is_active: bool
    created_at: datetime
    updated_at: datetime


class ContactList(BaseModel):
    items: list[ContactOut]


class Recipient(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    phone: str = Field(max_length=30)

    @field_validator("phone")
    @classmethod
    def _phone(cls, v: str) -> str:
        v = _SEPARATORS.sub("", v)
        if not _ANY_PHONE.fullmatch(v):
            raise ValueError("Invalid phone number.")
        return v


class AlertIn(BaseModel):
    # Sent by the app, so a retried upload does not create a second record.
    id: uuid.UUID | None = None
    alert_type: AlertType
    message: str = Field(min_length=1, max_length=1000)
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
    location_timestamp: AwareDatetime | None = None
    status: AlertStatus
    failure_reason: str | None = Field(default=None, max_length=200)
    recipients: list[Recipient] = Field(default_factory=list, max_length=10)
    # When it happened on the phone (it may be uploaded later).
    created_at: AwareDatetime | None = None

    @model_validator(mode="after")
    def _location_is_complete(self) -> "AlertIn":
        if (self.latitude is None) != (self.longitude is None):
            raise ValueError("Send both latitude and longitude, or neither.")
        if self.latitude is None:
            self.location_timestamp = None
        return self


class AlertOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    alert_type: str
    message: str
    latitude: float | None
    longitude: float | None
    location_timestamp: datetime | None
    status: str
    failure_reason: str | None
    recipients: list[Recipient]
    created_at: datetime


class AlertList(BaseModel):
    items: list[AlertOut]
    total: int
    limit: int
    offset: int
