import uuid

import pytest

from tests.helpers import register

CONTACTS = "/api/emergency/contacts"
ALERTS = "/api/emergency/alerts"


def contact(**over) -> dict:
    return {"contact_name": "Ravi Kumar", "phone_number": "+91 98765-43210", **over}


def alert(**over) -> dict:
    return {
        "alert_type": "sms",
        "message": "EMERGENCY ALERT",
        "status": "sms_composer_opened",
        "recipients": [{"name": "Ravi", "phone": "+919876543210"}],
        **over,
    }


def add(client, headers, **over) -> dict:
    r = client.post(CONTACTS, json=contact(**over), headers=headers)
    assert r.status_code == 201, r.text
    return r.json()


def test_create_and_list(client):
    h = register(client)
    assert client.get(CONTACTS, headers=h).json() == {"items": []}
    made = add(client, h, relationship="Brother")
    assert made["phone_number"] == "+919876543210"
    assert made["relationship"] == "Brother"
    assert made["is_primary"] is True  # the first contact becomes primary
    assert client.get(CONTACTS, headers=h).json()["items"] == [made]


def test_update_moves_primary(client):
    h = register(client)
    first = add(client, h)
    second = add(client, h, contact_name="Meena", phone_number="+919000000001")
    r = client.put(
        f"{CONTACTS}/{second['id']}",
        json=contact(contact_name="Meena S", phone_number="+919000000001",
                     is_primary=True, is_active=False),
        headers=h,
    )
    assert r.status_code == 200 and r.json()["contact_name"] == "Meena S"
    items = client.get(CONTACTS, headers=h).json()["items"]
    assert [(c["id"], c["is_primary"]) for c in items] == [
        (second["id"], True), (first["id"], False)]


def test_delete_primary_promotes_another(client):
    h = register(client)
    first = add(client, h)
    add(client, h, phone_number="+919000000001")
    assert client.delete(f"{CONTACTS}/{first['id']}", headers=h).status_code == 204
    items = client.get(CONTACTS, headers=h).json()["items"]
    assert len(items) == 1 and items[0]["is_primary"]


def test_duplicate_number_in_another_format_is_rejected(client):
    h = register(client)
    add(client, h)
    r = client.post(CONTACTS, json=contact(phone_number="9876543210"), headers=h)
    assert r.status_code == 409 and r.json()["detail"] == "duplicate_contact"


@pytest.mark.parametrize("phone", ["", "12345", "abcdefghij", "+91987654321012345"])
def test_invalid_phone(client, phone):
    h = register(client)
    r = client.post(CONTACTS, json=contact(phone_number=phone), headers=h)
    assert r.status_code == 422 and "phone_number" in r.json()["fields"]


def test_contact_limit(client):
    h = register(client)
    for i in range(10):
        add(client, h, phone_number=f"+9190000000{i:02}")
    r = client.post(CONTACTS, json=contact(), headers=h)
    assert r.status_code == 409 and r.json()["detail"] == "contact_limit"


@pytest.mark.parametrize("method,path", [
    ("get", CONTACTS), ("post", CONTACTS), ("put", f"{CONTACTS}/{uuid.uuid4()}"),
    ("delete", f"{CONTACTS}/{uuid.uuid4()}"), ("get", ALERTS), ("post", ALERTS),
    ("get", f"{ALERTS}/{uuid.uuid4()}"),
])
def test_sign_in_required(client, method, path):
    assert client.request(method, path).status_code == 401


def test_users_cannot_reach_each_others_records(client):
    a = register(client)
    b = register(client, email="b@example.com", name="Bina")
    mine = add(client, a)
    record = client.post(ALERTS, json=alert(id=str(uuid.uuid4())), headers=a).json()
    assert client.get(CONTACTS, headers=b).json()["items"] == []
    assert client.put(f"{CONTACTS}/{mine['id']}", json=contact(), headers=b).status_code == 404
    assert client.delete(f"{CONTACTS}/{mine['id']}", headers=b).status_code == 404
    assert client.get(f"{ALERTS}/{record['id']}", headers=b).status_code == 404
    assert client.get(ALERTS, headers=b).json()["total"] == 0
    r = client.post(ALERTS, json=alert(id=record["id"]), headers=b)
    assert r.status_code == 409 and "recipients" not in r.json()


def test_alert_without_location(client):
    h = register(client)
    r = client.post(ALERTS, json=alert(), headers=h)
    assert r.status_code == 201
    assert r.json()["latitude"] is None and r.json()["location_timestamp"] is None
    assert client.get(f"{ALERTS}/{r.json()['id']}", headers=h).json() == r.json()


def test_call_to_112_with_location(client):
    h = register(client)
    r = client.post(ALERTS, json=alert(
        alert_type="call", status="call_dialer_opened", latitude=11.2, longitude=77.7,
        location_timestamp="2026-12-28T06:00:00Z",
        recipients=[{"name": "Emergency services", "phone": "112"}]), headers=h)
    assert r.status_code == 201, r.text


@pytest.mark.parametrize("over", [
    {"latitude": 11.0}, {"latitude": 91, "longitude": 0},
    {"status": "delivered"}, {"alert_type": "email"}, {"message": ""},
])
def test_invalid_alert(client, over):
    h = register(client)
    assert client.post(ALERTS, json=alert(**over), headers=h).status_code == 422


def test_retried_upload_is_stored_once(client):
    h = register(client)
    body = alert(id=str(uuid.uuid4()))
    assert client.post(ALERTS, json=body, headers=h).status_code == 201
    assert client.post(ALERTS, json=body, headers=h).status_code == 200
    assert client.get(ALERTS, headers=h).json()["total"] == 1


def test_history_is_newest_first_and_paged(client):
    h = register(client)
    for n in range(3):
        client.post(ALERTS, json=alert(message=f"m{n}"), headers=h)
    page = client.get(ALERTS, params={"limit": 2}, headers=h).json()
    assert page["total"] == 3 and [a["message"] for a in page["items"]] == ["m2", "m1"]
    rest = client.get(ALERTS, params={"limit": 2, "offset": 2}, headers=h).json()
    assert [a["message"] for a in rest["items"]] == ["m0"]
