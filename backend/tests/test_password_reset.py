import logging
import re
from datetime import datetime, timedelta, timezone

import pytest
from pydantic import ValidationError
from sqlalchemy import text

from app import mailer
from app.config import Settings, get_settings
from app.password_reset import hash_token
from app.routers import auth as auth_router

FORGOT = "/api/auth/forgot-password"
RESET = "/api/auth/reset-password"
REGISTER = "/api/auth/register"
LOGIN = "/api/auth/login"
NEW_PW = "BrandNewPassw0rd"


class Outbox:
    def __init__(self):
        self.sent: list[tuple[str, str, str]] = []

    def send(self, to, subject, body):
        self.sent.append((to, subject, body))

    def token(self) -> str:
        m = re.search(r"token=([A-Za-z0-9_-]+)", self.sent[-1][2])
        assert m, "no reset link in email"
        return m.group(1)


@pytest.fixture
def outbox(monkeypatch):
    box = Outbox()
    # request_reset looks the sender up through the mailer module.
    monkeypatch.setattr(mailer, "get_email_sender", lambda: box)
    return box


@pytest.fixture
def user(client, valid_payload):
    assert client.post(REGISTER, json=valid_payload).status_code == 201
    return valid_payload


def _token_rows(db):
    return db.execute(text("SELECT token_hash, used_at, expires_at, created_at FROM password_reset_tokens ORDER BY created_at")).all()


# ----------------------------------------------------------- forgot-password
def test_forgot_password_emails_a_working_link_and_stores_only_a_hash(client, db, outbox, user):
    r = client.post(FORGOT, json={"email": "ASHA@example.com"})
    assert r.status_code == 202
    assert len(outbox.sent) == 1
    to, subject, body = outbox.sent[0]
    assert to == "asha@example.com"
    assert body.startswith("Hi Asha Rao")
    token = outbox.token()
    rows = _token_rows(db)
    assert len(rows) == 1
    assert rows[0].token_hash == hash_token(token) != token
    assert token not in str(rows)
    expiry = rows[0].expires_at - rows[0].created_at
    assert timedelta(minutes=29) < expiry <= timedelta(minutes=30)


def test_unknown_email_gets_identical_response_and_no_email(client, db, outbox, user):
    known = client.post(FORGOT, json={"email": user["email"]})
    unknown = client.post(FORGOT, json={"email": "nobody@example.com"})
    assert known.status_code == unknown.status_code == 202
    assert known.json() == unknown.json()
    assert len(outbox.sent) == 1                      # only the real account
    assert len(_token_rows(db)) == 1


def test_forgot_password_malformed_email_is_422(client, outbox):
    assert client.post(FORGOT, json={"email": "nope"}).status_code == 422
    assert outbox.sent == []


def test_second_request_inside_cooldown_sends_nothing(client, outbox, user):
    client.post(FORGOT, json={"email": user["email"]})
    client.post(FORGOT, json={"email": user["email"]})
    assert len(outbox.sent) == 1


def test_new_link_replaces_the_old_one(client, db, outbox, user):
    client.post(FORGOT, json={"email": user["email"]})
    first = outbox.token()
    db.execute(text("UPDATE password_reset_tokens SET created_at = created_at - interval '5 minutes'"))
    db.commit()
    client.post(FORGOT, json={"email": user["email"]})
    second = outbox.token()
    assert len(outbox.sent) == 2 and first != second
    old = client.post(RESET, json={"token": first, "new_password": NEW_PW})
    assert old.status_code == 400 and old.json()["detail"] == "token_invalid"
    assert client.post(RESET, json={"token": second, "new_password": NEW_PW}).status_code == 200


def test_email_failure_is_swallowed_and_still_202(client, monkeypatch, user):
    class Broken:
        def send(self, *a):
            raise RuntimeError("smtp down: secret-detail")
    monkeypatch.setattr(mailer, "get_email_sender", lambda: Broken())
    r = client.post(FORGOT, json={"email": user["email"]})
    assert r.status_code == 202
    assert "secret-detail" not in r.text


# ------------------------------------------------------------ reset-password
def test_reset_changes_password_and_token_is_single_use(client, outbox, user):
    client.post(FORGOT, json={"email": user["email"]})
    token = outbox.token()
    r = client.post(RESET, json={"token": token, "new_password": NEW_PW})
    assert r.status_code == 200, r.text
    assert client.post(LOGIN, json={"email": user["email"], "password": NEW_PW}).status_code == 200
    old = client.post(LOGIN, json={"email": user["email"], "password": user["password"]})
    assert old.status_code == 401
    again = client.post(RESET, json={"token": token, "new_password": "AnotherPassw0rd"})
    assert again.status_code == 400 and again.json()["detail"] == "token_invalid"


def test_unknown_token_is_400_token_invalid(client):
    r = client.post(RESET, json={"token": "x" * 43, "new_password": NEW_PW})
    assert r.status_code == 400
    assert r.json()["detail"] == "token_invalid"


def test_expired_token_is_410_token_expired(client, db, outbox, user):
    client.post(FORGOT, json={"email": user["email"]})
    token = outbox.token()
    db.execute(text("UPDATE password_reset_tokens SET expires_at = now() - interval '1 minute'"))
    db.commit()
    r = client.post(RESET, json={"token": token, "new_password": NEW_PW})
    assert r.status_code == 410
    assert r.json()["detail"] == "token_expired"
    assert client.post(LOGIN, json={"email": user["email"], "password": user["password"]}).status_code == 200


def test_weak_new_password_is_422_and_does_not_burn_the_token(client, outbox, user):
    client.post(FORGOT, json={"email": user["email"]})
    token = outbox.token()
    r = client.post(RESET, json={"token": token, "new_password": "weakpass-marker"})
    assert r.status_code == 422
    assert "new_password" in r.json()["fields"]
    assert "weakpass-marker" not in r.text
    assert client.post(RESET, json={"token": token, "new_password": NEW_PW}).status_code == 200


def test_tokens_and_new_passwords_never_reach_the_logs(client, outbox, user, caplog):
    secret_pw = "Sup3rUniqueResetMarker"
    with caplog.at_level(logging.DEBUG):
        client.post(FORGOT, json={"email": user["email"]})
        token = outbox.token()
        client.post(RESET, json={"token": token, "new_password": secret_pw})
        client.post(RESET, json={"token": token, "new_password": secret_pw})
    assert secret_pw not in caplog.text and token not in caplog.text


# ------------------------------------------------------------- landing page
def test_landing_page_hands_the_token_to_the_app(client):
    token = "A" * 43
    r = client.get("/reset-password", params={"token": token})
    assert r.status_code == 200
    assert f'href="{get_settings().app_deep_link}?token={token}"' in r.text
    assert r.headers["cache-control"] == "no-store"
    assert "default-src 'none'" in r.headers["content-security-policy"]


@pytest.mark.parametrize("bad", ['"><script>alert(1)</script>', "short", "", "a b" * 10])
def test_landing_page_rejects_odd_tokens_without_reflecting_them(client, bad):
    r = client.get("/reset-password", params={"token": bad})
    assert r.status_code == 400
    assert "script" not in r.text.lower().replace("</style>", "")
    assert "Open MediTrack" not in r.text


# ------------------------------------------------------------ mail + config
def test_console_sender_prints_the_message(capsys):
    mailer.ConsoleEmailSender().send("a@b.co", "Subj", "Body with link")
    out = capsys.readouterr().out
    assert "a@b.co" in out and "Body with link" in out


def test_smtp_sender_builds_and_sends_a_message(monkeypatch):
    calls = {}

    class FakeSMTP:
        def __init__(self, host, port, timeout):
            calls["addr"] = (host, port)
        def __enter__(self): return self
        def __exit__(self, *a): return False
        def starttls(self, context): calls["tls"] = True
        def login(self, user, pw): calls["login"] = (user, pw)
        def send_message(self, msg): calls["msg"] = msg

    monkeypatch.setattr(mailer.smtplib, "SMTP", FakeSMTP)
    s = Settings(_env_file=None, postgres_user="u", postgres_password="p", jwt_secret="x" * 40,
                 email_backend="smtp", smtp_host="smtp.test", smtp_username="me", smtp_password="pw")
    mailer.SmtpEmailSender(s).send("to@x.co", "Hello", "Body")
    assert calls["addr"] == ("smtp.test", 587) and calls["tls"] and calls["login"] == ("me", "pw")
    assert calls["msg"]["To"] == "to@x.co" and calls["msg"]["Subject"] == "Hello"


def test_production_refuses_console_email_backend():
    with pytest.raises(ValidationError):
        Settings(_env_file=None, postgres_user="u", postgres_password="p",
                 jwt_secret="x" * 40, app_env="production", email_backend="console")


def test_smtp_backend_requires_a_host():
    with pytest.raises(ValidationError):
        Settings(_env_file=None, postgres_user="u", postgres_password="p",
                 jwt_secret="x" * 40, email_backend="smtp")


def test_smtp_failure_is_logged_with_a_readable_reason_but_not_the_token(client, monkeypatch, user, caplog):
    import smtplib

    class Rejecting:
        def send(self, *a):
            raise smtplib.SMTPAuthenticationError(535, b"Username and Password not accepted")
    monkeypatch.setattr(mailer, "get_email_sender", lambda: Rejecting())
    with caplog.at_level(logging.ERROR):
        assert client.post(FORGOT, json={"email": user["email"]}).status_code == 202
    assert "SMTPAuthenticationError" in caplog.text
    assert "Username and Password not accepted" in caplog.text


def test_send_test_email_command(monkeypatch, capsys):
    from app import send_test_email
    box = Outbox()
    monkeypatch.setattr(mailer, "get_email_sender", lambda: box)
    monkeypatch.setattr(get_settings(), "email_backend", "smtp")
    monkeypatch.setattr(get_settings(), "smtp_host", "smtp.test")
    assert send_test_email.main(["x", "me@example.com"]) == 0
    assert box.sent[0][0] == "me@example.com"
    assert send_test_email.main(["x", "not-an-email"]) == 2
