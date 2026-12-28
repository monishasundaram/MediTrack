# MediTrack — Windows development setup

This guide describes the repository as it exists now. Run commands from PowerShell unless stated otherwise.

## 1. Prerequisites

- Flutter SDK compatible with the `environment.sdk` constraint in `pubspec.yaml`
- Android Studio / Android SDK and a physical Android device or emulator
- Python 3.12 (the tested project environment)
- PostgreSQL and a database/user for MediTrack
- Git

Optional prescription OCR:
- Tesseract OCR installed on the backend machine and available on `PATH`
- The Python package `pytesseract` is already listed in `backend/requirements.txt`
- Image OCR supports JPG/PNG. Text-based PDFs are read with `pypdf`; scanned PDF pages are not OCRed.

## 2. Flutter dependencies

From the repository root:

```powershell
flutter pub get
flutter analyze
flutter test
```

## 3. Backend environment

```powershell
Set-Location .\backend
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
Copy-Item .env.example .env
```

Edit `backend/.env`. Set PostgreSQL credentials and generate a strong JWT secret:

```powershell
python -c "import secrets; print(secrets.token_urlsafe(64))"
```

Paste the generated value into `JWT_SECRET`. Never commit `.env`, production secrets, database files, private uploads, or signing keys.

For local development, `APP_ENV=development` and `EMAIL_BACKEND=console` allow password-reset links to be printed in the backend terminal. Configure SMTP before using email flows outside local development. Production mode intentionally rejects console email.

Optional Medicine Intelligence configuration:
- `OPENFDA_API_KEY` is optional.
- AI explanations remain unavailable unless `MEDICINE_AI_BASE_URL`, `MEDICINE_AI_MODEL`, and `MEDICINE_AI_API_KEY` are all configured. The base URL must use HTTPS. Keep the key server-side only.
- AI explanation requests require explicit user consent in the app.

## 4. Database migrations

Ensure PostgreSQL is running and the database exists. From `backend/`:

```powershell
alembic upgrade head
python -m compileall app
pytest -q
```

The API checks that migrations are current at startup when `REQUIRE_MIGRATIONS` is enabled. Do not use `create_all` as a substitute for Alembic migrations.

## 5. Run the backend

From `backend/` with the virtual environment active:

```powershell
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Keep this terminal running. API health check: `http://127.0.0.1:8000/health`.

## 6. Connect Flutter to the backend

For Android emulator use `10.0.2.2` to reach the host machine:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

For a physical Android phone, connect phone and PC to the same trusted Wi-Fi network, find the PC's Wi-Fi IPv4 address using `ipconfig`, then use that address:

```powershell
flutter run -d <ANDROID_DEVICE_ID> --dart-define=API_BASE_URL=http://<PC_WIFI_IPV4>:8000
```

Do not use `127.0.0.1` as the API host on a physical phone; it points to the phone itself. Allow port 8000 through Windows Firewall only on a trusted private network. Avoid exposing the development server to public networks.

## 7. Final local verification

From repository root:

```powershell
flutter analyze
flutter test
Set-Location .\backend
python -m compileall app
pytest -q
```

For a physical-device smoke test, verify registration/login, password reset, medication creation, schedule and dose actions, document upload/preview, appointment flow, family access boundaries, offline queue and manual sync, and Medicine Intelligence unavailable/no-match/available states.

## 8. Known limitations

- Public medicine-reference coverage is primarily U.S.-based (RxNorm, DailyMed and openFDA); it is not an Indian approval or availability checker.
- OCR is not a clinical prescription parser. Scanned PDF OCR is not supported; JPG/PNG image OCR requires Tesseract installed on the backend host.
- Offline support is intentionally limited to the implemented dose-operation queue and manual push synchronization. Do not describe it as full offline access to all health records or automatic background synchronization.
- AI explanations are optional, source-grounded educational summaries, not medical advice.
