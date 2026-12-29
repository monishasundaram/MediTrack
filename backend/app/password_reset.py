import hashlib
import logging
import secrets
import smtplib
from datetime import datetime, timedelta, timezone

from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app import mailer
from app.config import get_settings
from app.database import SessionLocal
from app.errors import AppError
from app.models import PasswordResetToken, User
from app.security import hash_password

logger = logging.getLogger("meditrack.reset")


def _now() -> datetime:
    return datetime.now(timezone.utc)


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def request_reset(email: str) -> None:
    """Runs AFTER the HTTP response is sent (background task), so the response
    time and body are identical whether or not the email has an account."""
    settings = get_settings()
    try:
        with SessionLocal() as db:
            user = db.scalar(select(User).where(User.email == email))
            if user is None:
                return
            now = _now()
            cooldown = now - timedelta(seconds=settings.reset_request_cooldown_seconds)
            recent = db.scalar(
                select(PasswordResetToken.id).where(
                    PasswordResetToken.user_id == user.id,
                    PasswordResetToken.used_at.is_(None),
                    PasswordResetToken.created_at > cooldown,
                )
            )
            if recent is not None:
                return  # one email per cooldown window

            # A newer link replaces every older unused one.
            db.execute(
                update(PasswordResetToken)
                .where(PasswordResetToken.user_id == user.id, PasswordResetToken.used_at.is_(None))
                .values(used_at=now)
            )
            token = secrets.token_urlsafe(32)
            db.add(
                PasswordResetToken(
                    user_id=user.id,
                    token_hash=hash_token(token),
                    created_at=now,
                    expires_at=now + timedelta(minutes=settings.reset_token_expire_minutes),
                )
            )
            db.commit()
            full_name, to = user.full_name, user.email

        link = f"{settings.reset_link_base_url}?token={token}"
        mailer.get_email_sender().send(
            to,
            "Reset your MediTrack password",
            f"Hi {full_name},\n\n"
            "We received a request to reset your MediTrack password. "
            f"Open this link to choose a new one (it works once and expires in "
            f"{settings.reset_token_expire_minutes} minutes):\n\n{link}\n\n"
            "If you didn't ask for this, you can ignore this email. "
            "Your password won't change.\n\n- MediTrack",
        )
    except (smtplib.SMTPException, OSError) as exc:
        # SMTP/network errors carry only server or socket text, never the token.
        logger.error(
            "Reset email could not be sent: %s: %s", type(exc).__name__, str(exc)[:200]
        )
    except Exception as exc:  # anything else: type only, never details or the token
        logger.error("Password reset request failed (%s)", type(exc).__name__)


def reset_password(db: Session, token: str, new_password: str) -> None:
    row = db.scalar(
        select(PasswordResetToken)
        .where(PasswordResetToken.token_hash == hash_token(token))
        .with_for_update()  # two simultaneous uses: only one wins
    )
    if row is None or row.used_at is not None:
        raise AppError(400, "token_invalid", "This reset link is invalid or was already used. Please request a new one.")
    now = _now()
    if row.expires_at <= now:
        raise AppError(410, "token_expired", "This reset link has expired. Please request a new one.")

    user = db.get(User, row.user_id)
    if user is None:  # defensive; the FK cascade normally prevents this
        raise AppError(400, "token_invalid", "This reset link is invalid or was already used. Please request a new one.")
    user.password_hash = hash_password(new_password)
    user.token_version += 1  # sign out every existing session
    db.execute(
        update(PasswordResetToken)
        .where(PasswordResetToken.user_id == row.user_id, PasswordResetToken.used_at.is_(None))
        .values(used_at=now)
    )
    db.commit()
