from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.body_limit import UploadSizeLimit
from app.config import get_settings
from app.database import engine
from app.errors import register_error_handlers
from app.migrations_util import assert_schema_current
from app.routers import (
    appointments,
    auth,
    dashboard,
    documents,
    emergency,
    family,
    medications,
    medicine_reference,
    notifications,
    push,
    stock,
    sync,
    users,
    web,
)


@asynccontextmanager
async def lifespan(_: FastAPI):
    # The schema is managed by Alembic (`alembic upgrade head`), not create_all.
    if get_settings().require_migrations:
        with engine.connect() as connection:
            assert_schema_current(connection)
    yield


def create_app() -> FastAPI:
    settings = get_settings()
    app = FastAPI(title="MediTrack API", version="1.0.2", lifespan=lifespan)

    app.add_middleware(UploadSizeLimit)  # added first, so CORS wraps it
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origin_list,
        allow_origin_regex=settings.cors_origin_regex,
        allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=["Authorization", "Content-Type"],
        allow_credentials=False,  # bearer tokens, no cookies
    )
    register_error_handlers(app)
    app.include_router(auth.router)
    app.include_router(users.router)
    app.include_router(medications.router)
    app.include_router(medicine_reference.router)
    app.include_router(appointments.router)
    app.include_router(notifications.router)
    app.include_router(dashboard.router)
    app.include_router(push.router)
    app.include_router(documents.router)
    app.include_router(family.router)
    app.include_router(stock.router)
    app.include_router(sync.router)
    app.include_router(emergency.router)
    app.include_router(web.router)

    @app.get("/health", tags=["meta"])
    def health() -> dict[str, str]:
        return {"status": "ok"}

    return app


app = create_app()
