import json

import httpx
import pytest
from pydantic import ValidationError

from app.config import Settings, get_settings
from app.mailer import BrevoEmailSender, EmailDeliveryError


def _settings():
    return get_settings().model_copy(update={"smtp_from": "MediTrack <care@example.com>"})


def test_brevo_sends_over_https_with_the_configured_sender():
    seen = []

    def handler(request):
        seen.append(request)
        return httpx.Response(201, json={"messageId": "1"})

    client = httpx.Client(transport=httpx.MockTransport(handler))
    BrevoEmailSender(_settings(), client).send("a@example.com", "Hi", "Body")
    assert str(seen[0].url) == "https://api.brevo.com/v3/smtp/email"
    sent = json.loads(seen[0].content)
    assert sent["sender"] == {"name": "MediTrack", "email": "care@example.com"}
    assert sent["to"] == [{"email": "a@example.com"}]


def test_a_rejected_email_raises_without_leaking_the_message():
    client = httpx.Client(transport=httpx.MockTransport(lambda r: httpx.Response(401)))
    with pytest.raises(EmailDeliveryError) as error:
        BrevoEmailSender(_settings(), client).send("a@example.com", "Hi", "secret-link")
    assert "401" in str(error.value)
    assert "secret-link" not in str(error.value)


def test_brevo_without_a_key_is_refused_at_startup():
    with pytest.raises(ValidationError):
        Settings(email_backend="brevo", brevo_api_key="", _env_file=None)
