"""Phase 6: create/edit/status/delete, validation, filtering, pagination, ownership."""
import uuid
from datetime import datetime, timedelta, timezone

import pytest

from app.models import Appointment
from tests.helpers import appt_payload, register

BASE = "/api/appointments"


def make(client, h, hours=48, **over) -> dict:
    r = client.post(BASE, json=appt_payload(hours, **over), headers=h)
    assert r.status_code == 201, r.text
    return r.json()


def age(db, appt: dict, **delta) -> None:
    """Moves a saved appointment into the past (the API refuses to create one)."""
    row = db.get(Appointment, uuid.UUID(appt["id"]))
    row.starts_at = datetime.now(timezone.utc) - timedelta(**delta)
    db.commit()


def titles(client, h, path="", **params) -> list:
    r = client.get(BASE + path, params=params, headers=h)
    assert r.status_code == 200, r.text
    return [a["title"] for a in r.json()["items"]]


def test_create_persists_every_field(client, db):
    h = register(client)
    a = make(client, h, notes="Bring reports\nFast 8h", contact_number="+91 98765 43210",
             reminder_minutes=[30, 1440, 30])
    assert a["status"] == "scheduled" and a["appointment_type"] == "specialist"
    assert a["reminder_minutes"] == [1440, 30]
    assert a["notes"] == "Bring reports\nFast 8h"
    assert a["created_at"] and a["updated_at"]
    row = db.get(Appointment, uuid.UUID(a["id"]))
    assert (row.speciality, row.reason, row.contact_number) == (
        "Cardiology", "Yearly review", "+91 98765 43210")
    assert (row.remind_24h, row.remind_1h, row.remind_30m) == (True, False, True)
    assert client.get(f"{BASE}/{a['id']}", headers=h).json() == a


@pytest.mark.parametrize("field", [
    "title", "doctor_name", "location", "speciality", "reason", "appointment_type",
    "starts_at",
])
def test_required_fields(client, field):
    h = register(client)
    body = appt_payload()
    del body[field]
    r = client.post(BASE, json=body, headers=h)
    assert r.status_code == 422 and field in r.json()["fields"], r.text


@pytest.mark.parametrize("over", [
    {"title": "  "}, {"doctor_name": ""}, {"appointment_type": "surgery"},
    {"contact_number": "abc"}, {"contact_number": "12"}, {"reminder_minutes": [15]},
    {"notes": "x" * 501}, {"starts_at": "2030-13-01T10:00:00Z"},
    {"starts_at": "2030-01-01T10:00:00"},
])
def test_invalid_input_is_rejected(client, over):
    h = register(client)
    r = client.post(BASE, json=appt_payload(**over), headers=h)
    assert r.status_code == 422, r.text
    assert client.get(BASE, headers=h).json()["total"] == 0


@pytest.mark.parametrize("hours", [-1, 24 * 4000])
def test_past_and_far_future_dates_are_rejected(client, hours):
    h = register(client)
    r = client.post(BASE, json=appt_payload(hours), headers=h)
    assert r.status_code == 422 and "starts_at" in r.json()["fields"]


def test_the_same_submission_is_saved_once(client):
    h = register(client)
    body = appt_payload()
    assert client.post(BASE, json=body, headers=h).status_code == 201
    r = client.post(BASE, json=body, headers=h)
    assert r.status_code == 409 and r.json()["detail"] == "duplicate_appointment"
    assert client.get(BASE, headers=h).json()["total"] == 1


def test_edit_changes_only_what_is_sent(client):
    h = register(client)
    a = make(client, h, notes="n", contact_number="123456", reminder_minutes=[60])
    later = (datetime.now(timezone.utc) + timedelta(days=9)).replace(second=0, microsecond=0)
    r = client.patch(f"{BASE}/{a['id']}", headers=h, json={
        "starts_at": later.isoformat(), "notes": None, "location": "New Clinic"})
    assert r.status_code == 200, r.text
    b = r.json()
    assert (b["location"], b["notes"], b["contact_number"]) == ("New Clinic", None, "123456")
    assert b["reminder_minutes"] == [60] and b["title"] == a["title"]
    assert datetime.fromisoformat(b["starts_at"]) == later
    assert b["updated_at"] > a["updated_at"]
    r = client.patch(f"{BASE}/{a['id']}", json={"reminder_minutes": []}, headers=h)
    assert r.json()["reminder_minutes"] == []


@pytest.mark.parametrize("body", [
    {}, {"title": None}, {"doctor_name": " "}, {"starts_at": "2001-01-01T10:00:00Z"},
    {"appointment_type": None},
])
def test_invalid_edits_are_rejected(client, body):
    h = register(client)
    a = make(client, h)
    assert client.patch(f"{BASE}/{a['id']}", json=body, headers=h).status_code == 422
    assert client.get(f"{BASE}/{a['id']}", headers=h).json() == a


def test_a_past_visit_can_still_be_annotated(client, db):
    h = register(client)
    a = make(client, h)
    age(db, a, days=3)
    r = client.patch(f"{BASE}/{a['id']}", json={"notes": "BP normal"}, headers=h)
    assert r.status_code == 200, r.text


def test_status_changes(client, db):
    h = register(client)
    a = make(client, h, hours=24 * 5)
    url = f"{BASE}/{a['id']}/status"
    r = client.patch(url, json={"status": "completed"}, headers=h)
    assert r.status_code == 409 and r.json()["detail"] == "appointment_not_due"
    assert client.patch(url, json={"status": "cancelled"}, headers=h).json()["status"] == "cancelled"
    assert titles(client, h, "/upcoming") == []
    assert client.patch(url, json={"status": "scheduled"}, headers=h).json()["status"] == "scheduled"
    age(db, a, hours=1)
    assert client.patch(url, json={"status": "completed"}, headers=h).json()["status"] == "completed"
    assert client.patch(url, json={"status": "done"}, headers=h).status_code == 422


def test_upcoming_and_history_split(client, db):
    h = register(client)
    make(client, h, 72, title="Later")
    make(client, h, 24, title="Sooner")
    cancelled = make(client, h, 48, title="Cancelled")
    client.patch(f"{BASE}/{cancelled['id']}/status", json={"status": "cancelled"}, headers=h)
    missed = make(client, h, 1, title="Past unmarked")
    age(db, missed, days=1)
    assert titles(client, h, "/upcoming") == ["Sooner", "Later"]
    assert titles(client, h, "/history") == ["Cancelled", "Past unmarked"]
    assert titles(client, h, "/history", status="cancelled") == ["Cancelled"]
    assert titles(client, h, status="scheduled") == ["Later", "Sooner", "Past unmarked"]


def test_search_and_filters(client):
    h = register(client)
    make(client, h, 24, title="A", doctor_name="Dr. Priya Raman", speciality="Dental",
         appointment_type="dental")
    make(client, h, 48, title="B", doctor_name="Dr. Arun", speciality="Cardiology")
    assert titles(client, h, doctor="priya") == ["A"]
    assert titles(client, h, speciality="dental") == ["A"]
    assert titles(client, h, type="specialist") == ["B"]
    assert titles(client, h, doctor="priya", type="specialist") == []
    for tricky in ("%", "_", "'; DROP TABLE appointments;--"):
        assert titles(client, h, doctor=tricky) == []
    assert client.get(f"{BASE}/specialities", headers=h).json()["items"] == [
        "Cardiology", "Dental"]


def test_date_filters_use_the_callers_local_day(client):
    h = register(client)
    day = (datetime.now(timezone.utc) + timedelta(days=10)).date()
    # 20:00 UTC is already the next day in India.
    make(client, h, title="Late", starts_at=f"{day}T20:00:00Z")
    nxt = day + timedelta(days=1)
    assert titles(client, h, date=day.isoformat()) == ["Late"]
    assert titles(client, h, date=nxt.isoformat(), utc_offset=330) == ["Late"]
    assert titles(client, h, date_from=nxt.isoformat()) == []
    assert titles(client, h, date_to=day.isoformat()) == ["Late"]
    r = client.get(BASE, params={"date_from": str(nxt), "date_to": str(day)}, headers=h)
    assert r.status_code == 422


def test_pagination(client):
    h = register(client)
    for i in range(5):
        make(client, h, 24 + i, title=f"T{i}")
    r = client.get(f"{BASE}/upcoming", params={"limit": 2, "offset": 2}, headers=h).json()
    assert ([a["title"] for a in r["items"]], r["count"], r["total"]) == (["T2", "T3"], 2, 5)
    assert titles(client, h, "/upcoming", limit=2, offset=4) == ["T4"]
    for bad in ({"limit": 0}, {"limit": 51}, {"offset": -1}):
        assert client.get(BASE, params=bad, headers=h).status_code == 422


def test_delete(client, db):
    h = register(client)
    a = make(client, h)
    assert client.delete(f"{BASE}/{a['id']}", headers=h).status_code == 204
    assert client.get(f"{BASE}/{a['id']}", headers=h).status_code == 404
    assert db.query(Appointment).count() == 0


def test_authentication_and_ownership(client):
    for method, url in [("get", BASE), ("post", BASE), ("get", f"{BASE}/history"),
                        ("get", f"{BASE}/specialities")]:
        assert getattr(client, method)(url).status_code == 401
    a = register(client)
    b = register(client, email="ben@example.com", name="Ben")
    appt = make(client, a, notes="private note")
    url = f"{BASE}/{appt['id']}"
    for method, target, body in [
        ("get", url, None), ("patch", url, {"title": "x"}), ("delete", url, None),
        ("patch", f"{url}/status", {"status": "cancelled"}),
    ]:
        kwargs = {"headers": b} | ({"json": body} if body else {})
        assert getattr(client, method)(target, **kwargs).status_code == 404
    for path in ("", "/upcoming", "/history"):
        assert titles(client, b, path) == []
    assert client.get(f"{BASE}/specialities", headers=b).json()["items"] == []
    # A client-supplied owner id is ignored.
    owner = client.get("/api/users/me", headers=a).json()["id"]
    make(client, b, title="Mine", user_id=owner)
    assert titles(client, a, "/upcoming") == ["Cardiology check-up"]
    assert client.get(url, headers=a).json()["status"] == "scheduled"


def test_dashboard_counts_scheduled_upcoming_only(client):
    h = register(client)
    for i in range(4):
        make(client, h, 24 + i, title=f"T{i}")
    first = client.get(f"{BASE}/upcoming", headers=h).json()["items"][0]
    client.patch(f"{BASE}/{first['id']}/status", json={"status": "cancelled"}, headers=h)
    body = client.get("/api/dashboard/summary", headers=h).json()
    assert body["upcoming_appointment_count"] == 3
    assert [a["title"] for a in body["upcoming_appointments"]] == ["T1", "T2", "T3"]
