from datetime import datetime, timedelta, timezone

from tests.helpers import register


def appt(offset_hours: float, **over) -> dict:
    when = datetime.now(timezone.utc) + timedelta(hours=offset_hours)
    body = {
        "title": "Cardiology check-up",
        "doctor_name": "Dr. Mehta",
        "location": "City Hospital",
        "starts_at": when.isoformat(),
    }
    body.update(over)
    return body


def test_create_and_fetch_appointment(client):
    h = register(client)
    r = client.post("/api/appointments", json=appt(48), headers=h)
    assert r.status_code == 201, r.text
    got = client.get(f"/api/appointments/{r.json()['id']}", headers=h)
    assert got.status_code == 200 and got.json()["doctor_name"] == "Dr. Mehta"


def test_upcoming_excludes_past_and_is_sorted(client):
    h = register(client)
    client.post("/api/appointments", json=appt(-24, title="Past"), headers=h)
    client.post("/api/appointments", json=appt(72, title="Later"), headers=h)
    client.post("/api/appointments", json=appt(24, title="Sooner"), headers=h)
    items = client.get("/api/appointments/upcoming", headers=h).json()["items"]
    assert [a["title"] for a in items] == ["Sooner", "Later"]


def test_appointment_requires_timezone_and_title(client):
    h = register(client)
    r = client.post("/api/appointments", json=appt(5, starts_at="2026-12-20T10:00:00"), headers=h)
    assert r.status_code == 422
    r = client.post("/api/appointments", json=appt(5, title="  "), headers=h)
    assert r.status_code == 422


def test_delete_appointment(client):
    h = register(client)
    a = client.post("/api/appointments", json=appt(10), headers=h).json()
    assert client.delete(f"/api/appointments/{a['id']}", headers=h).status_code == 204
    assert client.get(f"/api/appointments/{a['id']}", headers=h).status_code == 404


def test_notifications_read_flow(client):
    h = register(client)
    client.post("/api/appointments", json=appt(10), headers=h)
    client.post("/api/appointments", json=appt(20, title="Dentist"), headers=h)
    data = client.get("/api/notifications", headers=h).json()
    assert data["count"] == 2 and data["unread_count"] == 2

    first = data["items"][0]["id"]
    r = client.post(f"/api/notifications/{first}/read", headers=h)
    assert r.status_code == 200 and r.json()["is_read"] is True
    assert client.get("/api/notifications", headers=h).json()["unread_count"] == 1

    client.post("/api/notifications/read-all", headers=h)
    assert client.get("/api/notifications", headers=h).json()["unread_count"] == 0
