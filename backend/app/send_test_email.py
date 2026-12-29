"""Check your email settings:  python -m app.send_test_email you@example.com

Sends one test message with the configured EMAIL_BACKEND and prints the real
error if it fails (the password-reset endpoint hides errors from the client)."""
import sys

from app import mailer
from app.config import get_settings


def main(argv: list[str]) -> int:
    if len(argv) != 2 or "@" not in argv[1]:
        print("Usage: python -m app.send_test_email you@example.com")
        return 2
    settings = get_settings()
    if settings.email_backend == "console":
        print("EMAIL_BACKEND is 'console', so nothing is emailed (it only prints).")
        print("Set EMAIL_BACKEND=brevo (or smtp) with its settings, then try again.")
        return 2
    if settings.email_backend == "brevo":
        print(f"Sending through the Brevo API as {settings.smtp_from} ...")
    else:
        print(f"Sending via {settings.smtp_host}:{settings.smtp_port} as {settings.smtp_username or '(no login)'} ...")
    try:
        mailer.get_email_sender().send(
            argv[1], "MediTrack test email", "If you can read this, MediTrack can send email."
        )
    except Exception as exc:
        print(f"FAILED: {type(exc).__name__}: {str(exc)[:300]}")
        if "535" in str(exc) or "Authentication" in type(exc).__name__:
            print("Hint: the login was rejected. For Gmail use a 16-character App Password "
                  "(2-Step Verification must be on), not your normal password.")
        elif isinstance(exc, OSError):
            print("Hint: cannot reach the SMTP server. Check SMTP_HOST / SMTP_PORT and your internet.")
        return 1
    print(f"Sent to {argv[1]}. Check the inbox and the spam folder.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
