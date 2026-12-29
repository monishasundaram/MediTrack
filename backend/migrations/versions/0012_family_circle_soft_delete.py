"""soft delete for family circles

A circle cannot be physically deleted: its cascade would delete rows from
family_audit_events, which the append-only trigger rightly refuses.

Revision ID: 0012
Revises: 0011
"""
import sqlalchemy as sa
from alembic import op

revision = "0012"
down_revision = "0011"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "family_circles",
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
    )


def downgrade() -> None:
    # Dropping the column would silently bring deleted circles back to life.
    circles = sa.table("family_circles", sa.column("deleted_at"))
    deleted = op.get_bind().scalar(
        sa.select(sa.func.count()).select_from(circles)
        .where(circles.c.deleted_at.is_not(None))
    )
    if deleted:
        raise RuntimeError(
            f"Refusing to downgrade: {deleted} deleted family circle(s) would reappear."
        )
    op.drop_column("family_circles", "deleted_at")
