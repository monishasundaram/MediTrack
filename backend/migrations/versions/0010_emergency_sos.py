"""emergency contacts and SOS alert history

Revision ID: 0010
Revises: 0009
"""
import sqlalchemy as sa
from alembic import op

revision = "0010"
down_revision = "0009"
branch_labels = None
depends_on = None


def _timestamp(name: str) -> sa.Column:
    return sa.Column(name, sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False)


def _user_id() -> sa.Column:
    return sa.Column(
        "user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )


def upgrade() -> None:
    op.create_table(
        "emergency_contacts",
        sa.Column("id", sa.Uuid(), primary_key=True),
        _user_id(),
        sa.Column("contact_name", sa.String(100), nullable=False),
        sa.Column("phone_number", sa.String(20), nullable=False),
        sa.Column("phone_key", sa.String(10), nullable=False),
        sa.Column("relationship", sa.String(50), nullable=True),
        sa.Column("is_primary", sa.Boolean(), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        _timestamp("created_at"),
        _timestamp("updated_at"),
        sa.UniqueConstraint("user_id", "phone_key", name="uq_emergency_contacts_user_phone"),
    )
    op.create_index("ix_emergency_contacts_user_id", "emergency_contacts", ["user_id"])
    op.create_index(
        "uq_emergency_contacts_one_primary",
        "emergency_contacts",
        ["user_id"],
        unique=True,
        postgresql_where=sa.text("is_primary"),
    )

    op.create_table(
        "emergency_alerts",
        sa.Column("id", sa.Uuid(), primary_key=True),
        _user_id(),
        sa.Column("alert_type", sa.String(20), nullable=False),
        sa.Column("message", sa.String(1000), nullable=False),
        sa.Column("latitude", sa.Float(), nullable=True),
        sa.Column("longitude", sa.Float(), nullable=True),
        sa.Column("location_timestamp", sa.DateTime(timezone=True), nullable=True),
        sa.Column("status", sa.String(24), nullable=False),
        sa.Column("failure_reason", sa.String(200), nullable=True),
        sa.Column("recipients", sa.JSON(), nullable=False),
        _timestamp("created_at"),
        sa.CheckConstraint(
            "alert_type IN ('sms','call','location_share')", name="ck_emergency_alerts_type"
        ),
        sa.CheckConstraint(
            "status IN ('prepared','user_confirmed','sms_composer_opened',"
            "'call_dialer_opened','cancelled','failed')",
            name="ck_emergency_alerts_status",
        ),
        sa.CheckConstraint(
            "(latitude IS NULL) = (longitude IS NULL)", name="ck_emergency_alerts_coordinates"
        ),
    )
    op.create_index(
        "ix_emergency_alerts_user_created", "emergency_alerts", ["user_id", "created_at"]
    )


def downgrade() -> None:
    op.drop_table("emergency_alerts")
    op.drop_table("emergency_contacts")
