"""Helpers for locating migrations and checking the schema is up to date."""
from pathlib import Path

from alembic.config import Config
from alembic.runtime.migration import MigrationContext
from alembic.script import ScriptDirectory
from sqlalchemy.engine import Connection

MIGRATIONS_DIR = Path(__file__).resolve().parent.parent / "migrations"


def alembic_config() -> Config:
    cfg = Config()  # no ini file: nothing here reconfigures logging
    cfg.set_main_option("script_location", str(MIGRATIONS_DIR))
    return cfg


def head_revision() -> str | None:
    return ScriptDirectory.from_config(alembic_config()).get_current_head()


def assert_schema_current(connection: Connection) -> None:
    current = MigrationContext.configure(connection).get_current_revision()
    head = head_revision()
    if current != head:
        raise RuntimeError(
            f"Database schema is at revision {current!r} but the code expects "
            f"{head!r}. Run:  alembic upgrade head"
        )
