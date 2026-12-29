from functools import lru_cache
from pathlib import Path
from typing import Literal

from pydantic import SecretStr, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict
from sqlalchemy.engine import URL


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    postgres_user: str
    postgres_password: SecretStr
    postgres_host: str = "localhost"
    postgres_port: int = 5432
    postgres_db: str = "meditrack"

    jwt_secret: SecretStr
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 60

    app_env: Literal["development", "production"] = "development"

    # Refuse to start if the database schema is behind the code
    # (run `alembic upgrade head`). Tests switch this off.
    require_migrations: bool = True

    # --- password reset / email ---
    reset_token_expire_minutes: int = 30
    reset_request_cooldown_seconds: int = 60
    # Link put in the email. It opens a small web page served by this API
    # (GET /reset-password) whose button hands the token to the app.
    reset_link_base_url: str = "http://localhost:8000/reset-password"
    # Custom scheme the Android app listens for.
    app_deep_link: str = "meditrack:///reset-password"
    # "console" prints the email to the server terminal (development only).
    # "brevo" sends over HTTPS, which works on hosts that block SMTP ports
    # (Render's free web services block 25, 465 and 587).
    email_backend: Literal["console", "smtp", "brevo"] = "console"
    brevo_api_key: SecretStr = SecretStr("")
    smtp_host: str = ""
    smtp_port: int = 587
    smtp_username: str = ""
    smtp_password: SecretStr = SecretStr("")
    smtp_from: str = "MediTrack <no-reply@example.com>"
    smtp_starttls: bool = True

    # --- health documents ---
    # Private folder for uploaded files. Keep it out of any web-served path.
    document_storage_dir: str = "private_storage"
    max_upload_bytes: int = 10 * 1024 * 1024

    # Public medicine-reference providers (secrets stay server-side).
    medicine_reference_timeout_seconds: float = 8.0
    openfda_api_key: SecretStr | None = None

    # Optional OpenAI-compatible explanation provider. Disabled unless fully configured.
    medicine_ai_base_url: str = ""
    medicine_ai_model: str = ""
    medicine_ai_api_key: SecretStr | None = None
    medicine_ai_timeout_seconds: float = 20.0

    # Web Push public key (safe to share). Empty means browser push is off.
    vapid_public_key: str = ""

    # Comma separated list of extra allowed browser origins.
    cors_origins: str = ""
    # Flutter web dev servers run on random localhost ports, so allow any.
    cors_origin_regex: str = r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$"

    @field_validator("jwt_secret")
    @classmethod
    def _secret_is_strong(cls, value: SecretStr) -> SecretStr:
        if len(value.get_secret_value()) < 32:
            raise ValueError(
                "JWT_SECRET must be at least 32 characters. Generate one with: "
                'python -c "import secrets; print(secrets.token_urlsafe(64))"'
            )
        return value

    @model_validator(mode="after")
    def _email_settings_are_safe(self) -> "Settings":
        if self.email_backend == "smtp" and not self.smtp_host:
            raise ValueError("SMTP_HOST is required when EMAIL_BACKEND=smtp")
        if self.email_backend == "brevo" and not self.brevo_api_key.get_secret_value():
            raise ValueError("BREVO_API_KEY is required when EMAIL_BACKEND=brevo")
        if self.app_env == "production" and self.email_backend == "console":
            raise ValueError(
                "EMAIL_BACKEND=console prints reset links to the terminal and "
                "must not be used when APP_ENV=production"
            )
        return self

    @property
    def document_storage_path(self) -> Path:
        path = Path(self.document_storage_dir)
        # Relative paths are relative to backend/, not the current directory.
        return path if path.is_absolute() else Path(__file__).resolve().parent.parent / path

    @property
    def database_url(self) -> URL:
        # URL.create escapes special characters in the password for us.
        return URL.create(
            "postgresql+psycopg",
            username=self.postgres_user,
            password=self.postgres_password.get_secret_value(),
            host=self.postgres_host,
            port=self.postgres_port,
            database=self.postgres_db,
        )

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()  # type: ignore[call-arg]
