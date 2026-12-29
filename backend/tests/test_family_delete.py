from sqlalchemy import func, select

from app.models import FamilyCircle, FamilyMember, Medication, User
from tests.helpers import med_payload, register


def _count(db, model):
    return db.scalar(select(func.count()).select_from(model))


def test_only_the_owner_can_delete_and_health_records_survive(client, db):
    owner = register(client, "owner@example.com", "Owner Person")
    other = register(client, "other@example.com", "Other Person")
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    url = f"/api/family/circles/{circle['id']}"
    token = client.post(f"{url}/invitations", headers=owner,
                        json={"email": "other@example.com"}).json()["token"]
    client.post("/api/family/invitations/accept", headers=other, json={"token": token})
    assert client.post("/api/medications", headers=other, json=med_payload()).status_code == 201

    assert client.delete(url, headers=other).status_code == 404
    assert client.delete(url, headers=owner).status_code == 204

    assert _count(db, FamilyCircle) == 0
    assert _count(db, FamilyMember) == 0
    assert _count(db, User) == 2
    assert _count(db, Medication) == 1
