"""Validated request/response models for family circles."""
import uuid
from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator, model_validator


class FamilyBase(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class CircleCreate(BaseModel):
    name: str = Field(min_length=2, max_length=80)

    @field_validator("name")
    @classmethod
    def clean_name(cls, value: str) -> str:
        value = " ".join(value.split())
        if len(value) < 2:
            raise ValueError("Circle name must contain at least two characters.")
        return value


class CircleOut(FamilyBase):
    id: uuid.UUID
    name: str
    role: str
    member_count: int
    created_at: datetime


class Permissions(BaseModel):
    can_view_medications: bool = False
    can_manage_medications: bool = False
    can_view_appointments: bool = False
    can_manage_appointments: bool = False
    can_view_documents: bool = False
    can_view_dependents: bool = False
    can_view_adherence: bool = False

    @field_validator("can_manage_medications")
    @classmethod
    def manage_meds_requires_view(cls, value: bool, info):
        if value and info.data.get("can_view_medications") is False:
            raise ValueError("Medication management requires medication viewing.")
        return value

    @field_validator("can_manage_appointments")
    @classmethod
    def manage_appointments_requires_view(cls, value: bool, info):
        if value and info.data.get("can_view_appointments") is False:
            raise ValueError("Appointment management requires appointment viewing.")
        return value


class InvitationCreate(BaseModel):
    email: EmailStr
    role: Literal["CAREGIVER", "VIEWER"] = "VIEWER"
    permissions: Permissions = Field(default_factory=Permissions)
    expires_in_hours: int = Field(default=72, ge=1, le=168)

    @model_validator(mode="after")
    def role_matches_permissions(self):
        if self.role == "VIEWER" and (
            self.permissions.can_manage_medications or self.permissions.can_manage_appointments
        ):
            raise ValueError("Viewer role cannot manage medications or appointments.")
        return self

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return value.strip().lower()


class InvitationOut(FamilyBase):
    id: uuid.UUID
    email: str
    role: str
    status: str
    expires_at: datetime
    created_at: datetime


class InvitationCreated(InvitationOut):
    token: str


class InvitationAccept(BaseModel):
    token: str = Field(min_length=20, max_length=256)
    share_medications: bool = False
    share_appointments: bool = False
    share_documents: bool = False
    share_adherence: bool = False


class MemberOut(FamilyBase):
    id: uuid.UUID
    user_id: uuid.UUID
    full_name: str
    email: str
    role: str
    status: str
    can_view_medications: bool
    can_manage_medications: bool
    can_view_appointments: bool
    can_manage_appointments: bool
    can_view_documents: bool
    can_view_dependents: bool
    can_view_adherence: bool
    share_medications: bool
    share_appointments: bool
    share_documents: bool
    share_adherence: bool
    joined_at: datetime


class MemberPermissionsUpdate(Permissions):
    role: Literal["CAREGIVER", "VIEWER"] | None = None


class ConsentUpdate(BaseModel):
    share_medications: bool
    share_appointments: bool
    share_documents: bool
    share_adherence: bool


class DependentCreate(BaseModel):
    full_name: str = Field(min_length=2, max_length=100)
    relationship_label: str = Field(min_length=2, max_length=40)
    birth_date: date | None = None
    blood_group: str | None = Field(default=None, max_length=5)
    allergies: str | None = Field(default=None, max_length=500)
    emergency_contact: str | None = Field(default=None, max_length=30)
    notes: str | None = Field(default=None, max_length=500)

    @field_validator("full_name", "relationship_label")
    @classmethod
    def clean_text(cls, value: str) -> str:
        return " ".join(value.split())


class DependentOut(FamilyBase):
    id: uuid.UUID
    full_name: str
    relationship_label: str
    birth_date: date | None
    blood_group: str | None
    allergies: str | None
    emergency_contact: str | None
    notes: str | None
    created_at: datetime


class DependentUpdate(BaseModel):
    full_name: str | None = Field(default=None, min_length=2, max_length=100)
    relationship_label: str | None = Field(default=None, min_length=2, max_length=40)
    birth_date: date | None = None
    blood_group: str | None = Field(default=None, max_length=5)
    allergies: str | None = Field(default=None, max_length=500)
    emergency_contact: str | None = Field(default=None, max_length=30)
    notes: str | None = Field(default=None, max_length=500)


class SharedMedicationOut(BaseModel):
    id: uuid.UUID
    owner_user_id: uuid.UUID
    owner_name: str
    name: str
    dosage: str
    form: str
    instructions: str | None
    start_date: date
    end_date: date | None
    is_active: bool
    schedules: list[str]


class SharedAppointmentOut(BaseModel):
    id: uuid.UUID
    owner_user_id: uuid.UUID
    owner_name: str
    title: str
    doctor_name: str | None
    location: str | None
    starts_at: datetime
    speciality: str | None
    appointment_type: str
    status: str


class SharedDocumentOut(BaseModel):
    id: uuid.UUID
    owner_user_id: uuid.UUID
    owner_name: str
    title: str
    category: str
    content_type: str
    file_size: int
    created_at: datetime


class SharedAdherenceOut(BaseModel):
    user_id: uuid.UUID
    full_name: str
    scheduled: int
    taken: int
    skipped: int
    adherence_percent: float


class AuditEventOut(FamilyBase):
    id: uuid.UUID
    actor_user_id: uuid.UUID | None
    target_user_id: uuid.UUID | None
    action: str
    resource_type: str
    resource_id: str | None
    details: dict
    created_at: datetime
