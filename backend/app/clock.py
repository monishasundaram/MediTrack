"""The server does not know the user's time zone, so the app sends its UTC
offset (minutes) with date-dependent requests. Only the caller's own view of
"today" depends on it, so trusting it is safe."""
from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone

from fastapi import Query


@dataclass(frozen=True)
class ClientClock:
    now: datetime  # naive local wall-clock time of the caller
    utc_offset: int = 0  # minutes east of UTC that `now` was shifted by

    @property
    def today(self) -> date:
        return self.now.date()


def get_client_clock(
    utc_offset: int = Query(0, ge=-840, le=840, description="Minutes east of UTC"),
) -> ClientClock:
    utc_now = datetime.now(timezone.utc).replace(tzinfo=None)
    return ClientClock(now=utc_now + timedelta(minutes=utc_offset), utc_offset=utc_offset)
