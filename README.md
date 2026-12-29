<div align="center">

# MediTrack 💊

**Your Health. Your Schedule. Your Care.**

A medication management and family-care application for Android, built with Flutter and FastAPI.

[![Download APK](https://img.shields.io/badge/Download-Android%20App-2F4156?style=for-the-badge&logo=android&logoColor=white)](https://github.com/monishasundaram/MediTrack/releases/latest)

![Version](https://img.shields.io/badge/Version-1.0.2-2F4156?style=flat-square)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat-square&logo=fastapi&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?style=flat-square&logo=postgresql&logoColor=white)

[Features](#-features) · [Download](#-download) · [Architecture](#-architecture) · [Setup](#-getting-started) · [Security](#-security--privacy) · [Disclaimer](#-medical-disclaimer)

</div>

---

## 📌 Overview

MediTrack brings everyday medication organization and family care into one mobile application. It helps users organize medicines, schedules, dose activity, refills, health documents, appointments and family-care relationships.

## ✨ Features

| Area | What you can do |
|---|---|
| 💊 **Medications** | Add and manage medicines, dosage details and schedules; review dose history |
| ⏰ **Reminders** | Receive medication notifications and record doses as Taken, Snoozed or Skipped |
| 📊 **Adherence** | Review medication activity and adherence progress |
| 📦 **Stock & Refills** | Track available stock, units per dose, refills and stock history |
| 👨‍👩‍👧 **Family & Caregivers** | Create and manage family circles, members and care relationships with access boundaries |
| 🚨 **Emergency** | Manage emergency contacts and view alert history; emergency communication is user-initiated |
| 📁 **Health Records** | Upload and preview supported files in private server-side storage; extract text from supported prescription images for manual review |
| 🏥 **Appointments** | Organize healthcare appointments |
| 🤖 **Medicine Intelligence** | Search public reference information from RxNorm, DailyMed and openFDA, with optional consent-based AI explanations |
| 📶 **Limited Offline Support** | Queue supported dose actions offline and manually sync them after reconnecting |

## 📥 Download

**Latest Android release:** [Open MediTrack Releases](https://github.com/monishasundaram/MediTrack/releases/latest)

Download the universal APK named **MediTrack-v1.0.2.apk** from the latest release assets. The release page is the single source for the current downloadable build.

**Minimum supported Android version:** Android 9 (Pie) or later.

To install: download the APK on your Android device, open it, allow installation from that source if Android asks, and then register or sign in. When updating an existing installation, install the newer APK over the existing app rather than uninstalling first.

## 🏗️ Architecture

```mermaid
flowchart TD
    A[Flutter Android App] --> B[Riverpod State Management]
    B -->|HTTPS / REST| C[FastAPI Backend]
    C --> D[(PostgreSQL)]
    C --> E[Private Document Storage]
    C --> F[RxNorm / DailyMed / openFDA]
    C --> G[Optional AI Provider]
```

## 🛠️ Tech Stack

| Layer | Technologies |
|---|---|
| Mobile | Flutter, Dart, Riverpod, GoRouter |
| Networking | Dio, HTTP |
| On-device | SQLite, Flutter Secure Storage, Flutter Local Notifications |
| Backend | Python, FastAPI, Pydantic, SQLAlchemy, Alembic |
| Database | PostgreSQL |
| Document processing | Tesseract OCR, PyPDF |
| Deployment | Render |

## 📂 Project Structure

```text
MediTrack/
├── android/              # Android configuration
├── assets/               # App assets and branding
├── lib/
│   ├── core/             # Shared app functionality
│   └── features/         # Feature modules
├── backend/
│   ├── app/              # FastAPI application
│   ├── migrations/       # Alembic migrations
│   ├── tests/            # Backend tests
│   ├── requirements.txt
│   └── .env.example
├── test/                 # Flutter tests
├── pubspec.yaml
├── SETUP.md
└── RELEASE_READINESS.md
```

## 🚀 Getting Started

These commands use Windows PowerShell. See [SETUP.md](SETUP.md) for the complete development guide.

### Prerequisites

- Flutter SDK compatible with the Dart SDK constraint in `pubspec.yaml`
- Android Studio and Android SDK
- Python 3.12
- PostgreSQL
- Git

### 1. Clone the repository and install Flutter dependencies

```powershell
git clone https://github.com/monishasundaram/MediTrack.git
Set-Location MediTrack
flutter pub get
```

### 2. Set up the backend

```powershell
Set-Location backend
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
Copy-Item .env.example .env
```

### 3. Configure the backend

Edit `backend/.env` with your PostgreSQL connection details, a strong JWT secret and email settings. Optional medicine-reference and AI provider settings can also be configured.

Generate a JWT secret:

```powershell
python -c "import secrets; print(secrets.token_urlsafe(64))"
```

Never commit `.env` files, credentials, API keys, database passwords or signing keys.

### 4. Run database migrations and start the API

From the `backend/` directory:

```powershell
alembic upgrade head
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Local health check: `http://127.0.0.1:8000/health`

### 5. Run the Flutter application

Open a second terminal at the repository root.

Android emulator:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Physical Android device (use the computer's trusted Wi-Fi IPv4 address):

```powershell
flutter run -d <ANDROID_DEVICE_ID> --dart-define=API_BASE_URL=http://<PC_WIFI_IPV4>:8000
```

Production backend:

```powershell
flutter run --dart-define=API_BASE_URL=https://meditrack-api-7wys.onrender.com
```

### 6. Build a release APK

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://meditrack-api-7wys.onrender.com
```

The generated APK is located at:

```text
build\app\outputs\flutter-apk\app-release.apk
```

## 🧪 Testing

Run from the repository root:

```powershell
flutter analyze
flutter test
```

Run from `backend/`:

```powershell
python -m compileall app
pytest -q
```

## 🔐 Security & Privacy

- Protected API operations use bearer-token authentication.
- Passwords are hashed by the backend; authentication tokens are stored using secure device storage.
- Health documents use private server-side storage and protected access.
- Family and caregiver features enforce access boundaries.
- AI explanations require explicit user consent. Requests include the medicine query and retrieved public reference excerpts; personal medication lists, schedules and patient records are not sent as part of those explanation requests.
- Keep production secrets and private configuration outside source control.

## ⚕️ Medical Disclaimer

MediTrack is a medication organization and health-information application. **It is not a substitute for qualified medical advice, diagnosis or treatment.**

- Medicine Intelligence provides reference information only. It does not prescribe, diagnose, check drug interactions, calculate doses or recommend treatment.
- Reference coverage is primarily U.S.-based and does not establish Indian regulatory approval or availability.
- Missing reference information does not mean a medicine has no risks.
- Prescription OCR may be inaccurate. Manually verify all extracted text.
- AI explanations may be incomplete or incorrect. Check them against the cited sources.

Always consult a qualified healthcare professional for medical decisions.

## 🤝 Contributing

Fork the repository, create a feature branch, make your changes, run the Flutter and backend tests, and open a pull request with a clear description. Report bugs and feature requests through [GitHub Issues](https://github.com/monishasundaram/MediTrack/issues).

## 📄 License

No open-source license has been specified. Contact the repository owner before redistributing or reusing the source code.

---

<div align="center">

[Repository](https://github.com/monishasundaram/MediTrack) · [Latest Release](https://github.com/monishasundaram/MediTrack/releases/latest) · [Backend API](https://meditrack-api-7wys.onrender.com)

</div>
