"""appointment management: speciality, reason, type, status, reminders

Idempotent like earlier revisions. Existing appointments are kept as
"scheduled", type "other", with no reminders.

Revision ID: 0007
Revises: 0006
"""
import sqlalchemy as sa
from alembic import op

revision = "0007"
down_revision = "0006"
branch_labels = None
depends_on = None

_STATUS = "status IN ('scheduled','completed','cancelled')"
_TYPE = (
    "appointment_type IN ('general','follow_up','dental','eye','lab_test',"
    "'specialist','other')"
)
_NEW = ("speciality", "reason", "appointment_type", "contact_number", "status",
        "remind_24h", "remind_1h", "remind_30m", "updated_at")


def upgrade() -> None:
    inspector = sa.inspect(op.get_bind())
    existing = {c["name"] for c in inspector.get_columns("appointments")}

    def add(column: sa.Column) -> None:
        if column.name not in existing:
            op.add_column("appointments", column)

    add(sa.Column("speciality", sa.String(60)))
    add(sa.Column("reason", sa.String(300)))
    add(sa.Column("appointment_type", sa.String(20), server_default="other",
                  nullable=False))
    add(sa.Column("contact_number", sa.String(30)))
    add(sa.Column("status", sa.String(12), server_default="scheduled", nullable=False))
    for name in ("remind_24h", "remind_1h", "remind_30m"):
        add(sa.Column(name, sa.Boolean(), server_default=sa.false(), nullable=False))
    add(sa.Column("updated_at", sa.DateTime(timezone=True),
                  server_default=sa.func.now(), nullable=False))
    if "updated_at" not in existing:
        op.execute("UPDATE appointments SET updated_at = created_at")

    checks = {c["name"] for c in inspector.get_check_constraints("appointments")}
    if "ck_appointments_status" not in checks:
        op.create_check_constraint("ck_appointments_status", "appointments", _STATUS)
    if "ck_appointments_type" not in checks:
        op.create_check_constraint("ck_appointments_type", "appointments", _TYPE)

    indexes = {i["name"] for i in inspector.get_indexes("appointments")}
    if "ix_appointments_user_status_starts" not in indexes:
        op.create_index("ix_appointments_user_status_starts", "appointments",
                        ["user_id", "status", "starts_at"])


def downgrade() -> None:
    op.drop_index("ix_appointments_user_status_starts", table_name="appointments")
    op.drop_constraint("ck_appointments_type", "appointments")
    op.drop_constraint("ck_appointments_status", "appointments")
    for name in reversed(_NEW):
        op.drop_column("appointments", name)
