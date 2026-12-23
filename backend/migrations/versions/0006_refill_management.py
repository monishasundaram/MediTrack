"""refill management: decimal stock, units per dose, refills, stock history

Idempotent like earlier revisions. Existing medicines keep their stock; it is
recorded as their opening balance.

Revision ID: 0006
Revises: 0005
"""
import sqlalchemy as sa
from alembic import op

revision = "0006"
down_revision = "0005"
branch_labels = None
depends_on = None

QTY = sa.Numeric(10, 2)


def _timestamp(name: str) -> sa.Column:
    return sa.Column(name, sa.DateTime(timezone=True),
                     server_default=sa.func.now(), nullable=False)


def _owner() -> list[sa.Column]:
    return [
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(),
                  sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("medication_id", sa.Uuid(),
                  sa.ForeignKey("medications.id", ondelete="CASCADE"), nullable=False),
    ]


def upgrade() -> None:
    inspector = sa.inspect(op.get_bind())
    columns = {c["name"]: c for c in inspector.get_columns("medications")}

    for name in ("stock_quantity", "low_stock_threshold"):
        if isinstance(columns[name]["type"], sa.Integer):
            op.alter_column("medications", name, type_=QTY, existing_nullable=False)

    if "stock_unit" not in columns:
        op.add_column("medications", sa.Column(
            "stock_unit", sa.String(12), server_default="units", nullable=False))
        op.execute(
            "UPDATE medications SET stock_unit = CASE form "
            "WHEN 'tablet' THEN 'tablets' WHEN 'capsule' THEN 'capsules' "
            "WHEN 'syrup' THEN 'ml' WHEN 'drops' THEN 'ml' ELSE 'units' END")
    if "units_per_dose" not in columns:
        op.add_column("medications", sa.Column(
            "units_per_dose", QTY, server_default="1", nullable=False))
        op.create_check_constraint(
            "ck_medications_units_per_dose_positive", "medications", "units_per_dose > 0")
    if "refill_reminder_enabled" not in columns:
        op.add_column("medications", sa.Column(
            "refill_reminder_enabled", sa.Boolean(), server_default=sa.true(),
            nullable=False))
    if "refill_reminder_time" not in columns:
        op.add_column("medications", sa.Column("refill_reminder_time", sa.Time()))
    if "refill_alert_at" not in columns:
        op.add_column("medications", sa.Column(
            "refill_alert_at", sa.DateTime(timezone=True)))

    if "deducted" not in {c["name"] for c in inspector.get_columns("dose_logs")}:
        op.add_column("dose_logs", sa.Column(
            "deducted", QTY, server_default="0", nullable=False))
        # Before this revision every taken dose used exactly one unit.
        op.execute("UPDATE dose_logs SET deducted = 1 WHERE status = 'taken'")

    if not inspector.has_table("refills"):
        op.create_table(
            "refills",
            *_owner(),
            sa.Column("quantity", QTY, nullable=False),
            sa.Column("refill_date", sa.Date(), nullable=False),
            sa.Column("notes", sa.String(300)),
            _timestamp("created_at"),
            _timestamp("updated_at"),
            sa.CheckConstraint("quantity > 0", name="ck_refills_quantity_positive"),
        )
        op.create_index("ix_refills_user_id", "refills", ["user_id"])
        op.create_index("ix_refills_medication_date", "refills",
                        ["medication_id", "refill_date"])

    if not inspector.has_table("stock_transactions"):
        op.create_table(
            "stock_transactions",
            *_owner(),
            sa.Column("kind", sa.String(20), nullable=False),
            sa.Column("change", QTY, nullable=False),
            sa.Column("balance_after", QTY, nullable=False),
            sa.Column("schedule_id", sa.Uuid()),
            sa.Column("scheduled_date", sa.Date()),
            sa.Column("refill_id", sa.Uuid()),
            sa.Column("note", sa.String(300)),
            _timestamp("created_at"),
        )
        op.create_index("ix_stock_transactions_user_id", "stock_transactions", ["user_id"])
        op.create_index("ix_stock_transactions_medication", "stock_transactions",
                        ["medication_id", "created_at"])

    op.execute(
        "INSERT INTO stock_transactions "
        "(id, user_id, medication_id, kind, change, balance_after) "
        "SELECT gen_random_uuid(), m.user_id, m.id, 'opening', "
        "m.stock_quantity, m.stock_quantity FROM medications m "
        "WHERE NOT EXISTS (SELECT 1 FROM stock_transactions t "
        "WHERE t.medication_id = m.id)")


def downgrade() -> None:
    op.drop_table("stock_transactions")
    op.drop_table("refills")
    op.drop_column("dose_logs", "deducted")
    op.drop_constraint("ck_medications_units_per_dose_positive", "medications")
    for name in ("refill_alert_at", "refill_reminder_time", "refill_reminder_enabled",
                 "units_per_dose", "stock_unit"):
        op.drop_column("medications", name)
    for name in ("stock_quantity", "low_stock_threshold"):
        op.alter_column("medications", name, type_=sa.Integer(), existing_nullable=False,
                        postgresql_using=f"floor({name})::integer")
