"""Family circle deletion is a soft delete. The schema here comes from the real
migrations, so the append-only audit trigger is active in every test."""
from concurrent.futures import ThreadPoolExecutor

import pytest
from alembic import command
from sqlalchemy import func, select, text
from sqlalchemy.exc import DBAPIError

from app.database import engine
from app.migrations_util import alembic_config
from app.models import (
    FamilyAuditEvent, FamilyCircle, FamilyDependent, FamilyInvitation,
    FamilyMember, Medication, User,
)
from tests.helpers import appt_payload, med_payload, register

BASE = "/api/family"


def _count(db, model):
    return db.scalar(select(func.count()).select_from(model))


def _snapshot(db, model):
    db.rollback()  # start a new transaction so fresh rows are read
    rows = db.execute(select(model.__table__).order_by(model.__table__.c.id)).all()
    return [dict(row._mapping) for row in rows]


@pytest.fixture
def home(client):
    """A circle with an owner, a caregiver who shares everything, a dependent
    and one invitation that is still pending."""
    owner = register(client, "owner@example.com", "Owner Person")
    member = register(client, "member@example.com", "Member Person")
    invitee = register(client, "invitee@example.com", "Invited Person")
    circle = client.post(f"{BASE}/circles", headers=owner, json={"name": "Home"}).json()
    url = f"{BASE}/circles/{circle['id']}"

    def invite(email):
        r = client.post(f"{url}/invitations", headers=owner, json={
            "email": email, "role": "CAREGIVER", "permissions": {
                "can_view_medications": True, "can_manage_medications": True,
                "can_view_appointments": True, "can_manage_appointments": True,
                "can_view_documents": True, "can_view_dependents": True,
                "can_view_adherence": True}})
        assert r.status_code == 201, r.text
        return r.json()

    token = invite("member@example.com")["token"]
    joined = client.post(f"{BASE}/invitations/accept", headers=member, json={
        "token": token, "share_medications": True, "share_appointments": True,
        "share_documents": True, "share_adherence": True}).json()
    pending = invite("invitee@example.com")
    dependent = client.post(f"{url}/dependents", headers=owner, json={
        "full_name": "Little One", "relationship_label": "Child"}).json()
    med = client.post("/api/medications", headers=member, json=med_payload()).json()
    appt = client.post("/api/appointments", headers=member, json=appt_payload()).json()
    return {
        "owner": owner, "member": member, "invitee": invitee, "url": url,
        "id": circle["id"], "member_id": joined["id"], "pending": pending,
        "dependent_id": dependent["id"], "med_id": med["id"], "appt_id": appt["id"],
    }


def test_owner_deletes_and_only_the_circle_row_changes(client, db, home):
    kept = (FamilyMember, FamilyInvitation, FamilyDependent, Medication, User)
    before = {m: _snapshot(db, m) for m in kept}

    assert client.delete(home["url"], headers=home["owner"]).status_code == 204

    assert {m: _snapshot(db, m) for m in kept} == before
    assert _count(db, FamilyCircle) == 1
    assert db.scalar(select(FamilyCircle.deleted_at)) is not None
    assert len(client.get("/api/medications", headers=home["member"]).json()["items"]) == 1
    assert len(client.get("/api/appointments", headers=home["member"]).json()["items"]) == 1


@pytest.mark.parametrize("who", ["member", "invitee"])
def test_non_owner_cannot_delete(client, db, home, who):
    before = _snapshot(db, FamilyAuditEvent)
    assert client.delete(home["url"], headers=home[who]).status_code == 404
    assert _snapshot(db, FamilyAuditEvent) == before
    assert db.scalar(select(FamilyCircle.deleted_at)) is None


def test_audit_records_are_preserved_and_the_deletion_is_recorded(client, db, home):
    before = _snapshot(db, FamilyAuditEvent)
    assert before
    assert client.delete(home["url"], headers=home["owner"]).status_code == 204
    after = _snapshot(db, FamilyAuditEvent)
    assert all(row in after for row in before)
    added = [row for row in after if row not in before]
    assert [row["action"] for row in added] == ["circle.deleted"]


def test_deleted_circle_leaves_every_listing(client, home):
    assert client.delete(home["url"], headers=home["owner"]).status_code == 204
    for who in ("owner", "member"):
        assert client.get(f"{BASE}/circles", headers=home[who]).json() == []
    assert client.get(f"{BASE}/invitations/pending", headers=home["invitee"]).json() == []


def test_every_circle_operation_is_refused_after_deletion(client, db, home):
    assert client.delete(home["url"], headers=home["owner"]).status_code == 204
    url, owner, member = home["url"], home["owner"], home["member"]
    person = f"{url}/members/{home['member_id']}"
    dependent = f"{url}/dependents/{home['dependent_id']}"
    before = {m: _snapshot(db, m) for m in (
        FamilyMember, FamilyInvitation, FamilyDependent, FamilyAuditEvent, Medication)}
    consent = {"share_medications": True, "share_appointments": True,
               "share_documents": True, "share_adherence": True}
    calls = [
        ("GET", url, owner, None),
        ("PATCH", url, owner, {"name": "Back again"}),
        ("POST", f"{url}/invitations", owner, {"email": "new@example.com"}),
        ("GET", f"{url}/invitations", owner, None),
        ("POST", f"{url}/invitations/{home['pending']['id']}/revoke", owner, None),
        ("GET", f"{url}/members", member, None),
        ("PATCH", person, owner, {"can_view_medications": False}),
        ("DELETE", person, owner, None),
        ("DELETE", f"{url}/members/me", member, None),
        ("PATCH", f"{url}/consent", member, consent),
        ("POST", f"{url}/dependents", owner,
         {"full_name": "Second", "relationship_label": "Child"}),
        ("GET", f"{url}/dependents", owner, None),
        ("PATCH", dependent, owner, {"full_name": "Changed"}),
        ("DELETE", dependent, owner, None),
        ("GET", f"{url}/shared/medications", owner, None),
        ("PATCH", f"{url}/shared/medications/{home['med_id']}", owner, {"dosage": "1 g"}),
        ("GET", f"{url}/shared/appointments", owner, None),
        ("PATCH", f"{url}/shared/appointments/{home['appt_id']}", owner, {"title": "Moved"}),
        ("GET", f"{url}/shared/documents", owner, None),
        ("GET", f"{url}/shared/adherence", owner, None),
        ("GET", f"{url}/audit", owner, None),
    ]
    for method, path, headers, body in calls:
        r = client.request(method, path, headers=headers, json=body)
        assert r.status_code == 404, (method, path, r.status_code, r.text)
    for action in ("accept", "reject"):
        r = client.post(f"{BASE}/invitations/{action}", headers=home["invitee"],
                        json={"token": home["pending"]["token"]})
        assert r.status_code == 409, (action, r.text)
    assert {m: _snapshot(db, m) for m in before} == before


def test_repeated_delete_is_a_safe_no_op(client, db, home):
    assert client.delete(home["url"], headers=home["owner"]).status_code == 204
    first = (_snapshot(db, FamilyCircle), _snapshot(db, FamilyAuditEvent))
    assert client.delete(home["url"], headers=home["owner"]).status_code == 204
    assert (_snapshot(db, FamilyCircle), _snapshot(db, FamilyAuditEvent)) == first
    assert client.delete(home["url"], headers=home["member"]).status_code == 404


def test_simultaneous_deletes_record_one_event(client, db, home):
    with ThreadPoolExecutor(max_workers=4) as pool:
        codes = list(pool.map(
            lambda _: client.delete(home["url"], headers=home["owner"]).status_code,
            range(4)))
    assert codes == [204] * 4
    assert db.scalar(select(func.count()).select_from(FamilyAuditEvent).where(
        FamilyAuditEvent.action == "circle.deleted")) == 1


def test_other_circles_keep_working(client, home):
    other = client.post(f"{BASE}/circles", headers=home["owner"], json={"name": "Work"}).json()
    assert client.delete(home["url"], headers=home["owner"]).status_code == 204
    listed = client.get(f"{BASE}/circles", headers=home["owner"]).json()
    assert [c["id"] for c in listed] == [other["id"]]
    assert client.post(f"{BASE}/circles/{other['id']}/invitations", headers=home["owner"],
                       json={"email": "member@example.com"}).status_code == 201


@pytest.mark.parametrize("statement", [
    "UPDATE family_audit_events SET action = 'tampered'",
    "DELETE FROM family_audit_events",
    "DELETE FROM family_circles",  # the cascade into the audit trail
])
def test_append_only_trigger_is_still_active(client, db, home, statement):
    before = _snapshot(db, FamilyAuditEvent)
    with pytest.raises(DBAPIError, match="append-only"):
        with engine.begin() as conn:
            conn.execute(text(statement))
    assert _snapshot(db, FamilyAuditEvent) == before


def test_downgrade_refuses_to_bring_deleted_circles_back(client, db, home):
    assert client.delete(home["url"], headers=home["owner"]).status_code == 204
    db.rollback()
    cfg = alembic_config()
    with pytest.raises(RuntimeError, match="would reappear"):
        with engine.begin() as conn:
            cfg.attributes["connection"] = conn
            command.downgrade(cfg, "0011")
