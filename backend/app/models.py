
import uuid
from datetime import date, datetime, time

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    JSON,
    Numeric,
    String,
    Time,
    UniqueConstraint,
    Uuid,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base

# Stock quantities allow halves and millilitres: two decimal places, read as float.
Quantity = Numeric(10, 2, asdecimal=False)


class User(Base):
    __tablename__ = "users"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    full_name: Mapped[str] = mapped_column(String(100))
    # Always stored lower-cased, so the unique constraint is case-insensitive.
    email: Mapped[str] = mapped_column(String(254), unique=True, index=True)
    phone_number: Mapped[str] = mapped_column(String(20))
    password_hash: Mapped[str] = mapped_column(String(255))
    # Raised on password change / "sign out everywhere": older tokens stop working.
    token_version: Mapped[int] = mapped_column(Integer, default=0, server_default="0")
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class PasswordResetToken(Base):
    """Only a SHA-256 hash of the emailed token is stored, so a database leak
    does not let anyone reset passwords."""

    __tablename__ = "password_reset_tokens"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    token_hash: Mapped[str] = mapped_column(String(64), unique=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class Medication(Base):
    """A medicine one user takes. Every query filters on user_id."""

    __tablename__ = "medications"
    __table_args__ = (
        CheckConstraint("stock_quantity >= 0", name="ck_medications_stock_non_negative"),
        CheckConstraint(
            "low_stock_threshold >= 0", name="ck_medications_threshold_non_negative"
        ),
        CheckConstraint(
            "end_date IS NULL OR end_date >= start_date",
            name="ck_medications_end_after_start",
        ),
        CheckConstraint("units_per_dose > 0", name="ck_medications_units_per_dose_positive"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    name: Mapped[str] = mapped_column(String(100))
    dosage: Mapped[str] = mapped_column(String(50))
    form: Mapped[str] = mapped_column(String(20), default="tablet")
    instructions: Mapped[str | None] = mapped_column(String(300), nullable=True)
    start_date: Mapped[date] = mapped_column(Date)
    end_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    stock_quantity: Mapped[float] = mapped_column(Quantity, default=0)
    low_stock_threshold: Mapped[float] = mapped_column(Quantity, default=5)
    stock_unit: Mapped[str] = mapped_column(String(12), default="tablets")
    units_per_dose: Mapped[float] = mapped_column(Quantity, default=1)
    refill_reminder_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    # Wall-clock time for the phone's refill alert; None = no phone alert.
    refill_reminder_time: Mapped[time | None] = mapped_column(Time, nullable=True)
    # Set once per low-stock episode, so the alert is never scheduled twice.
    refill_alert_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    # True once a low-stock notification was sent, so it is not repeated.
    low_stock_notified: Mapped[bool] = mapped_column(Boolean, default=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )

    schedules: Mapped[list["MedicationSchedule"]] = relationship(
        back_populates="medication",
        cascade="all, delete-orphan",
        order_by="MedicationSchedule.time_of_day",
    )


class MedicationSchedule(Base):
    """One daily intake time of a medication."""

    __tablename__ = "medication_schedules"
    __table_args__ = (UniqueConstraint("medication_id", "time_of_day"),)

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    medication_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("medications.id", ondelete="CASCADE"), index=True
    )
    time_of_day: Mapped[time] = mapped_column(Time)

    medication: Mapped[Medication] = relationship(back_populates="schedules")


class DoseLog(Base):
    """A recorded outcome (taken / skipped) for one scheduled dose on one day.
    No row means pending, or missed once the grace period has passed.
    `recorded_at` is the moment of the last action on this dose."""

    __tablename__ = "dose_logs"
    __table_args__ = (
        UniqueConstraint("schedule_id", "scheduled_date"),
        Index("ix_dose_logs_user_date", "user_id", "scheduled_date"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    schedule_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("medication_schedules.id", ondelete="CASCADE"), index=True
    )
    scheduled_date: Mapped[date] = mapped_column(Date)
    status: Mapped[str] = mapped_column(String(10))  # taken | skipped
    # Stock actually used by this dose, so an undo returns exactly that much.
    deducted: Mapped[float] = mapped_column(Quantity, default=0)
    recorded_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class DoseSnooze(Base):
    """"Remind me later" for one dose on one day. Separate from DoseLog on
    purpose: snoozing is not an outcome, so it never creates a dose record.
    One row per dose per day; each further snooze updates it."""

    __tablename__ = "dose_snoozes"
    __table_args__ = (
        UniqueConstraint("schedule_id", "scheduled_date"),
        CheckConstraint("snooze_count >= 1", name="ck_dose_snoozes_count_positive"),
        Index("ix_dose_snoozes_user_date", "user_id", "scheduled_date"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    schedule_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("medication_schedules.id", ondelete="CASCADE"), index=True
    )
    scheduled_date: Mapped[date] = mapped_column(Date)
    snoozed_until: Mapped[datetime] = mapped_column(DateTime(timezone=True))  # UTC instant
    snooze_count: Mapped[int] = mapped_column(Integer, default=1)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class Appointment(Base):
    __tablename__ = "appointments"
    __table_args__ = (
        CheckConstraint(
            "status IN ('scheduled','completed','cancelled')", name="ck_appointments_status"
        ),
        CheckConstraint(
            "appointment_type IN ('general','follow_up','dental','eye','lab_test',"
            "'specialist','other')",
            name="ck_appointments_type",
        ),
        Index("ix_appointments_user_status_starts", "user_id", "status", "starts_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    title: Mapped[str] = mapped_column(String(120))
    doctor_name: Mapped[str | None] = mapped_column(String(100), nullable=True)
    location: Mapped[str | None] = mapped_column(String(200), nullable=True)
    notes: Mapped[str | None] = mapped_column(String(500), nullable=True)
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    speciality: Mapped[str | None] = mapped_column(String(60), nullable=True)
    reason: Mapped[str | None] = mapped_column(String(300), nullable=True)
    appointment_type: Mapped[str] = mapped_column(String(20), default="other")
    contact_number: Mapped[str | None] = mapped_column(String(30), nullable=True)
    status: Mapped[str] = mapped_column(String(12), default="scheduled")
    remind_24h: Mapped[bool] = mapped_column(Boolean, default=False)
    remind_1h: Mapped[bool] = mapped_column(Boolean, default=False)
    remind_30m: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )

    @property
    def reminder_minutes(self) -> list[int]:
        chosen = ((1440, self.remind_24h), (60, self.remind_1h), (30, self.remind_30m))
        return [minutes for minutes, on in chosen if on]

    @reminder_minutes.setter
    def reminder_minutes(self, minutes: list[int]) -> None:
        self.remind_24h = 1440 in minutes
        self.remind_1h = 60 in minutes
        self.remind_30m = 30 in minutes


class Notification(Base):
    __tablename__ = "notifications"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    kind: Mapped[str] = mapped_column(String(20))  # low_stock | appointment | ...
    title: Mapped[str] = mapped_column(String(120))
    body: Mapped[str] = mapped_column(String(300))
    is_read: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class PushSubscription(Base):
    """One browser that agreed to receive Web Push for one user."""

    __tablename__ = "push_subscriptions"

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    endpoint: Mapped[str] = mapped_column(String(1000), unique=True)
    p256dh: Mapped[str] = mapped_column(String(100))
    auth: Mapped[str] = mapped_column(String(50))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class Refill(Base):
    """A purchase the user recorded."""

    __tablename__ = "refills"
    __table_args__ = (
        CheckConstraint("quantity > 0", name="ck_refills_quantity_positive"),
        Index("ix_refills_medication_date", "medication_id", "refill_date"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    medication_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("medications.id", ondelete="CASCADE")
    )
    quantity: Mapped[float] = mapped_column(Quantity)
    refill_date: Mapped[date] = mapped_column(Date)
    notes: Mapped[str | None] = mapped_column(String(300), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class StockTransaction(Base):
    """Append-only record of every stock change.

    schedule_id / refill_id are deliberately not foreign keys: the history must
    survive an edited dose time or a deleted refill."""

    __tablename__ = "stock_transactions"
    __table_args__ = (
        Index("ix_stock_transactions_medication", "medication_id", "created_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    medication_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("medications.id", ondelete="CASCADE")
    )
    # opening | dose | dose_reversal | refill | refill_edit | refill_delete | correction
    kind: Mapped[str] = mapped_column(String(20))
    change: Mapped[float] = mapped_column(Quantity)
    balance_after: Mapped[float] = mapped_column(Quantity)
    schedule_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, nullable=True)
    scheduled_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    refill_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, nullable=True)
    note: Mapped[str | None] = mapped_column(String(300), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class FamilyCircle(Base):
    """A private circle. The owner is the only account allowed to administer it."""

    __tablename__ = "family_circles"
    __table_args__ = (Index("ix_family_circles_owner", "owner_user_id"),)

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    owner_user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    name: Mapped[str] = mapped_column(String(80), nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )
    # Soft delete. The row must stay: the append-only audit trail references it.
    deleted_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )


class FamilyMember(Base):
    """Membership grants access to circle metadata; data access is separately consented."""

    __tablename__ = "family_members"
    __table_args__ = (
        UniqueConstraint("circle_id", "user_id", name="uq_family_member_circle_user"),
        CheckConstraint(
            "role IN ('OWNER','CAREGIVER','VIEWER')", name="ck_family_members_role"
        ),
        CheckConstraint(
            "status IN ('ACTIVE','REMOVED')", name="ck_family_members_status"
        ),
        Index("ix_family_members_user_status", "user_id", "status"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    circle_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("family_circles.id", ondelete="CASCADE"), nullable=False
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    role: Mapped[str] = mapped_column(String(12), default="VIEWER", nullable=False)
    status: Mapped[str] = mapped_column(String(10), default="ACTIVE", nullable=False)
    can_view_medications: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    can_manage_medications: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    can_view_appointments: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    can_manage_appointments: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    can_view_documents: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    can_view_dependents: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    can_view_adherence: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    share_medications: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    share_appointments: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    share_documents: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    share_adherence: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    joined_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class FamilyInvitation(Base):
    """Only a digest of the bearer invitation token is persisted."""

    __tablename__ = "family_invitations"
    __table_args__ = (
        CheckConstraint(
            "role IN ('CAREGIVER','VIEWER')", name="ck_family_invitations_role"
        ),
        Index("ix_family_invitations_circle_created", "circle_id", "created_at"),
        Index("ix_family_invitations_expires", "expires_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    circle_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("family_circles.id", ondelete="CASCADE"), nullable=False
    )
    invited_by_user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    email: Mapped[str] = mapped_column(String(254), nullable=False)
    role: Mapped[str] = mapped_column(String(12), nullable=False)
    permissions: Mapped[dict] = mapped_column(JSON, nullable=False, default=dict)
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    accepted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    rejected_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class FamilyDependent(Base):
    """A dependent profile; health details are private to the circle until granted."""

    __tablename__ = "family_dependents"
    __table_args__ = (
        Index("ix_family_dependents_circle", "circle_id", "created_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    circle_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("family_circles.id", ondelete="CASCADE"), nullable=False
    )
    created_by_user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    full_name: Mapped[str] = mapped_column(String(100), nullable=False)
    relationship_label: Mapped[str] = mapped_column(String(40), nullable=False)
    birth_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    blood_group: Mapped[str | None] = mapped_column(String(5), nullable=True)
    allergies: Mapped[str | None] = mapped_column(String(500), nullable=True)
    emergency_contact: Mapped[str | None] = mapped_column(String(30), nullable=True)
    notes: Mapped[str | None] = mapped_column(String(500), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class FamilyAuditEvent(Base):
    """Append-only security audit trail. No update/delete API is provided."""

    __tablename__ = "family_audit_events"
    __table_args__ = (
        Index("ix_family_audit_circle_created", "circle_id", "created_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    circle_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("family_circles.id", ondelete="CASCADE"), nullable=False
    )
    actor_user_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    target_user_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    action: Mapped[str] = mapped_column(String(60), nullable=False)
    resource_type: Mapped[str] = mapped_column(String(40), nullable=False)
    resource_id: Mapped[str | None] = mapped_column(String(36), nullable=True)
    details: Mapped[dict] = mapped_column(JSON, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )



class Document(Base):
    """Metadata of one private health document. The file is in DocumentStorage."""

    __tablename__ = "documents"
    __table_args__ = (
        CheckConstraint(
            "category IN ('prescription','lab_report','medical_record','doctor_note','other')",
            name="ck_documents_category",
        ),
        CheckConstraint("file_size > 0", name="ck_documents_size_positive"),
        Index("ix_documents_user_created", "user_id", "created_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    title: Mapped[str] = mapped_column(String(120))
    description: Mapped[str | None] = mapped_column(String(500), nullable=True)
    category: Mapped[str] = mapped_column(String(20))
    file_name: Mapped[str] = mapped_column(String(150))
    storage_key: Mapped[str] = mapped_column(String(100), unique=True)
    content_type: Mapped[str] = mapped_column(String(50))
    file_size: Mapped[int] = mapped_column(Integer)
    medication_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("medications.id", ondelete="SET NULL"), nullable=True, index=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class SyncOperation(Base):
    """Idempotency receipt for a client operation submitted during offline sync."""

    __tablename__ = "sync_operations"
    __table_args__ = (
        UniqueConstraint("user_id", "operation_id", name="uq_sync_operation_user_id"),
        Index("ix_sync_operations_user_created", "user_id", "created_at"),
        CheckConstraint("status IN ('processing','applied','rejected')", name="ck_sync_operations_status"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    operation_id: Mapped[uuid.UUID] = mapped_column(Uuid, nullable=False)
    operation_type: Mapped[str] = mapped_column(String(40), nullable=False)
    payload_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    status: Mapped[str] = mapped_column(String(12), nullable=False, default="processing")
    result: Mapped[dict] = mapped_column(JSON, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now())


class EmergencyContact(Base):
    """A person one user wants to reach in an emergency."""

    __tablename__ = "emergency_contacts"
    __table_args__ = (
        UniqueConstraint("user_id", "phone_key", name="uq_emergency_contacts_user_phone"),
        Index(
            "uq_emergency_contacts_one_primary",
            "user_id",
            unique=True,
            postgresql_where=text("is_primary"),
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    contact_name: Mapped[str] = mapped_column(String(100))
    phone_number: Mapped[str] = mapped_column(String(20))
    # Last ten digits, so "+91 98765..." and "98765..." count as one number.
    phone_key: Mapped[str] = mapped_column(String(10))
    # Named `relation` here: `relationship` is SQLAlchemy's own function.
    relation: Mapped[str | None] = mapped_column("relationship", String(50), nullable=True)
    is_primary: Mapped[bool] = mapped_column(Boolean, default=False)
    # True = this contact receives emergency alerts.
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class EmergencyAlert(Base):
    """What the app did during an emergency. Never proof of delivery."""

    __tablename__ = "emergency_alerts"
    __table_args__ = (
        CheckConstraint(
            "alert_type IN ('sms','call','location_share')",
            name="ck_emergency_alerts_type",
        ),
        CheckConstraint(
            "status IN ('prepared','user_confirmed','sms_composer_opened',"
            "'call_dialer_opened','cancelled','failed')",
            name="ck_emergency_alerts_status",
        ),
        CheckConstraint(
            "(latitude IS NULL) = (longitude IS NULL)",
            name="ck_emergency_alerts_coordinates",
        ),
        Index("ix_emergency_alerts_user_created", "user_id", "created_at"),
    )

    id: Mapped[uuid.UUID] = mapped_column(Uuid, primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    alert_type: Mapped[str] = mapped_column(String(20))
    message: Mapped[str] = mapped_column(String(1000))
    latitude: Mapped[float | None] = mapped_column(Float, nullable=True)
    longitude: Mapped[float | None] = mapped_column(Float, nullable=True)
    location_timestamp: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    status: Mapped[str] = mapped_column(String(24))
    failure_reason: Mapped[str | None] = mapped_column(String(200), nullable=True)
    # Snapshot of [{name, phone}], so history survives contact edits.
    recipients: Mapped[list] = mapped_column(JSON, default=list)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
