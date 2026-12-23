"""medications, schedules, dose logs, appointments, notifications

Idempotent (see 0001).

Revision ID: 0002
Revises: 0001
"""
import sqlalchemy as sa
from alembic import op

revision = "0002"
down_revision = "0001"
branch_labels = None
depends_on = None


def _has_table(name: str) -> bool:
    return sa.inspect(op.get_bind()).has_table(name)


def _user_fk() -> sa.ForeignKey:
    return sa.ForeignKey("users.id", ondelete="CASCADE")


def upgrade() -> None:
    if not _has_table("medications"):
        op.create_table(
            "medications",
            sa.Column("id", sa.Uuid(), primary_key=True),
            sa.Column("user_id", sa.Uuid(), _user_fk(), nullable=False),
            sa.Column("name", sa.String(100), nullable=False),
            sa.Column("dosage", sa.String(50), nullable=False),
            sa.Column("form", sa.String(20), nullable=False),
            sa.Column("instructions", sa.String(300), nullable=True),
            sa.Column("start_date", sa.Date(), nullable=False),
            sa.Column("end_date", sa.Date(), nullable=True),
            sa.Column("stock_quantity", sa.Integer(), nullable=False),
            sa.Column("low_stock_threshold", sa.Integer(), nullable=False),
            sa.Column("low_stock_notified", sa.Boolean(), nullable=False),
            sa.Column("is_active", sa.Boolean(), nullable=False),
            sa.Column(
                "created_at",
                sa.DateTime(timezone=True),
                server_default=sa.func.now(),
                nullable=False,
            ),
        )
        op.create_index("ix_medications_user_id", "medications", ["user_id"])

    if not _has_table("medication_schedules"):
        op.create_table(
            "medication_schedules",
            sa.Column("id", sa.Uuid(), primary_key=True),
            sa.Column(
                "medication_id",
                sa.Uuid(),
                sa.ForeignKey("medications.id", ondelete="CASCADE"),
                nullable=False,
            ),
            sa.Column("time_of_day", sa.Time(), nullable=False),
            sa.UniqueConstraint("medication_id", "time_of_day"),
        )
        op.create_index(
            "ix_medication_schedules_medication_id",
            "medication_schedules",
            ["medication_id"],
        )

    if not _has_table("dose_logs"):
        op.create_table(
            "dose_logs",
            sa.Column("id", sa.Uuid(), primary_key=True),
            sa.Column("user_id", sa.Uuid(), _user_fk(), nullable=False),
            sa.Column(
                "schedule_id",
                sa.Uuid(),
                sa.ForeignKey("medication_schedules.id", ondelete="CASCADE"),
                nullable=False,
            ),
            sa.Column("scheduled_date", sa.Date(), nullable=False),
            sa.Column("status", sa.String(10), nullable=False),
            sa.Column(
                "recorded_at",
                sa.DateTime(timezone=True),
                server_default=sa.func.now(),
                nullable=False,
            ),
            sa.UniqueConstraint("schedule_id", "scheduled_date"),
        )
        op.create_index("ix_dose_logs_user_id", "dose_logs", ["user_id"])
        op.create_index("ix_dose_logs_schedule_id", "dose_logs", ["schedule_id"])

    if not _has_table("appointments"):
        op.create_table(
            "appointments",
            sa.Column("id", sa.Uuid(), primary_key=True),
            sa.Column("user_id", sa.Uuid(), _user_fk(), nullable=False),
            sa.Column("title", sa.String(120), nullable=False),
            sa.Column("doctor_name", sa.String(100), nullable=True),
            sa.Column("location", sa.String(200), nullable=True),
            sa.Column("notes", sa.String(500), nullable=True),
            sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column(
                "created_at",
                sa.DateTime(timezone=True),
                server_default=sa.func.now(),
                nullable=False,
            ),
        )
        op.create_index("ix_appointments_user_id", "appointments", ["user_id"])
        op.create_index("ix_appointments_starts_at", "appointments", ["starts_at"])

    if not _has_table("notifications"):
        op.create_table(
            "notifications",
            sa.Column("id", sa.Uuid(), primary_key=True),
            sa.Column("user_id", sa.Uuid(), _user_fk(), nullable=False),
            sa.Column("kind", sa.String(20), nullable=False),
            sa.Column("title", sa.String(120), nullable=False),
            sa.Column("body", sa.String(300), nullable=False),
            sa.Column("is_read", sa.Boolean(), nullable=False),
            sa.Column(
                "created_at",
                sa.DateTime(timezone=True),
                server_default=sa.func.now(),
                nullable=False,
            ),
        )
        op.create_index("ix_notifications_user_id", "notifications", ["user_id"])


def downgrade() -> None:
    for table in (
        "notifications",
        "appointments",
        "dose_logs",
        "medication_schedules",
        "medications",
    ):
        op.drop_table(table)
