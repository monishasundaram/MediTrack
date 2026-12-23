"""Tests run against a REAL PostgreSQL database named <POSTGRES_DB>_test.

Credentials come from your .env; only the database name is forced (before the
app is imported) so the dev database is never touched.
"""
import os

os.environ["POSTGRES_DB"] = os.environ.get("TEST_POSTGRES_DB", "meditrack_test")
os.environ.setdefault("JWT_SECRET", "test-secret-" + "x" * 40)
os.environ["REQUIRE_MIGRATIONS"] = "false"  # schema comes from create_all here

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text

from app.config import get_settings

settings = get_settings()
assert settings.postgres_db.endswith("_test"), "refusing to run tests on a non-test DB"


def _ensure_test_database() -> None:
    admin_url = settings.database_url.set(database="postgres")
    admin = create_engine(admin_url, isolation_level="AUTOCOMMIT")
    with admin.connect() as conn:
        exists = conn.scalar(
            text("SELECT 1 FROM pg_database WHERE datname = :n"),
            {"n": settings.postgres_db},
        )
        if not exists:
            conn.execute(text(f'CREATE DATABASE "{settings.postgres_db}"'))
    admin.dispose()


_ensure_test_database()

from app.database import Base, SessionLocal, engine  # noqa: E402
from app.main import app  # noqa: E402


@pytest.fixture(scope="session", autouse=True)
def _schema():
    Base.metadata.drop_all(engine)
    Base.metadata.create_all(engine)
    yield
    engine.dispose()


@pytest.fixture(autouse=True)
def _clean_users():
    yield
    with engine.begin() as conn:
        conn.execute(text("TRUNCATE TABLE users CASCADE"))


@pytest.fixture
def client():
    with TestClient(app) as c:
        yield c


@pytest.fixture
def db():
    with SessionLocal() as session:
        yield session


VALID = {
    "full_name": "Asha Rao",
    "email": "asha@example.com",
    "phone": "+919876543210",
    "password": "Str0ngPassw0rd",
}


@pytest.fixture
def valid_payload():
    return dict(VALID)
