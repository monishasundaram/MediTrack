from sqlalchemy import select

from app.models import PushSubscription
from tests.helpers import register

URL = "/api/push/subscription"
ENDPOINT = "https://fcm.googleapis.com/fcm/send/abc"
BODY = {"endpoint": ENDPOINT, "keys": {"p256dh": "B" * 87, "auth": "a" * 22}}


def rows(db):
    db.expire_all()
    return db.scalars(select(PushSubscription)).all()


def test_requires_sign_in(client):
    assert client.put(URL, json=BODY).status_code == 401


def test_subscribing_twice_keeps_one_row(client, db):
    auth = register(client)
    for _ in range(2):
        assert client.put(URL, json=BODY, headers=auth).status_code == 204
    assert len(rows(db)) == 1


def test_browser_moves_to_latest_user_and_others_cannot_delete(client, db):
    first = register(client)
    second = register(client, email="b@example.com")
    client.put(URL, json=BODY, headers=first)
    client.put(URL, json=BODY, headers=second)
    client.request("DELETE", URL, json={"endpoint": ENDPOINT}, headers=first)
    assert len(rows(db)) == 1
    client.request("DELETE", URL, json={"endpoint": ENDPOINT}, headers=second)
    assert rows(db) == []


def test_rejects_unknown_hosts(client):
    auth = register(client)
    for bad in (
        "http://fcm.googleapis.com/x",
        "https://localhost/x",
        "https://fcm.googleapis.com.evil.com/x",
        "https://evil.com\\@fcm.googleapis.com/x",
    ):
        r = client.put(URL, json={**BODY, "endpoint": bad}, headers=auth)
        assert r.status_code == 422, bad
