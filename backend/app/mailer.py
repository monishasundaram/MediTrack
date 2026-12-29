"""Outgoing email. The console backend is for development only: it prints the
whole message, including the reset link, to the server terminal."""
import logging
import smtplib
import ssl
from email.message import EmailMessage
from email.utils import parseaddr
from typing import Protocol

import httpx

from app.config import Settings, get_settings

logger = logging.getLogger("meditrack.mailer")


class EmailSender(Protocol):
    def send(self, to: str, subject: str, body: str) -> None: ...


class ConsoleEmailSender:
    def send(self, to: str, subject: str, body: str) -> None:
        print(
            f"\n--- DEV EMAIL (not actually sent) ---\nTo: {to}\nSubject: {subject}\n\n"
            f"{body}\n-------------------------------------\n",
            flush=True,
        )


class SmtpEmailSender:
    def __init__(self, settings: Settings):
        self._s = settings

    def send(self, to: str, subject: str, body: str) -> None:
        msg = EmailMessage()
        msg["From"] = self._s.smtp_from
        msg["To"] = to
        msg["Subject"] = subject
        msg.set_content(body)
        with smtplib.SMTP(self._s.smtp_host, self._s.smtp_port, timeout=15) as smtp:
            if self._s.smtp_starttls:
                smtp.starttls(context=ssl.create_default_context())
            if self._s.smtp_username:
                smtp.login(self._s.smtp_username, self._s.smtp_password.get_secret_value())
            smtp.send_message(msg)


class EmailDeliveryError(OSError):
    """The email provider did not accept the message."""


class BrevoEmailSender:
    """Brevo's transactional email API (HTTPS, so no SMTP port is needed)."""

    URL = "https://api.brevo.com/v3/smtp/email"

    def __init__(self, settings: Settings, client: httpx.Client | None = None):
        self._s = settings
        self._client = client

    def send(self, to: str, subject: str, body: str) -> None:
        name, address = parseaddr(self._s.smtp_from)
        payload = {
            "sender": {"name": name or "MediTrack", "email": address},
            "to": [{"email": to}],
            "subject": subject,
            "textContent": body,
        }
        headers = {"api-key": self._s.brevo_api_key.get_secret_value()}
        client = self._client or httpx.Client(timeout=15)
        try:
            response = client.post(self.URL, json=payload, headers=headers)
            response.raise_for_status()
        except httpx.HTTPStatusError as exc:
            # Status only: the reply or request could echo the address or link.
            raise EmailDeliveryError(
                f"Email provider returned HTTP {exc.response.status_code}."
            ) from None
        except httpx.HTTPError as exc:
            raise EmailDeliveryError(
                f"Email provider unreachable ({type(exc).__name__})."
            ) from None
        finally:
            if self._client is None:
                client.close()


def get_email_sender() -> EmailSender:
    settings = get_settings()
    if settings.email_backend == "smtp":
        return SmtpEmailSender(settings)
    if settings.email_backend == "brevo":
        return BrevoEmailSender(settings)
    return ConsoleEmailSender()
