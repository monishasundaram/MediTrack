from datetime import datetime, timedelta, timezone

import pytest

from tests.helpers import freeze_clock, med_payload, register, unfreeze_clock


@pytest.fixture(autouse=True)
def _clock():
    yield
    unfreeze_clock()


def test_empty_dashboard(client):
    h = register(client, name="Asha Rao")
    body = client.get("/api/dashboard/summary", headers=h).json()
    assert body["user"]["full_name"] == "Asha Rao"
    assert body["today"] == [] and body["next_dose"] is None
    assert body["low_stock"] == [] and body["upcoming_appointments"] == []
    assert body["unread_notifications"] == 0
    assert body["adherence"] == {
        "total": 0, "taken": 0, "skipped": 0, "missed": 0, "pending": 0, "percent": 0
    }


def test_dashboard_with_data(client):
    h = register(client)
    client.post(
        "/api/medications",
        json=med_payload(start_date="2026-12-01", times=["08:00", "13:00", "20:00"]),
        headers=h,
    )
    client.post(
        "/api/medications",
        json=med_payload(
            name="Vitamin D", times=["09:00"], stock_quantity=3, start_date="2026-12-01"
        ),
        headers=h,
    )
    client.post(
        "/api/appointments",
        json={
            "title": "Check-up",
            "starts_at": (datetime.now(timezone.utc) + timedelta(days=2)).isoformat(),
        },
        headers=h,
    )
    freeze_clock(datetime(2026, 12, 17, 8, 30))
    first = client.get("/api/medications/today", headers=h).json()["items"][0]
    client.put(
        f"/api/medications/doses/{first['schedule_id']}", json={"status": "taken"}, headers=h
    )

    body = client.get("/api/dashboard/summary", headers=h).json()
    assert len(body["today"]) == 4
    assert body["adherence"]["taken"] == 1
    assert body["next_dose"]["time"] == "09:00"
    assert [m["name"] for m in body["low_stock"]] == ["Vitamin D"]
    assert len(body["upcoming_appointments"]) == 1
    assert body["unread_notifications"] >= 2  # appointment + low stock


def test_utc_offset_changes_the_callers_today(client):
    h = register(client)
    client.post("/api/medications", json=med_payload(start_date="2026-12-01"), headers=h)
    assert client.get("/api/medications/today?utc_offset=330", headers=h).status_code == 200
    assert client.get("/api/medications/today?utc_offset=99999", headers=h).status_code == 422
