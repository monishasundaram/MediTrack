import uuid
from datetime import datetime, timedelta, timezone

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError

from app.config import get_settings

_hasher = PasswordHasher()  # Argon2id with library defaults
# Verified against when the email is unknown, so timing doesn't reveal accounts.
_DUMMY_HASH = _hasher.hash("meditrack-dummy-password")


def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(password: str, password_hash: str | None) -> bool:
    try:
        return _hasher.verify(password_hash or _DUMMY_HASH, password) and bool(
            password_hash
        )
    except (VerificationError, InvalidHashError):
        return False


def needs_rehash(password_hash: str) -> bool:
    return _hasher.check_needs_rehash(password_hash)


def create_access_token(user_id: uuid.UUID, version: int = 0) -> tuple[str, int]:
    """Returns (token, lifetime in seconds)."""
    settings = get_settings()
    now = datetime.now(timezone.utc)
    lifetime = timedelta(minutes=settings.access_token_expire_minutes)
    payload = {
        "sub": str(user_id),
        "type": "access",
        "ver": version,
        "iat": now,
        "exp": now + lifetime,
    }
    token = jwt.encode(
        payload,
        settings.jwt_secret.get_secret_value(),
        algorithm=settings.jwt_algorithm,
    )
    return token, int(lifetime.total_seconds())


def decode_access_claims(token: str) -> tuple[uuid.UUID, int]:
    """Raises jwt.ExpiredSignatureError / jwt.InvalidTokenError / ValueError."""
    settings = get_settings()
    payload = jwt.decode(
        token,
        settings.jwt_secret.get_secret_value(),
        algorithms=[settings.jwt_algorithm],
        options={"require": ["exp", "sub", "iat"]},
    )
    if payload.get("type") != "access":
        raise jwt.InvalidTokenError("wrong token type")
    # Tokens issued before versions existed count as version 0.
    return uuid.UUID(payload["sub"]), int(payload.get("ver", 0))


def decode_access_token(token: str) -> uuid.UUID:
    return decode_access_claims(token)[0]
