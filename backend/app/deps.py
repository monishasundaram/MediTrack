import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.database import get_db
from app.errors import AppError
from app.models import User
from app.security import decode_access_claims

_bearer = HTTPBearer(auto_error=False)
_WWW = {"WWW-Authenticate": "Bearer"}


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: Session = Depends(get_db),
) -> User:
    if credentials is None:
        raise AppError(401, "not_authenticated", "Please sign in.", headers=_WWW)
    try:
        user_id, version = decode_access_claims(credentials.credentials)
    except jwt.ExpiredSignatureError:
        raise AppError(
            401, "token_expired", "Your session has expired. Please sign in again.",
            headers=_WWW,
        )
    except (jwt.InvalidTokenError, ValueError):
        raise AppError(
            401, "token_invalid", "Your session is invalid. Please sign in again.",
            headers=_WWW,
        )
    user = db.get(User, user_id)
    if user is None or user.token_version != version:
        raise AppError(
            401, "token_invalid", "Your session is invalid. Please sign in again.",
            headers=_WWW,
        )
    return user
