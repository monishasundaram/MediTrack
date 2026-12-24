"""family and caregiver management

Revision ID: 0008
Revises: 0007
"""
import sqlalchemy as sa
from alembic import op

revision = "0008"
down_revision = "0007"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "family_circles",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("owner_user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("name", sa.String(80), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_family_circles_owner", "family_circles", ["owner_user_id"])

    op.create_table(
        "family_members",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("circle_id", sa.Uuid(), sa.ForeignKey("family_circles.id", ondelete="CASCADE"), nullable=False),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("role", sa.String(12), server_default="VIEWER", nullable=False),
        sa.Column("status", sa.String(10), server_default="ACTIVE", nullable=False),
        sa.Column("can_view_medications", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("can_manage_medications", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("can_view_appointments", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("can_manage_appointments", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("can_view_documents", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("can_view_dependents", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("can_view_adherence", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("share_medications", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("share_appointments", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("share_documents", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("share_adherence", sa.Boolean(), server_default=sa.false(), nullable=False),
        sa.Column("joined_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.UniqueConstraint("circle_id", "user_id", name="uq_family_member_circle_user"),
        sa.CheckConstraint("role IN ('OWNER','CAREGIVER','VIEWER')", name="ck_family_members_role"),
        sa.CheckConstraint("status IN ('ACTIVE','REMOVED')", name="ck_family_members_status"),
    )
    op.create_index("ix_family_members_user_status", "family_members", ["user_id", "status"])

    op.create_table(
        "family_invitations",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("circle_id", sa.Uuid(), sa.ForeignKey("family_circles.id", ondelete="CASCADE"), nullable=False),
        sa.Column("invited_by_user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("email", sa.String(254), nullable=False),
        sa.Column("role", sa.String(12), nullable=False),
        sa.Column("permissions", sa.JSON(), nullable=False),
        sa.Column("token_hash", sa.String(64), nullable=False, unique=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("accepted_at", sa.DateTime(timezone=True)),
        sa.Column("rejected_at", sa.DateTime(timezone=True)),
        sa.Column("revoked_at", sa.DateTime(timezone=True)),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.CheckConstraint("role IN ('CAREGIVER','VIEWER')", name="ck_family_invitations_role"),
    )
    op.create_index("ix_family_invitations_circle_created", "family_invitations", ["circle_id", "created_at"])
    op.create_index("ix_family_invitations_expires", "family_invitations", ["expires_at"])

    op.create_table(
        "family_dependents",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("circle_id", sa.Uuid(), sa.ForeignKey("family_circles.id", ondelete="CASCADE"), nullable=False),
        sa.Column("created_by_user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("full_name", sa.String(100), nullable=False),
        sa.Column("relationship_label", sa.String(40), nullable=False),
        sa.Column("birth_date", sa.Date()),
        sa.Column("blood_group", sa.String(5)),
        sa.Column("allergies", sa.String(500)),
        sa.Column("emergency_contact", sa.String(30)),
        sa.Column("notes", sa.String(500)),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_family_dependents_circle", "family_dependents", ["circle_id", "created_at"])

    op.create_table(
        "family_audit_events",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("circle_id", sa.Uuid(), sa.ForeignKey("family_circles.id", ondelete="CASCADE"), nullable=False),
        sa.Column("actor_user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="SET NULL"), nullable=True),
        sa.Column("target_user_id", sa.Uuid(), sa.ForeignKey("users.id", ondelete="SET NULL")),
        sa.Column("action", sa.String(60), nullable=False),
        sa.Column("resource_type", sa.String(40), nullable=False),
        sa.Column("resource_id", sa.String(36)),
        sa.Column("details", sa.JSON(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
    )
    op.create_index("ix_family_audit_circle_created", "family_audit_events", ["circle_id", "created_at"])

    # PostgreSQL-level protection makes the audit trail append-only even if a
    # future API route accidentally exposes a mutation.
    op.execute("""
        CREATE FUNCTION prevent_family_audit_mutation() RETURNS trigger AS $$
        BEGIN
            RAISE EXCEPTION 'family audit events are append-only';
        END;
        $$ LANGUAGE plpgsql
    """)
    op.execute("""
        CREATE TRIGGER trg_family_audit_immutable
        BEFORE UPDATE OR DELETE ON family_audit_events
        FOR EACH ROW EXECUTE FUNCTION prevent_family_audit_mutation()
    """)


def downgrade() -> None:
    op.execute("DROP TRIGGER IF EXISTS trg_family_audit_immutable ON family_audit_events")
    op.execute("DROP FUNCTION IF EXISTS prevent_family_audit_mutation()")
    op.drop_index("ix_family_audit_circle_created", table_name="family_audit_events")
    op.drop_table("family_audit_events")
    op.drop_index("ix_family_dependents_circle", table_name="family_dependents")
    op.drop_table("family_dependents")
    op.drop_index("ix_family_invitations_expires", table_name="family_invitations")
    op.drop_index("ix_family_invitations_circle_created", table_name="family_invitations")
    op.drop_table("family_invitations")
    op.drop_index("ix_family_members_user_status", table_name="family_members")
    op.drop_table("family_members")
    op.drop_index("ix_family_circles_owner", table_name="family_circles")
    op.drop_table("family_circles")
