from collections import defaultdict, deque
from time import monotonic

from fastapi import APIRouter, Depends, Response, status
from sqlalchemy.orm import Session

from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.models import User
from app.schemas import ChangePasswordRequest, ProfileUpdate, TokenResponse, UserOut
from app.security import create_access_token, hash_password, verify_password

router = APIRouter(prefix="/api/users", tags=["users"])

# Process-local guard against guessing the current password with a stolen token.
_FAILURES: dict[str, deque[float]] = defaultdict(deque)
_WINDOW_SECONDS = 300
_MAX_FAILURES = 5


@router.get("/me", response_model=UserOut)
def read_me(user: User = Depends(get_current_user)) -> User:
    return user


@router.patch("/me", response_model=UserOut)
def update_me(body: ProfileUpdate, user: User = Depends(get_current_user),
              db: Session = Depends(get_db)) -> User:
    """Name and phone only. The email is the sign-in and invitation identity."""
    user.full_name = body.full_name
    user.phone_number = body.phone
    db.commit()
    db.refresh(user)
    return user


@router.post("/me/password", response_model=TokenResponse)
def change_password(body: ChangePasswordRequest, user: User = Depends(get_current_user),
                    db: Session = Depends(get_db)) -> TokenResponse:
    """Signs out other sessions and returns a new token for this one."""
    failures = _FAILURES[str(user.id)]
    now = monotonic()
    while failures and now - failures[0] > _WINDOW_SECONDS:
        failures.popleft()
    if len(failures) >= _MAX_FAILURES:
        raise AppError(429, "rate_limited", "Too many attempts. Please wait a few minutes.")
    # 400, not 401: a wrong password must not end the current session.
    if not verify_password(body.current_password, user.password_hash):
        failures.append(now)
        raise AppError(400, "wrong_password", "Your current password is not correct.",
                       fields={"current_password": "Incorrect password."})
    failures.clear()
    user.password_hash = hash_password(body.new_password)
    user.token_version += 1
    db.commit()
    db.refresh(user)
    token, expires_in = create_access_token(user.id, user.token_version)
    return TokenResponse(access_token=token, expires_in=expires_in,
                         user=UserOut.model_validate(user))


@router.post("/me/logout-all", status_code=status.HTTP_204_NO_CONTENT)
def logout_all(user: User = Depends(get_current_user),
               db: Session = Depends(get_db)) -> Response:
    user.token_version += 1
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
