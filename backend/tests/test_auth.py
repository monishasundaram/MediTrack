import logging
import uuid
from datetime import datetime, timedelta, timezone

import jwt
import pytest
from sqlalchemy import select, text

from app import security
from app.config import get_settings
from app.models import User
from app.routers import auth as auth_router

REGISTER = "/api/auth/register"
LOGIN = "/api/auth/login"
ME = "/api/auth/me"


def _auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


# ---------------------------------------------------------------- register
def test_register_success_creates_user_and_returns_token(client, db, valid_payload):
    r = client.post(REGISTER, json=valid_payload)
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["token_type"] == "bearer"
    assert body["expires_in"] == get_settings().access_token_expire_minutes * 60
    assert body["user"]["email"] == "asha@example.com"
    assert body["user"]["full_name"] == "Asha Rao"
    assert body["user"]["phone"] == "+919876543210"
    assert "password" not in str(body).lower().replace("password_hash", "")
    assert "password_hash" not in body["user"]

    user = db.scalar(select(User).where(User.email == "asha@example.com"))
    assert user is not None
    assert user.created_at is not None
    # Never plain text, and a real Argon2id hash.
    assert user.password_hash != valid_payload["password"]
    assert user.password_hash.startswith("$argon2id$")
    assert security.verify_password(valid_payload["password"], user.password_hash)

    # The token really belongs to that user.
    assert security.decode_access_token(body["access_token"]) == user.id


def test_register_normalizes_email_and_phone(client, db, valid_payload):
    valid_payload["email"] = "  Asha@Example.COM "
    valid_payload["phone"] = "+91 98765-43210"
    r = client.post(REGISTER, json=valid_payload)
    assert r.status_code == 201, r.text
    assert r.json()["user"]["email"] == "asha@example.com"
    assert r.json()["user"]["phone"] == "+919876543210"


def test_register_duplicate_email_is_rejected_case_insensitively(client, db, valid_payload):
    assert client.post(REGISTER, json=valid_payload).status_code == 201
    valid_payload["email"] = "ASHA@example.com"
    r = client.post(REGISTER, json=valid_payload)
    assert r.status_code == 409
    assert r.json()["detail"] == "email_already_registered"
    assert "email" in r.json()["fields"]
    assert db.scalar(text("SELECT count(*) FROM users")) == 1


def test_register_duplicate_race_is_caught_by_db_constraint(client, db, valid_payload, monkeypatch):
    """Both requests pass the pre-check; the unique index must still stop #2."""
    assert client.post(REGISTER, json=valid_payload).status_code == 201
    monkeypatch.setattr(auth_router, "get_user_by_email", lambda *_: None)
    r = client.post(REGISTER, json=valid_payload)
    assert r.status_code == 409
    assert r.json()["detail"] == "email_already_registered"
    assert db.scalar(text("SELECT count(*) FROM users")) == 1


@pytest.mark.parametrize(
    "field,value,expected_field",
    [
        ("email", "not-an-email", "email"),
        ("email", "missing@tld", "email"),
        ("phone", "12345", "phone"),
        ("phone", "abcdefghijk", "phone"),
        ("password", "short1A", "password"),
        ("password", "alllowercase1", "password"),
        ("password", "ALLUPPERCASE1", "password"),
        ("password", "NoDigitsHere", "password"),
        ("full_name", "A", "full_name"),
    ],
)
def test_register_validation_errors(client, db, valid_payload, field, value, expected_field):
    valid_payload[field] = value
    r = client.post(REGISTER, json=valid_payload)
    assert r.status_code == 422
    body = r.json()
    assert body["detail"] == "validation_error"
    assert expected_field in body["fields"]
    assert db.scalar(text("SELECT count(*) FROM users")) == 0


def test_register_missing_fields(client):
    r = client.post(REGISTER, json={})
    assert r.status_code == 422
    assert set(r.json()["fields"]) == {"full_name", "email", "phone", "password"}


def test_validation_error_never_echoes_the_password(client, valid_payload):
    valid_payload["password"] = "weak-secret-value"
    r = client.post(REGISTER, json=valid_payload)
    assert r.status_code == 422
    assert "weak-secret-value" not in r.text


# ------------------------------------------------------------------- login
def test_login_success(client, valid_payload):
    client.post(REGISTER, json=valid_payload)
    r = client.post(LOGIN, json={"email": "ASHA@example.com", "password": valid_payload["password"]})
    assert r.status_code == 200, r.text
    token = r.json()["access_token"]
    me = client.get(ME, headers=_auth(token))
    assert me.status_code == 200
    assert me.json()["email"] == "asha@example.com"


def test_login_wrong_password_is_401(client, valid_payload):
    client.post(REGISTER, json=valid_payload)
    r = client.post(LOGIN, json={"email": valid_payload["email"], "password": "Wrong-Password1"})
    assert r.status_code == 401
    assert r.json()["detail"] == "invalid_credentials"
    assert "access_token" not in r.json()


def test_login_unknown_email_looks_identical_to_wrong_password(client, valid_payload):
    client.post(REGISTER, json=valid_payload)
    wrong_pw = client.post(LOGIN, json={"email": valid_payload["email"], "password": "Wrong-Password1"})
    no_user = client.post(LOGIN, json={"email": "nobody@example.com", "password": "Wrong-Password1"})
    assert no_user.status_code == wrong_pw.status_code == 401
    assert no_user.json() == wrong_pw.json()


def test_login_malformed_email_is_422(client):
    r = client.post(LOGIN, json={"email": "nope", "password": "x"})
    assert r.status_code == 422
    assert "email" in r.json()["fields"]


def test_login_empty_password_is_422(client):
    r = client.post(LOGIN, json={"email": "a@example.com", "password": ""})
    assert r.status_code == 422


# --------------------------------------------------------------------- JWT
def test_me_requires_token(client):
    r = client.get(ME)
    assert r.status_code == 401
    assert r.json()["detail"] == "not_authenticated"


def test_me_rejects_garbage_token(client):
    r = client.get(ME, headers=_auth("not.a.jwt"))
    assert r.status_code == 401
    assert r.json()["detail"] == "token_invalid"


def test_me_rejects_expired_token(client, valid_payload):
    uid = uuid.UUID(client.post(REGISTER, json=valid_payload).json()["user"]["id"])
    s = get_settings()
    now = datetime.now(timezone.utc)
    expired = jwt.encode(
        {"sub": str(uid), "type": "access", "iat": now - timedelta(hours=2), "exp": now - timedelta(hours=1)},
        s.jwt_secret.get_secret_value(),
        algorithm=s.jwt_algorithm,
    )
    r = client.get(ME, headers=_auth(expired))
    assert r.status_code == 401
    assert r.json()["detail"] == "token_expired"


def test_me_rejects_token_signed_with_other_secret(client, valid_payload):
    uid = client.post(REGISTER, json=valid_payload).json()["user"]["id"]
    now = datetime.now(timezone.utc)
    forged = jwt.encode(
        {"sub": uid, "type": "access", "iat": now, "exp": now + timedelta(hours=1)},
        "a-completely-different-secret-value-123456",
        algorithm="HS256",
    )
    assert client.get(ME, headers=_auth(forged)).status_code == 401


def test_me_rejects_unsigned_alg_none_token(client, valid_payload):
    uid = client.post(REGISTER, json=valid_payload).json()["user"]["id"]
    now = datetime.now(timezone.utc)
    none_token = jwt.encode(
        {"sub": uid, "type": "access", "iat": now, "exp": now + timedelta(hours=1)},
        key=None,
        algorithm="none",
    )
    assert client.get(ME, headers=_auth(none_token)).status_code == 401


def test_token_for_deleted_user_is_rejected(client, db, valid_payload):
    token = client.post(REGISTER, json=valid_payload).json()["access_token"]
    db.execute(text("DELETE FROM users"))
    db.commit()
    assert client.get(ME, headers=_auth(token)).status_code == 401


# --------------------------------------------------- logging / CORS / misc
def test_passwords_never_appear_in_logs(client, valid_payload, caplog):
    secret = "Sup3rUniquePassw0rdMarker"
    valid_payload["password"] = secret
    with caplog.at_level(logging.DEBUG):
        client.post(REGISTER, json=valid_payload)
        client.post(LOGIN, json={"email": valid_payload["email"], "password": secret})
        client.post(LOGIN, json={"email": valid_payload["email"], "password": secret + "x"})
    assert secret not in caplog.text


def test_cors_allows_flutter_web_localhost_any_port(client):
    r = client.options(
        REGISTER,
        headers={
            "Origin": "http://localhost:53412",
            "Access-Control-Request-Method": "POST",
            "Access-Control-Request-Headers": "content-type",
        },
    )
    assert r.status_code == 200
    assert r.headers["access-control-allow-origin"] == "http://localhost:53412"


def test_cors_blocks_unknown_origin(client):
    r = client.options(
        REGISTER,
        headers={"Origin": "https://evil.example", "Access-Control-Request-Method": "POST"},
    )
    assert "access-control-allow-origin" not in r.headers


def test_health(client):
    assert client.get("/health").json() == {"status": "ok"}


def test_unknown_route_uses_structured_error(client):
    r = client.get("/api/nope")
    assert r.status_code == 404
    assert r.json()["detail"] == "http_404"
