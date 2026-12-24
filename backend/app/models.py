
import uuid
from datetime import date, datetime, time

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    Numeric,
    String,
    Time,
    UniqueConstraint,
    Uuid,
    func,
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
