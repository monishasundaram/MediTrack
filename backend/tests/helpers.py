from datetime import datetime, timedelta, timezone

from app.clock import ClientClock, get_client_clock
from app.main import app


def register(client, email="asha@example.com", name="Asha Rao") -> dict:
    """Registers a user for real and returns its Authorization header."""
    r = client.post(
        "/api/auth/register",
        json={
            "full_name": name,
            "email": email,
            "phone": "+919876543210",
            "password": "Str0ngPassw0rd",
        },
    )
    assert r.status_code == 201, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def freeze_clock(now: datetime) -> None:
    app.dependency_overrides[get_client_clock] = lambda: ClientClock(now=now)


def unfreeze_clock() -> None:
    app.dependency_overrides.pop(get_client_clock, None)


def appt_payload(hours: float = 48, **over) -> dict:
    """A valid appointment `hours` from now."""
    when = datetime.now(timezone.utc) + timedelta(hours=hours)
    body = {
        "title": "Cardiology check-up",
        "doctor_name": "Dr. Mehta",
        "location": "City Hospital",
        "speciality": "Cardiology",
        "reason": "Yearly review",
        "appointment_type": "specialist",
        "starts_at": when.isoformat(),
    }
    body.update(over)
    return body


def med_payload(**over) -> dict:
    body = {
        "name": "Metformin",
        "dosage": "500 mg",
        "form": "tablet",
        "times": ["08:00", "20:00"],
        "stock_quantity": 30,
        "low_stock_threshold": 5,
    }
    body.update(over)
    return body
