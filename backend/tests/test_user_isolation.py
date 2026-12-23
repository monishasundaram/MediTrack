"""A user must never be able to see or change another user's medical data."""
from datetime import datetime, timedelta, timezone

from tests.helpers import freeze_clock, med_payload, register, unfreeze_clock


def _two_users(client):
    return register(client, "a@example.com", "Alice"), register(client, "b@example.com", "Bob")


def test_users_only_see_their_own_medications_and_dashboard(client):
    alice, bob = _two_users(client)
    client.post("/api/medications", json=med_payload(name="AliceOnly"), headers=alice)
    client.post(
        "/api/appointments",
        json={
            "title": "Alice visit",
            "starts_at": (datetime.now(timezone.utc) + timedelta(days=1)).isoformat(),
        },
        headers=alice,
    )

    assert client.get("/api/medications", headers=bob).json()["count"] == 0
    assert client.get("/api/appointments/upcoming", headers=bob).json()["count"] == 0
    assert client.get("/api/notifications", headers=bob).json()["count"] == 0
    summary = client.get("/api/dashboard/summary", headers=bob).json()
    assert summary["user"]["full_name"] == "Bob"
    assert summary["today"] == [] and summary["upcoming_appointments"] == []
    assert "AliceOnly" not in str(summary)


def test_cannot_read_modify_or_delete_another_users_records(client):
    alice, bob = _two_users(client)
    med = client.post("/api/medications", json=med_payload(), headers=alice).json()
    appt = client.post(
        "/api/appointments",
        json={
            "title": "Private",
            "starts_at": (datetime.now(timezone.utc) + timedelta(days=1)).isoformat(),
        },
        headers=alice,
    ).json()
    note_id = client.get("/api/notifications", headers=alice).json()["items"][0]["id"]
    schedule_id = med["schedules"][0]["id"]

    # 404 (not 403) so other users' ids cannot even be probed.
    assert client.get(f"/api/medications/{med['id']}", headers=bob).status_code == 404
    assert client.patch(
        f"/api/medications/{med['id']}", json={"stock_quantity": 0}, headers=bob
    ).status_code == 404
    assert client.delete(f"/api/medications/{med['id']}", headers=bob).status_code == 404
    assert client.put(
        f"/api/medications/doses/{schedule_id}", json={"status": "taken"}, headers=bob
    ).status_code == 404
    assert client.get(f"/api/appointments/{appt['id']}", headers=bob).status_code == 404
    assert client.delete(f"/api/appointments/{appt['id']}", headers=bob).status_code == 404
    assert client.post(f"/api/notifications/{note_id}/read", headers=bob).status_code == 404

    # Alice's data is untouched.
    assert client.get(f"/api/medications/{med['id']}", headers=alice).json()["stock_quantity"] == 30
    assert client.get(f"/api/appointments/{appt['id']}", headers=alice).status_code == 200


def test_read_all_only_affects_the_callers_notifications(client):
    alice, bob = _two_users(client)
    for h in (alice, bob):
        client.post(
            "/api/appointments",
            json={
                "title": "x",
                "starts_at": (datetime.now(timezone.utc) + timedelta(days=1)).isoformat(),
            },
            headers=h,
        )
    client.post("/api/notifications/read-all", headers=bob)
    assert client.get("/api/notifications", headers=alice).json()["unread_count"] == 1
    assert client.get("/api/notifications", headers=bob).json()["unread_count"] == 0
