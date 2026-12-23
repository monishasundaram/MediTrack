from datetime import datetime

import pytest

from tests.helpers import freeze_clock, med_payload, register, unfreeze_clock


@pytest.fixture(autouse=True)
def _clock():
    yield
    unfreeze_clock()


def test_all_new_endpoints_require_authentication(client):
    for method, path in [
        ("get", "/api/users/me"),
        ("get", "/api/dashboard/summary"),
        ("get", "/api/medications"),
        ("get", "/api/medications/today"),
        ("get", "/api/appointments/upcoming"),
        ("get", "/api/notifications"),
        ("post", "/api/medications"),
    ]:
        r = getattr(client, method)(path)
        assert r.status_code == 401, path
        assert r.json()["detail"] == "not_authenticated"


def test_tampered_and_garbage_tokens_are_rejected(client):
    r = client.get("/api/dashboard/summary", headers={"Authorization": "Bearer abc.def.ghi"})
    assert r.status_code == 401
    assert r.json()["detail"] == "token_invalid"


def test_expired_token_is_reported_as_expired(client, monkeypatch):
    from app.config import get_settings

    h = register(client)
    monkeypatch.setattr(get_settings(), "access_token_expire_minutes", -1)
    from app.security import create_access_token
    import uuid

    token, _ = create_access_token(uuid.uuid4())
    r = client.get("/api/medications", headers={"Authorization": f"Bearer {token}"})
    assert r.status_code == 401
    assert r.json()["detail"] == "token_expired"
    assert h  # the real token still works
    assert client.get("/api/medications", headers=h).status_code == 200


def test_users_me_returns_profile_without_password(client):
    h = register(client)
    r = client.get("/api/users/me", headers=h)
    assert r.status_code == 200
    body = r.json()
    assert body["full_name"] == "Asha Rao"
    assert "password" not in str(body).lower()


def test_empty_lists_are_valid_responses(client):
    h = register(client)
    assert client.get("/api/medications", headers=h).json() == {"items": [], "count": 0}
    today = client.get("/api/medications/today", headers=h).json()
    assert today["items"] == []
    assert today["adherence"]["total"] == 0 and today["adherence"]["percent"] == 0
    assert client.get("/api/appointments/upcoming", headers=h).json()["count"] == 0


def test_create_and_list_medication(client):
    h = register(client)
    r = client.post("/api/medications", json=med_payload(times=["20:00", "08:00"]), headers=h)
    assert r.status_code == 201, r.text
    med = r.json()
    assert [s["time_of_day"] for s in med["schedules"]] == ["08:00", "20:00"]
    listed = client.get("/api/medications", headers=h).json()
    assert listed["count"] == 1 and listed["items"][0]["name"] == "Metformin"


@pytest.mark.parametrize(
    "bad",
    [
        {"name": ""},
        {"dosage": "   "},
        {"times": []},
        {"times": ["08:00", "08:00"]},
        {"times": ["25:99"]},
        {"stock_quantity": -1},
        {"form": "magic"},
        {"start_date": "2026-12-10", "end_date": "2026-12-01"},
    ],
)
def test_invalid_medications_are_rejected(client, bad):
    h = register(client)
    r = client.post("/api/medications", json=med_payload(**bad), headers=h)
    assert r.status_code == 422
    assert r.json()["detail"] == "validation_error"


def test_today_status_pending_vs_missed_depends_on_time(client):
    h = register(client)
    client.post("/api/medications", json=med_payload(start_date="2026-12-01"), headers=h)

    freeze_clock(datetime(2026, 12, 17, 7, 0))
    items = client.get("/api/medications/today", headers=h).json()["items"]
    assert [d["status"] for d in items] == ["pending", "pending"]

    freeze_clock(datetime(2026, 12, 17, 9, 30))  # 08:00 dose is >60 min late
    body = client.get("/api/medications/today", headers=h).json()
    assert [d["status"] for d in body["items"]] == ["missed", "pending"]
    assert body["adherence"]["missed"] == 1 and body["adherence"]["pending"] == 1


def test_medication_outside_its_date_range_is_not_scheduled_today(client):
    h = register(client)
    client.post(
        "/api/medications",
        json=med_payload(start_date="2026-12-20"),
        headers=h,
    )
    client.post(
        "/api/medications",
        json=med_payload(name="Old", start_date="2026-11-01", end_date="2026-12-10"),
        headers=h,
    )
    freeze_clock(datetime(2026, 12, 17, 7, 0))
    assert client.get("/api/medications/today", headers=h).json()["items"] == []


def test_taking_a_dose_updates_adherence_and_stock_and_can_be_undone(client):
    h = register(client)
    med = client.post(
        "/api/medications",
        json=med_payload(start_date="2026-12-01", stock_quantity=10),
        headers=h,
    ).json()
    freeze_clock(datetime(2026, 12, 17, 8, 5))
    sid = med["schedules"][0]["id"]

    r = client.put(f"/api/medications/doses/{sid}", json={"status": "taken"}, headers=h)
    assert r.status_code == 200 and r.json()["status"] == "taken"
    assert client.get(f"/api/medications/{med['id']}", headers=h).json()["stock_quantity"] == 9
    today = client.get("/api/medications/today", headers=h).json()
    assert today["adherence"]["taken"] == 1 and today["adherence"]["percent"] == 50

    # Taking twice must not use a second unit of stock.
    client.put(f"/api/medications/doses/{sid}", json={"status": "taken"}, headers=h)
    assert client.get(f"/api/medications/{med['id']}", headers=h).json()["stock_quantity"] == 9

    r = client.put(f"/api/medications/doses/{sid}", json={"status": "pending"}, headers=h)
    assert r.json()["status"] == "pending"
    assert client.get(f"/api/medications/{med['id']}", headers=h).json()["stock_quantity"] == 10


def test_skipped_dose_does_not_use_stock(client):
    h = register(client)
    med = client.post(
        "/api/medications", json=med_payload(start_date="2026-12-01"), headers=h
    ).json()
    freeze_clock(datetime(2026, 12, 17, 8, 5))
    sid = med["schedules"][0]["id"]
    client.put(f"/api/medications/doses/{sid}", json={"status": "skipped"}, headers=h)
    assert client.get(f"/api/medications/{med['id']}", headers=h).json()["stock_quantity"] == 30


def test_invalid_dose_status_rejected(client):
    h = register(client)
    med = client.post("/api/medications", json=med_payload(), headers=h).json()
    sid = med["schedules"][0]["id"]
    r = client.put(f"/api/medications/doses/{sid}", json={"status": "missed"}, headers=h)
    assert r.status_code == 422


def test_low_stock_notification_created_once_and_reset_after_refill(client):
    h = register(client)
    med = client.post(
        "/api/medications",
        json=med_payload(start_date="2026-12-01", stock_quantity=6, low_stock_threshold=5),
        headers=h,
    ).json()
    freeze_clock(datetime(2026, 12, 17, 8, 5))
    sid = med["schedules"][0]["id"]

    assert client.get("/api/notifications", headers=h).json()["count"] == 0
    client.put(f"/api/medications/doses/{sid}", json={"status": "taken"}, headers=h)  # 5 left
    notes = client.get("/api/notifications", headers=h).json()
    assert notes["count"] == 1 and notes["items"][0]["kind"] == "low_stock"

    # Another dose while still low: no duplicate.
    sid2 = med["schedules"][1]["id"]
    client.put(f"/api/medications/doses/{sid2}", json={"status": "taken"}, headers=h)
    assert client.get("/api/notifications", headers=h).json()["count"] == 1

    # Refill resets, running low again notifies again.
    client.patch(f"/api/medications/{med['id']}", json={"stock_quantity": 50}, headers=h)
    client.patch(f"/api/medications/{med['id']}", json={"stock_quantity": 2}, headers=h)
    assert client.get("/api/notifications", headers=h).json()["count"] == 2


def test_delete_medication(client):
    h = register(client)
    med = client.post("/api/medications", json=med_payload(), headers=h).json()
    assert client.delete(f"/api/medications/{med['id']}", headers=h).status_code == 204
    assert client.get(f"/api/medications/{med['id']}", headers=h).status_code == 404
    assert client.get("/api/medications", headers=h).json()["count"] == 0


def test_malformed_id_is_a_validation_error_not_a_crash(client):
    h = register(client)
    assert client.get("/api/medications/not-a-uuid", headers=h).status_code == 422
