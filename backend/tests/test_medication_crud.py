"""Medication CRUD: edit (partial update), validation, ownership, cascade."""
from datetime import datetime

import pytest
from sqlalchemy import func, select

from app.database import SessionLocal
from app.models import DoseLog, Medication, MedicationSchedule
from tests.helpers import freeze_clock, med_payload, register, unfreeze_clock


@pytest.fixture(autouse=True)
def _clock():
    yield
    unfreeze_clock()


def make(client, h, **over):
    r = client.post("/api/medications", json=med_payload(**over), headers=h)
    assert r.status_code == 201, r.text
    return r.json()


# ---------------- update ----------------
def test_edit_changes_only_the_fields_sent(client):
    h = register(client)
    med = make(client, h, instructions="With food", end_date="2027-01-01")
    r = client.patch(f"/api/medications/{med['id']}", json={"dosage": "850 mg"}, headers=h)
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["dosage"] == "850 mg"
    assert body["name"] == "Metformin"
    assert body["instructions"] == "With food"
    assert body["end_date"] == "2027-01-01"
    assert [s["time_of_day"] for s in body["schedules"]] == ["08:00", "20:00"]
    # persisted
    again = client.get(f"/api/medications/{med['id']}", headers=h).json()
    assert again["dosage"] == "850 mg"


def test_full_edit_form_payload(client):
    h = register(client)
    med = make(client, h)
    payload = {
        "name": "  Metformin   XR ",
        "dosage": "1000 mg",
        "form": "capsule",
        "times": ["21:30", "07:15"],
        "stock_quantity": 60,
        "low_stock_threshold": 10,
        "instructions": "After dinner",
        "end_date": "2027-06-30",
    }
    r = client.patch(f"/api/medications/{med['id']}", json=payload, headers=h)
    assert r.status_code == 200, r.text
    b = r.json()
    assert (b["name"], b["dosage"], b["form"]) == ("Metformin XR", "1000 mg", "capsule")
    assert [s["time_of_day"] for s in b["schedules"]] == ["07:15", "21:30"]
    assert (b["stock_quantity"], b["low_stock_threshold"]) == (60, 10)
    assert b["instructions"] == "After dinner" and b["end_date"] == "2027-06-30"


def test_stock_only_payload_still_works(client):
    h = register(client)
    med = make(client, h)
    r = client.patch(f"/api/medications/{med['id']}", json={"stock_quantity": 12}, headers=h)
    assert r.status_code == 200 and r.json()["stock_quantity"] == 12


def test_optional_fields_can_be_cleared_with_null(client):
    h = register(client)
    med = make(client, h, instructions="With food", end_date="2027-01-01")
    r = client.patch(
        f"/api/medications/{med['id']}",
        json={"instructions": None, "end_date": None},
        headers=h,
    )
    assert r.status_code == 200
    assert r.json()["instructions"] is None and r.json()["end_date"] is None


def test_changing_times_keeps_history_of_unchanged_times(client):
    h = register(client)
    med = make(client, h, start_date="2026-12-01", times=["08:00", "20:00"])
    freeze_clock(datetime(2026, 12, 17, 8, 5))
    first = med["schedules"][0]["id"]
    client.put(f"/api/medications/doses/{first}", json={"status": "taken"}, headers=h)

    r = client.patch(
        f"/api/medications/{med['id']}", json={"times": ["08:00", "12:00"]}, headers=h
    )
    assert r.status_code == 200, r.text
    assert [s["time_of_day"] for s in r.json()["schedules"]] == ["08:00", "12:00"]
    # the 08:00 schedule row (and its "taken" log) survived
    assert r.json()["schedules"][0]["id"] == first
    today = client.get("/api/medications/today", headers=h).json()["items"]
    assert [(d["time"], d["status"]) for d in today] == [("08:00", "taken"), ("12:00", "pending")]


def test_edit_can_trigger_and_reset_low_stock_notification(client):
    h = register(client)
    med = make(client, h, stock_quantity=30, low_stock_threshold=5)
    client.patch(f"/api/medications/{med['id']}", json={"low_stock_threshold": 40}, headers=h)
    notes = client.get("/api/notifications", headers=h).json()
    assert [n["kind"] for n in notes["items"]] == ["low_stock"]
    # repeated edits while still low do not duplicate it
    client.patch(f"/api/medications/{med['id']}", json={"name": "Metformin XR"}, headers=h)
    assert client.get("/api/notifications", headers=h).json()["count"] == 1


def test_updated_at_moves_forward(client):
    h = register(client)
    med = make(client, h)
    r = client.patch(f"/api/medications/{med['id']}", json={"name": "Changed"}, headers=h)
    assert r.json()["updated_at"] > med["updated_at"]
    assert r.json()["created_at"] == med["created_at"]


@pytest.mark.parametrize(
    "body",
    [
        {},
        {"name": None},
        {"name": "   "},
        {"dosage": ""},
        {"form": "magic"},
        {"times": []},
        {"times": None},
        {"times": ["08:00", "08:00"]},
        {"times": ["25:61"]},
        {"stock_quantity": -1},
        {"stock_quantity": None},
        {"low_stock_threshold": -5},
        {"end_date": "not-a-date"},
        {"name": "x" * 101},
        {"instructions": "x" * 301},
    ],
)
def test_invalid_edits_are_rejected_and_change_nothing(client, body):
    h = register(client)
    med = make(client, h)
    r = client.patch(f"/api/medications/{med['id']}", json=body, headers=h)
    assert r.status_code == 422, (body, r.text)
    assert r.json()["detail"] == "validation_error"
    assert client.get(f"/api/medications/{med['id']}", headers=h).json()["name"] == "Metformin"


def test_end_date_before_start_date_is_rejected(client):
    h = register(client)
    med = make(client, h, start_date="2026-12-10")
    r = client.patch(f"/api/medications/{med['id']}", json={"end_date": "2026-12-01"}, headers=h)
    assert r.status_code == 422
    assert "end_date" in r.json()["fields"]
    assert client.get(f"/api/medications/{med['id']}", headers=h).json()["end_date"] is None


def test_owner_and_flags_cannot_be_mass_assigned(client):
    h = register(client)
    other = register(client, "other@example.com", "Other")
    other_id = client.get("/api/users/me", headers=other).json()["id"]
    med = make(client, h)
    # Only unknown / protected fields -> nothing to update.
    r = client.patch(
        f"/api/medications/{med['id']}",
        json={"user_id": other_id, "is_active": False, "start_date": "2000-01-01"},
        headers=h,
    )
    assert r.status_code == 422
    # Mixed with a legit field: the legit one applies, the rest is ignored.
    r = client.patch(
        f"/api/medications/{med['id']}",
        json={"name": "Renamed", "user_id": other_id, "is_active": False},
        headers=h,
    )
    assert r.status_code == 200
    assert client.get("/api/medications", headers=other).json()["count"] == 0
    assert client.get("/api/medications", headers=h).json()["count"] == 1


# ---------------- ownership ----------------
def test_other_user_cannot_edit_or_delete(client):
    alice = register(client, "a@example.com", "Alice")
    bob = register(client, "b@example.com", "Bob")
    med = make(client, alice)
    r = client.patch(f"/api/medications/{med['id']}", json={"name": "Hacked"}, headers=bob)
    assert r.status_code == 404
    assert client.delete(f"/api/medications/{med['id']}", headers=bob).status_code == 404
    kept = client.get(f"/api/medications/{med['id']}", headers=alice).json()
    assert kept["name"] == "Metformin"


def test_edit_requires_authentication(client):
    h = register(client)
    med = make(client, h)
    r = client.patch(f"/api/medications/{med['id']}", json={"name": "x"})
    assert r.status_code == 401 and r.json()["detail"] == "not_authenticated"


def test_editing_a_missing_or_deleted_medication_is_404(client):
    h = register(client)
    med = make(client, h)
    client.delete(f"/api/medications/{med['id']}", headers=h)
    assert client.patch(f"/api/medications/{med['id']}", json={"name": "x"}, headers=h).status_code == 404
    assert client.delete(f"/api/medications/{med['id']}", headers=h).status_code == 404


# ---------------- delete / cascade ----------------
def test_delete_removes_schedules_and_dose_logs(client):
    h = register(client)
    med = make(client, h, start_date="2026-12-01")
    freeze_clock(datetime(2026, 12, 17, 8, 5))
    client.put(
        f"/api/medications/doses/{med['schedules'][0]['id']}",
        json={"status": "taken"},
        headers=h,
    )
    assert client.delete(f"/api/medications/{med['id']}", headers=h).status_code == 204
    with SessionLocal() as db:
        assert db.scalar(select(func.count()).select_from(Medication)) == 0
        assert db.scalar(select(func.count()).select_from(MedicationSchedule)) == 0
        assert db.scalar(select(func.count()).select_from(DoseLog)) == 0
    assert client.get("/api/medications/today", headers=h).json()["items"] == []


def test_database_rejects_bad_data_even_if_the_api_is_bypassed(client):
    from sqlalchemy.exc import IntegrityError

    h = register(client)
    med = make(client, h)
    with SessionLocal() as db:
        row = db.get(Medication, __import__("uuid").UUID(med["id"]))
        row.stock_quantity = -1
        with pytest.raises(IntegrityError):
            db.commit()


def test_list_is_sorted_and_scoped_to_the_user(client):
    a = register(client, "a@example.com", "Alice")
    b = register(client, "b@example.com", "Bob")
    for name in ("Zinc", "Aspirin", "Metformin"):
        make(client, a, name=name)
    make(client, b, name="BobOnly")
    names = [m["name"] for m in client.get("/api/medications", headers=a).json()["items"]]
    assert names == ["Aspirin", "Metformin", "Zinc"]
