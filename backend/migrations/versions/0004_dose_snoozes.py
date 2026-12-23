"""dose snoozes and a dose_logs index for history queries

Idempotent like 0002 / 0003: skips whatever already exists.

Revision ID: 0004
Revises: 0003
"""
import sqlalchemy as sa
from alembic import op

revision = "0004"
down_revision = "0003"
branch_labels = None
depends_on = None


def upgrade() -> None:
    inspector = sa.inspect(op.get_bind())

    if not inspector.has_table("dose_snoozes"):
        op.create_table(
            "dose_snoozes",
            sa.Column("id", sa.Uuid(), primary_key=True),
            sa.Column(
                "user_id",
                sa.Uuid(),
                sa.ForeignKey("users.id", ondelete="CASCADE"),
                nullable=False,
            ),
            sa.Column(
                "schedule_id",
                sa.Uuid(),
                sa.ForeignKey("medication_schedules.id", ondelete="CASCADE"),
                nullable=False,
            ),
            sa.Column("scheduled_date", sa.Date(), nullable=False),
            sa.Column("snoozed_until", sa.DateTime(timezone=True), nullable=False),
            sa.Column("snooze_count", sa.Integer(), nullable=False),
            sa.Column(
                "created_at",
                sa.DateTime(timezone=True),
                server_default=sa.func.now(),
                nullable=False,
            ),
            sa.Column(
                "updated_at",
                sa.DateTime(timezone=True),
                server_default=sa.func.now(),
                nullable=False,
            ),
            sa.UniqueConstraint("schedule_id", "scheduled_date"),
            sa.CheckConstraint("snooze_count >= 1", name="ck_dose_snoozes_count_positive"),
        )
        op.create_index("ix_dose_snoozes_user_id", "dose_snoozes", ["user_id"])
        op.create_index("ix_dose_snoozes_schedule_id", "dose_snoozes", ["schedule_id"])
        op.create_index(
            "ix_dose_snoozes_user_date", "dose_snoozes", ["user_id", "scheduled_date"]
        )

    existing = {i["name"] for i in inspector.get_indexes("dose_logs")}
    if "ix_dose_logs_user_date" not in existing:
        op.create_index(
            "ix_dose_logs_user_date", "dose_logs", ["user_id", "scheduled_date"]
        )


def downgrade() -> None:
    op.drop_index("ix_dose_logs_user_date", table_name="dose_logs")
    op.drop_table("dose_snoozes")
