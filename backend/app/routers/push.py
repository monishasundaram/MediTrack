"""Browser push subscriptions. Sending notifications is not implemented yet."""
from urllib.parse import urlsplit

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import delete
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.deps import get_current_user
from app.models import PushSubscription, User

router = APIRouter(prefix="/api/push", tags=["push"])

# The server will later POST to these URLs, so only real push services are
# accepted. Otherwise a user could point it at an internal address.
_HOSTS = (
    "fcm.googleapis.com",
    "updates.push.services.mozilla.com",
    "web.push.apple.com",
    ".notify.windows.com",
)


class Keys(BaseModel):
    p256dh: str = Field(pattern=r"^[A-Za-z0-9_-]{80,100}=?$")
    auth: str = Field(pattern=r"^[A-Za-z0-9_-]{16,48}={0,2}$")


class Endpoint(BaseModel):
    endpoint: str = Field(max_length=1000)


class Subscription(Endpoint):
    keys: Keys

    @field_validator("endpoint")
    @classmethod
    def _known_push_service(cls, value: str) -> str:
        url = urlsplit(value)
        host = url.netloc.lower()
        known = any(
            host.endswith(h) if h.startswith(".") else host == h for h in _HOSTS
        )
        if url.scheme != "https" or not known or "\\" in value:
            raise ValueError("Unsupported push service.")
        return value


@router.get("/public-key")
def public_key() -> dict[str, str | None]:
    return {"public_key": get_settings().vapid_public_key or None}


@router.put("/subscription", status_code=204)
def subscribe(
    body: Subscription,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    values = {"user_id": user.id, "p256dh": body.keys.p256dh, "auth": body.keys.auth}
    # One row per browser: whoever signed in last on it owns it.
    db.execute(
        insert(PushSubscription)
        .values(endpoint=body.endpoint, **values)
        .on_conflict_do_update(index_elements=["endpoint"], set_=values)
    )
    db.commit()


@router.delete("/subscription", status_code=204)
def unsubscribe(
    body: Endpoint,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> None:
    db.execute(
        delete(PushSubscription).where(
            PushSubscription.endpoint == body.endpoint,
            PushSubscription.user_id == user.id,
        )
    )
    db.commit()
