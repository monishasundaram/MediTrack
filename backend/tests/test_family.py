from sqlalchemy import select

from app.models import FamilyAuditEvent, FamilyInvitation, FamilyMember
from tests.helpers import register


def test_circle_owner_and_default_private_consent(client, db):
    owner = register(client)
    response = client.post("/api/family/circles", headers=owner, json={"name": "My Family"})
    assert response.status_code == 201, response.text
    circle = response.json()
    assert circle["role"] == "OWNER"
    assert circle["member_count"] == 1
    member = db.scalar(select(FamilyMember).where(FamilyMember.circle_id == circle["id"]))
    assert member.role == "OWNER"
    assert member.can_view_medications is True
    assert member.share_medications is False


def test_invitation_token_is_hashed_and_email_bound(client, db):
    owner = register(client, "owner@example.com", "Owner Person")
    invited = register(client, "member@example.com", "Member Person")
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    created = client.post(
        f"/api/family/circles/{circle['id']}/invitations",
        headers=owner,
        json={
            "email": "member@example.com",
            "role": "VIEWER",
            "permissions": {"can_view_medications": True},
            "expires_in_hours": 24,
        },
    )
    assert created.status_code == 201, created.text
    token = created.json()["token"]
    invite = db.scalar(select(FamilyInvitation))
    assert invite.token_hash != token
    assert len(invite.token_hash) == 64

    wrong_email = register(client, "other@example.com", "Other Person")
    rejected = client.post("/api/family/invitations/accept", headers=wrong_email,
                           json={"token": token})
    assert rejected.status_code == 403

    accepted = client.post("/api/family/invitations/accept", headers=invited,
                           json={"token": token})
    assert accepted.status_code == 200, accepted.text
    assert accepted.json()["role"] == "VIEWER"
    assert accepted.json()["can_view_medications"] is True
    assert accepted.json()["share_medications"] is False


def test_circle_membership_does_not_grant_health_data_access(client):
    owner = register(client, "owner@example.com", "Owner Person")
    viewer = register(client, "viewer@example.com", "Viewer Person")
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    invitation = client.post(
        f"/api/family/circles/{circle['id']}/invitations",
        headers=owner,
        json={"email": "viewer@example.com", "role": "VIEWER",
              "permissions": {"can_view_medications": False}},
    ).json()
    client.post("/api/family/invitations/accept", headers=viewer,
                json={"token": invitation["token"]})
    response = client.get(f"/api/family/circles/{circle['id']}/shared/medications",
                          headers=viewer)
    assert response.status_code == 403


def test_consent_is_member_controlled_and_revocable(client):
    owner = register(client, "owner@example.com", "Owner Person")
    viewer = register(client, "viewer@example.com", "Viewer Person")
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    invitation = client.post(
        f"/api/family/circles/{circle['id']}/invitations",
        headers=owner,
        json={"email": "viewer@example.com", "role": "VIEWER",
              "permissions": {"can_view_medications": True}},
    ).json()
    client.post("/api/family/invitations/accept", headers=viewer,
                json={"token": invitation["token"], "share_medications": True})
    consent = client.patch(
        f"/api/family/circles/{circle['id']}/consent", headers=viewer,
        json={"share_medications": False, "share_appointments": False,
              "share_documents": False, "share_adherence": False},
    )
    assert consent.status_code == 200, consent.text
    assert consent.json()["share_medications"] is False


def test_dependent_profile_is_owner_managed(client):
    owner = register(client)
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    created = client.post(
        f"/api/family/circles/{circle['id']}/dependents", headers=owner,
        json={"full_name": "Aarav Rao", "relationship_label": "Child",
              "blood_group": "O+", "allergies": "Peanuts"},
    )
    assert created.status_code == 201, created.text
    assert created.json()["full_name"] == "Aarav Rao"
    listed = client.get(f"/api/family/circles/{circle['id']}/dependents", headers=owner)
    assert listed.status_code == 200
    assert len(listed.json()) == 1


def test_audit_events_are_created_for_security_changes(client, db):
    owner = register(client)
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    events = db.scalars(select(FamilyAuditEvent).where(
        FamilyAuditEvent.circle_id == circle["id"]
    )).all()
    assert any(event.action == "circle.created" for event in events)


def test_health_data_requires_both_member_permission_and_owner_consent(client):
    owner = register(client, "owner@example.com", "Owner Person")
    caregiver = register(client, "caregiver@example.com", "Caregiver Person")
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    invitation = client.post(
        f"/api/family/circles/{circle['id']}/invitations",
        headers=owner,
        json={"email": "caregiver@example.com", "role": "CAREGIVER",
              "permissions": {"can_view_medications": True}},
    ).json()
    client.post("/api/family/invitations/accept", headers=caregiver,
                json={"token": invitation["token"]})
    medication = client.post(
        "/api/medications", headers=owner,
        json={"name": "Vitamin D", "dosage": "1000 IU", "form": "tablet",
              "times": ["08:00"], "stock_quantity": 10, "low_stock_threshold": 2},
    )
    assert medication.status_code == 201, medication.text

    before_consent = client.get(
        f"/api/family/circles/{circle['id']}/shared/medications",
        headers=caregiver,
    )
    assert before_consent.status_code == 200
    assert before_consent.json() == []

    consent = client.patch(
        f"/api/family/circles/{circle['id']}/consent", headers=owner,
        json={"share_medications": True, "share_appointments": False,
              "share_documents": False, "share_adherence": False},
    )
    assert consent.status_code == 200, consent.text

    after_consent = client.get(
        f"/api/family/circles/{circle['id']}/shared/medications",
        headers=caregiver,
    )
    assert after_consent.status_code == 200, after_consent.text
    assert len(after_consent.json()) == 1
    assert after_consent.json()[0]["owner_name"] == "Owner Person"


def test_non_owner_cannot_change_member_permissions_or_read_audit(client):
    owner = register(client, "owner@example.com", "Owner Person")
    member = register(client, "member@example.com", "Member Person")
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    invitation = client.post(
        f"/api/family/circles/{circle['id']}/invitations", headers=owner,
        json={"email": "member@example.com", "role": "VIEWER", "permissions": {}},
    ).json()
    accepted = client.post("/api/family/invitations/accept", headers=member,
                           json={"token": invitation["token"]}).json()
    changed = client.patch(
        f"/api/family/circles/{circle['id']}/members/{accepted['id']}",
        headers=member, json={"can_view_medications": True},
    )
    assert changed.status_code == 404
    audit = client.get(f"/api/family/circles/{circle['id']}/audit", headers=member)
    assert audit.status_code == 404


def test_viewer_cannot_receive_management_permissions(client):
    owner = register(client, "owner@example.com", "Owner Person")
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    response = client.post(
        f"/api/family/circles/{circle['id']}/invitations",
        headers=owner,
        json={"email": "viewer@example.com", "role": "VIEWER",
              "permissions": {"can_view_medications": True,
                              "can_manage_medications": True}},
    )
    assert response.status_code == 422


def test_revoked_invitation_cannot_be_accepted(client):
    owner = register(client, "owner@example.com", "Owner Person")
    guest = register(client, "guest@example.com", "Guest Person")
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    invitation = client.post(
        f"/api/family/circles/{circle['id']}/invitations",
        headers=owner,
        json={"email": "guest@example.com", "role": "VIEWER", "permissions": {}},
    ).json()
    revoked = client.post(
        f"/api/family/circles/{circle['id']}/invitations/{invitation['id']}/revoke",
        headers=owner,
    )
    assert revoked.status_code == 200
    assert revoked.json()["status"] == "Revoked"
    accepted = client.post("/api/family/invitations/accept", headers=guest,
                           json={"token": invitation["token"]})
    assert accepted.status_code == 409


def test_removed_member_loses_circle_access(client):
    owner = register(client, "owner@example.com", "Owner Person")
    guest = register(client, "guest@example.com", "Guest Person")
    circle = client.post("/api/family/circles", headers=owner, json={"name": "Home"}).json()
    invitation = client.post(
        f"/api/family/circles/{circle['id']}/invitations",
        headers=owner,
        json={"email": "guest@example.com", "role": "VIEWER", "permissions": {}},
    ).json()
    member = client.post("/api/family/invitations/accept", headers=guest,
                         json={"token": invitation["token"]}).json()
    removed = client.delete(
        f"/api/family/circles/{circle['id']}/members/{member['id']}",
        headers=owner,
    )
    assert removed.status_code == 204
    denied = client.get(f"/api/family/circles/{circle['id']}", headers=guest)
    assert denied.status_code == 404
