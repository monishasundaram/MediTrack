from fastapi import APIRouter, BackgroundTasks, Depends, status
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.database import get_db
from app.deps import get_current_user
from app.errors import AppError
from app.models import User
from app import password_reset
from app.schemas import (
    ForgotPasswordRequest,
    LoginRequest,
    MessageResponse,
    RegisterRequest,
    ResetPasswordRequest,
    TokenResponse,
    UserOut,
)
from app.security import (
    create_access_token,
    hash_password,
    needs_rehash,
    verify_password,
)

router = APIRouter(prefix="/api/auth", tags=["auth"])

def _email_taken() -> AppError:
    return AppError(
        409,
        "email_already_registered",
        "An account with this email already exists. Try logging in instead.",
        fields={"email": "This email is already registered."},
    )


def get_user_by_email(db: Session, email: str) -> User | None:
    return db.scalar(select(User).where(User.email == email))


def _token_response(user: User) -> TokenResponse:
    token, expires_in = create_access_token(user.id, user.token_version)
    return TokenResponse(
        access_token=token, expires_in=expires_in, user=UserOut.model_validate(user)
    )


@router.post("/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
def register(body: RegisterRequest, db: Session = Depends(get_db)) -> TokenResponse:
    if get_user_by_email(db, body.email) is not None:
        raise _email_taken()

    user = User(
        full_name=body.full_name,
        email=body.email,
        phone_number=body.phone,
        password_hash=hash_password(body.password),
    )
    db.add(user)
    try:
        db.commit()
    except IntegrityError:
        # Two simultaneous sign-ups with the same email: the DB constraint wins.
        db.rollback()
        raise _email_taken()
    db.refresh(user)
    return _token_response(user)


@router.post("/login", response_model=TokenResponse)
def login(body: LoginRequest, db: Session = Depends(get_db)) -> TokenResponse:
    user = get_user_by_email(db, body.email)
    # Same response for "no such email" and "wrong password".
    if not verify_password(body.password, user.password_hash if user else None):
        raise AppError(
            401, "invalid_credentials", "Incorrect email or password.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    assert user is not None
    if needs_rehash(user.password_hash):
        user.password_hash = hash_password(body.password)
        db.commit()
    return _token_response(user)


@router.get("/me", response_model=UserOut)
def me(user: User = Depends(get_current_user)) -> User:
    """Lets the app validate a saved token on startup."""
    return user


@router.post("/forgot-password", response_model=MessageResponse, status_code=status.HTTP_202_ACCEPTED)
def forgot_password(body: ForgotPasswordRequest, background: BackgroundTasks) -> MessageResponse:
    """Always answers the same way, whether or not the email has an account.
    The lookup and the email happen after the response is sent."""
    background.add_task(password_reset.request_reset, body.email)
    return MessageResponse(
        message="If an account exists for that email, a reset link has been sent."
    )


@router.post("/reset-password", response_model=MessageResponse)
def reset_password(body: ResetPasswordRequest, db: Session = Depends(get_db)) -> MessageResponse:
    password_reset.reset_password(db, body.token, body.new_password)
    return MessageResponse(message="Your password has been updated. You can log in now.")
