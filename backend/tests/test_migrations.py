"""Alembic migrations: fresh install, upgrade of an existing database, and
agreement with the SQLAlchemy models."""
import pytest
from alembic import command
from alembic.autogenerate import compare_metadata
from alembic.runtime.migration import MigrationContext
from sqlalchemy import create_engine, inspect, text

from app.config import get_settings
from app.database import Base
from app.migrations_util import alembic_config, assert_schema_current, head_revision

settings = get_settings()
MIG_DB = f"{settings.postgres_db}_mig"


@pytest.fixture
def mig_engine():
    admin = create_engine(settings.database_url.set(database="postgres"),
                          isolation_level="AUTOCOMMIT")
    with admin.connect() as conn:
        conn.execute(text(f'DROP DATABASE IF EXISTS "{MIG_DB}"'))
        conn.execute(text(f'CREATE DATABASE "{MIG_DB}"'))
    engine = create_engine(settings.database_url.set(database=MIG_DB))
    yield engine
    engine.dispose()
    with admin.connect() as conn:
        conn.execute(text(f'DROP DATABASE IF EXISTS "{MIG_DB}"'))
    admin.dispose()


def run(engine, action, revision):
    cfg = alembic_config()
    with engine.begin() as conn:
        cfg.attributes["connection"] = conn
        getattr(command, action)(cfg, revision)


def test_fresh_database_migrates_to_head_and_matches_the_models(mig_engine):
    run(mig_engine, "upgrade", "head")
    with mig_engine.connect() as conn:
        diffs = compare_metadata(MigrationContext.configure(conn), Base.metadata)
        assert diffs == []
        assert_schema_current(conn)
        tables = set(inspect(conn).get_table_names())
    assert {"users", "password_reset_tokens", "medications", "medication_schedules",
            "dose_logs", "appointments", "notifications", "alembic_version"} <= tables


def test_upgrade_is_repeatable(mig_engine):
    run(mig_engine, "upgrade", "head")
    run(mig_engine, "upgrade", "head")  # no-op, no error
    with mig_engine.connect() as conn:
        assert MigrationContext.configure(conn).get_current_revision() == head_revision()


def test_database_created_before_alembic_is_upgraded_without_data_loss(mig_engine):
    # Simulate the pre-Alembic state: tables exist, no alembic_version, and the
    # medications table lacks updated_at / CHECK constraints (revision 0002 era).
    run(mig_engine, "upgrade", "0002")
    with mig_engine.begin() as conn:
        conn.execute(text("DROP TABLE alembic_version"))
        conn.execute(text(
            "INSERT INTO users (id, full_name, email, phone_number, password_hash) "
            "VALUES ('11111111-1111-1111-1111-111111111111','Old User','old@example.com',"
            "'+911234567890','hash')"))
        conn.execute(text(
            "INSERT INTO medications (id, user_id, name, dosage, form, start_date, "
            "stock_quantity, low_stock_threshold, low_stock_notified, is_active) VALUES "
            "('22222222-2222-2222-2222-222222222222','11111111-1111-1111-1111-111111111111',"
            "'Legacy','5 mg','tablet','2026-01-01',10,5,false,true)"))

    run(mig_engine, "upgrade", "head")

    with mig_engine.connect() as conn:
        assert conn.scalar(text("SELECT name FROM medications")) == "Legacy"
        assert conn.scalar(text("SELECT updated_at IS NOT NULL FROM medications")) is True
        checks = {c["name"] for c in inspect(conn).get_check_constraints("medications")}
        assert "ck_medications_stock_non_negative" in checks
        assert compare_metadata(MigrationContext.configure(conn), Base.metadata) == []


def test_downgrade_then_upgrade_round_trip(mig_engine):
    run(mig_engine, "upgrade", "head")
    run(mig_engine, "downgrade", "base")
    with mig_engine.connect() as conn:
        assert "medications" not in inspect(conn).get_table_names()
    run(mig_engine, "upgrade", "head")
    with mig_engine.connect() as conn:
        assert "medications" in inspect(conn).get_table_names()


def test_outdated_schema_is_reported_clearly(mig_engine):
    run(mig_engine, "upgrade", "0002")
    with mig_engine.connect() as conn:
        with pytest.raises(RuntimeError, match="alembic upgrade head"):
            assert_schema_current(conn)


def test_phase5_upgrade_keeps_stock_and_taken_doses(mig_engine):
    run(mig_engine, "upgrade", "0005")
    with mig_engine.begin() as conn:
        for sql in (
            "INSERT INTO users (id, full_name, email, phone_number, password_hash) VALUES "
            "('11111111-1111-1111-1111-111111111111','U','u@example.com','+911234567890','h')",
            "INSERT INTO medications (id, user_id, name, dosage, form, start_date, "
            "stock_quantity, low_stock_threshold, low_stock_notified, is_active) VALUES "
            "('22222222-2222-2222-2222-222222222222','11111111-1111-1111-1111-111111111111',"
            "'Syrup','5 ml','syrup','2026-01-01',10,5,false,true)",
            "INSERT INTO medication_schedules (id, medication_id, time_of_day) VALUES "
            "('33333333-3333-3333-3333-333333333333',"
            "'22222222-2222-2222-2222-222222222222','08:00')",
            "INSERT INTO dose_logs (id, user_id, schedule_id, scheduled_date, status) VALUES "
            "('44444444-4444-4444-4444-444444444444','11111111-1111-1111-1111-111111111111',"
            "'33333333-3333-3333-3333-333333333333','2026-01-02','taken')",
        ):
            conn.execute(text(sql))
    run(mig_engine, "upgrade", "head")
    with mig_engine.connect() as conn:
        row = conn.execute(text(
            "SELECT stock_quantity, stock_unit, units_per_dose FROM medications")).one()
        assert (row[0], row[1], row[2]) == (10, "ml", 1)
        assert conn.scalar(text("SELECT deducted FROM dose_logs")) == 1
        assert conn.execute(text(
            "SELECT kind, change, balance_after FROM stock_transactions")).all() == [
                ("opening", 10, 10)]


def test_phase6_upgrade_keeps_existing_appointments(mig_engine):
    run(mig_engine, "upgrade", "0006")
    with mig_engine.begin() as conn:
        conn.execute(text(
            "INSERT INTO users (id, full_name, email, phone_number, password_hash) VALUES "
            "('11111111-1111-1111-1111-111111111111','U','u@example.com','+911234567890','h')"))
        conn.execute(text(
            "INSERT INTO appointments (id, user_id, title, starts_at) VALUES "
            "('22222222-2222-2222-2222-222222222222',"
            "'11111111-1111-1111-1111-111111111111','Old visit','2026-01-05T10:00:00Z')"))
    run(mig_engine, "upgrade", "head")
    with mig_engine.connect() as conn:
        row = conn.execute(text(
            "SELECT title, status, appointment_type, remind_24h, "
            "updated_at = created_at FROM appointments")).one()
        assert tuple(row) == ("Old visit", "scheduled", "other", False, True)


def test_soft_delete_upgrade_keeps_circles_and_audit_rows(mig_engine):
    run(mig_engine, "upgrade", "0011")
    with mig_engine.begin() as conn:
        for sql in (
            "INSERT INTO users (id, full_name, email, phone_number, password_hash) VALUES "
            "('11111111-1111-1111-1111-111111111111','U','u@example.com','+911234567890','h')",
            "INSERT INTO family_circles (id, owner_user_id, name) VALUES "
            "('22222222-2222-2222-2222-222222222222',"
            "'11111111-1111-1111-1111-111111111111','Home')",
            "INSERT INTO family_audit_events (id, circle_id, action, resource_type, details) "
            "VALUES ('33333333-3333-3333-3333-333333333333',"
            "'22222222-2222-2222-2222-222222222222','circle.created','circle','{}')",
        ):
            conn.execute(text(sql))
    run(mig_engine, "upgrade", "head")
    with mig_engine.connect() as conn:
        assert conn.scalar(text("SELECT deleted_at FROM family_circles")) is None
        assert conn.scalar(text("SELECT count(*) FROM family_audit_events")) == 1
        assert conn.scalar(text(
            "SELECT tgenabled::text FROM pg_trigger WHERE tgname = "
            "'trg_family_audit_immutable'")) == "O"
