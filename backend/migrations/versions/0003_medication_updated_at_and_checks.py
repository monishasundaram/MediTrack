"""medications: updated_at column and data-integrity CHECK constraints

Idempotent: skips whatever is already there.

Revision ID: 0003
Revises: 0002
"""
import sqlalchemy as sa
from alembic import op

revision = "0003"
down_revision = "0002"
branch_labels = None
depends_on = None

CHECKS = {
    "ck_medications_stock_non_negative": "stock_quantity >= 0",
    "ck_medications_threshold_non_negative": "low_stock_threshold >= 0",
    "ck_medications_end_after_start": "end_date IS NULL OR end_date >= start_date",
}


def upgrade() -> None:
    inspector = sa.inspect(op.get_bind())

    columns = {c["name"] for c in inspector.get_columns("medications")}
    if "updated_at" not in columns:
        op.add_column(
            "medications",
            sa.Column(
                "updated_at",
                sa.DateTime(timezone=True),
                server_default=sa.func.now(),
                nullable=False,
            ),
        )

    existing = {c["name"] for c in inspector.get_check_constraints("medications")}
    for name, expression in CHECKS.items():
        if name not in existing:
            op.create_check_constraint(name, "medications", expression)


def downgrade() -> None:
    for name in CHECKS:
        op.drop_constraint(name, "medications", type_="check")
    op.drop_column("medications", "updated_at")
