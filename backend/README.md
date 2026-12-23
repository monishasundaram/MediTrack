# MediTrack backend (FastAPI + PostgreSQL)

## API

| Method | Path | Body | Success | Errors |
|---|---|---|---|---|
| POST | `/api/auth/register` | `{full_name, email, phone, password}` | `201` `{access_token, token_type, expires_in, user}` | `409 email_already_registered`, `422 validation_error` |
| POST | `/api/auth/login` | `{email, password}` | `200` same shape | `401 invalid_credentials`, `422 validation_error` |
| GET | `/api/auth/me` | `Authorization: Bearer <token>` | `200` user | `401 not_authenticated / token_invalid / token_expired` |
| POST | `/api/auth/forgot-password` | `{email}` | `202` always, same body for any email | `422` malformed email |
| POST | `/api/auth/reset-password` | `{token, new_password}` | `200` | `400 token_invalid` (unknown/used), `410 token_expired`, `422` weak password |
| GET | `/reset-password?token=...` | | HTML page whose button opens the app | `400` page for malformed tokens |
| GET | `/health` | | `200 {"status":"ok"}` | |

Every error looks like `{"detail": "<code>", "message": "<readable text>", "fields": {"email": "..."}}`.

Password rules (same as the Flutter form): 8+ chars with upper case, lower case and a number.
Phone: 10-15 digits, optional leading `+`.

## Run (Windows PowerShell, from this folder)

### 1. Configure
```powershell
copy .env.example .env
python -c "import secrets; print(secrets.token_urlsafe(64))"   # paste into JWT_SECRET in .env
# also set POSTGRES_PASSWORD in .env
```

### 2. PostgreSQL (pick one)
Docker:
```powershell
docker compose up -d db
docker compose ps          # wait until "healthy"
```
Or an installed PostgreSQL (psql as the postgres superuser):
```sql
CREATE ROLE meditrack LOGIN CREATEDB PASSWORD 'same-as-your-.env';
CREATE DATABASE meditrack OWNER meditrack;
```

### 3. FastAPI
```powershell
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```
Tables are created on startup (development only). Docs: http://localhost:8000/docs

### 4. Tests (real PostgreSQL, separate `meditrack_test` database)
```powershell
pytest -v
```

### 5. Flutter
```powershell
cd D:\Tasks\meditrack
flutter pub add dio
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000     # Android emulator
```
Physical phone on the same Wi-Fi: use your PC's IPv4 (`ipconfig`), e.g. `http://192.168.1.20:8000`,
and allow port 8000 in Windows Firewall. Phone on USB: `adb reverse tcp:8000 tcp:8000`, then use `http://127.0.0.1:8000`.

Android blocks plain `http://` on API 28+, so for development add `android:usesCleartextTraffic="true"`
to the `<application>` tag in `android/app/src/debug/AndroidManifest.xml` (debug only; production must use HTTPS).
Release builds also need `<uses-permission android:name="android.permission.INTERNET"/>` in the main manifest.

## Security notes
- Passwords hashed with Argon2id; unknown email and wrong password return the identical 401 (with a dummy hash check for timing).
- 422 responses never echo the submitted input (FastAPI's default would include the password).
- No SQL echo, no body logging. `JWT_SECRET` must be 32+ characters or the server refuses to start.
- Not yet done: rate limiting / lockout on login, refresh tokens, token revocation, Alembic migrations, HTTPS.

## Password reset flow
1. App calls `forgot-password`. The reply is identical for every email; the lookup and email happen after the reply is sent.
2. The email contains `RESET_LINK_BASE_URL?token=...` (valid 30 minutes, one use, a newer request cancels older links, max one email per 60 s per account).
3. That page's button opens `meditrack:///reset-password?token=...` in the app, which calls `reset-password`.
4. Only a SHA-256 hash of the token is stored.

Development: with `EMAIL_BACKEND=console` the email is printed in the uvicorn window.
To test on the phone without email, copy the link and run (adb path as in the setup notes):
`adb shell am start -a android.intent.action.VIEW -d "meditrack:///reset-password?token=PASTE_TOKEN"`

Android needs this inside the `<activity>` of `android/app/src/main/AndroidManifest.xml`:
```xml
<intent-filter>
    <action android:name="android.intent.action.VIEW"/>
    <category android:name="android.intent.category.DEFAULT"/>
    <category android:name="android.intent.category.BROWSABLE"/>
    <data android:scheme="meditrack"/>
</intent-filter>
```
Real email (Gmail example, `.env`): `EMAIL_BACKEND=smtp`, `SMTP_HOST=smtp.gmail.com`, `SMTP_PORT=587`,
`SMTP_USERNAME=<you>@gmail.com`, `SMTP_PASSWORD=<16-char App Password>`, `SMTP_FROM="MediTrack <you@gmail.com>"`.
Check it with `python -m app.send_test_email you@gmail.com` (prints the real error if it fails).

Production: set `EMAIL_BACKEND=smtp` + SMTP_*, `APP_ENV=production`, and an https `RESET_LINK_BASE_URL`.
Not done: per-IP rate limiting, ending existing login sessions after a reset (JWTs are stateless), cleanup of expired tokens.
