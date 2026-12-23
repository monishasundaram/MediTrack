"""private health documents (metadata only; files live outside the database)

Idempotent like earlier revisions.

Revision ID: 0005
Revises: 0004
"""
import sqlalchemy as sa
from alembic import op

revision = "0005"
down_revision = "0004"
branch_labels = None
depends_on = None


def upgrade() -> None:
    if sa.inspect(op.get_bind()).has_table("documents"):
        return
    op.create_table(
        "documents",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(),
                  sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("title", sa.String(120), nullable=False),
        sa.Column("description", sa.String(500), nullable=True),
        sa.Column("category", sa.String(20), nullable=False),
        sa.Column("file_name", sa.String(150), nullable=False),
        sa.Column("storage_key", sa.String(100), nullable=False),
        sa.Column("content_type", sa.String(50), nullable=False),
        sa.Column("file_size", sa.Integer(), nullable=False),
        sa.Column("medication_id", sa.Uuid(),
                  sa.ForeignKey("medications.id", ondelete="SET NULL"), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True),
                  server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True),
                  server_default=sa.func.now(), nullable=False),
        sa.UniqueConstraint("storage_key"),
        sa.CheckConstraint(
            "category IN ('prescription','lab_report','medical_record','doctor_note','other')",
            name="ck_documents_category"),
        sa.CheckConstraint("file_size > 0", name="ck_documents_size_positive"),
    )
    op.create_index("ix_documents_medication_id", "documents", ["medication_id"])
    op.create_index("ix_documents_user_created", "documents", ["user_id", "created_at"])


def downgrade() -> None:
    op.drop_table("documents")
