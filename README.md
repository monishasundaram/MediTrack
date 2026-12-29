<div align="center">

<img src="assets/logo.svg" width="120" alt="MediTrack logo" />

# MediTrack

**Your Health. Your Schedule. Your Care.**

An Android app for managing medications, family care and everyday health routines.

[![Download APK](https://img.shields.io/badge/Download-Android%20APK-2F4156?style=for-the-badge&logo=android&logoColor=white)](https://github.com/monishasundaram/MediTrack/releases/latest)

![Version](https://img.shields.io/badge/Version-1.0.2-2F4156?style=flat-square)
![Platform](https://img.shields.io/badge/Android-9%2B-3DDC84?style=flat-square&logo=android&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat-square&logo=fastapi&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?style=flat-square&logo=postgresql&logoColor=white)

[Features](#-features) · [Screenshots](#-screenshots) · [Install](#-install-the-app) · [Architecture](#%EF%B8%8F-architecture) · [Development](#-local-development) · [Security](#-security-and-privacy)

</div>

---

## 📌 Overview

Dosage schedules, medicine stock, health documents, appointments and family care often end up scattered across notes, alarms and different apps. **MediTrack** brings them together in one place.

It is built with a **Flutter** Android client and a **FastAPI** backend on **PostgreSQL**.

## ✨ Features

| Module | What it does |
| --- | --- |
| 🗓️ **Medications** | Add, update and manage medicines, dosage details and schedules |
| ⏰ **Reminders** | Scheduled notifications; record doses as Taken, Snoozed or Skipped |
| 📊 **Adherence** | Review medication activity and track progress |
| 📦 **Stock and refills** | Track stock, units per dose, refills and stock history |
| 👨‍👩‍👧 **Family and caregivers** | Family circles, members and care relationships with access boundaries |
| 🚨 **Emergency** | Emergency contacts and alert history; communication is user-initiated |
| 📁 **Health records** | Upload and preview supported documents held in protected server storage |
| 📝 **Prescription OCR** | Extract text from supported prescription images for manual verification |
| 🏥 **Appointments** | Organise healthcare appointments and related details |
| 🤖 **Medicine Intelligence** | Search RxNorm, DailyMed and openFDA, with optional consent-based AI explanations |
| 📶 **Limited offline support** | Queue supported dose actions offline, then sync them manually after reconnecting |

## 📱 Screenshots

<p align="center">
  <img src="screenshots/welcome.webp" width="220" alt="Welcome screen" />
  <img src="screenshots/dashboard.webp" width="220" alt="Dashboard" />
  <img src="screenshots/emergency.webp" width="220" alt="Emergency management" />
  <img src="screenshots/medicine-intelligence.webp" width="220" alt="Medicine Intelligence" />
</p>

## 📥 Install the App

Requires **Android 9 (Pie) or later**.

1. Open the [latest release](https://github.com/monishasundaram/MediTrack/releases/latest).
2. Download `MediTrack-v1.0.2.apk`.
3. Open the file on your device and allow installation from that source if asked.
4. Register or sign in.

To update, install the newer APK over the existing app. Avoid uninstalling first unless you have backed up any locally stored information you need.

## 🏗️ Architecture

```mermaid
flowchart TD
    A[Flutter Android app] --> B[Riverpod state management]
    B -->|HTTPS / REST| C[FastAPI backend]
    C --> D[(PostgreSQL)]
    C --> E[Private document storage]
    C --> F[RxNorm / DailyMed / openFDA]
    C -.->|with user consent| G[AI provider, optional]
```

The app handles the interface, navigation and local features. The backend handles authentication, validation, business logic and all calls to external services.

## 🛠️ Tech Stack

| Layer | Technologies |
| --- | --- |
| Mobile | Flutter, Dart |
| State and navigation | Riverpod, GoRouter |
| Networking | Dio, HTTP |
| On-device | SQLite, Flutter Secure Storage, Flutter Local Notifications |
| Backend | Python, FastAPI, Pydantic |
| Data | PostgreSQL, SQLAlchemy, Alembic |
| Document processing | Tesseract OCR, PyPDF |
| Medicine references | RxNorm, DailyMed, openFDA |
| Deployment | Render |

## 📂 Project Structure

```text
MediTrack/
├── android/              # Android configuration
├── assets/               # Images, icons and branding
├── lib/
│   ├── core/             # Shared functionality
│   └── features/         # Feature modules
├── backend/
│   ├── app/              # FastAPI application
│   ├── migrations/       # Alembic migrations
│   ├── tests/            # Backend tests
│   ├── requirements.txt
│   └── .env.example
├── screenshots/
├── test/                 # Flutter tests
├── pubspec.yaml
├── SETUP.md
└── RELEASE_READINESS.md
```

## 🚀 Local Development

Commands below are for **Windows PowerShell**.

### Prerequisites

- Flutter SDK matching the Dart constraint in `pubspec.yaml`
- Android Studio and Android SDK
- Python 3.12
- PostgreSQL
- Git

### 1. Clone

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

### 3. Configure `backend/.env`

Set the PostgreSQL connection, JWT secret and, where needed, email, medicine-reference and AI provider settings.

Generate a JWT secret:

```powershell
python -c "import secrets; print(secrets.token_urlsafe(64))"
```

> [!IMPORTANT]
> Never commit `.env` files, passwords, API keys, database credentials or signing keys.

### 4. Migrate and run

```powershell
alembic upgrade head
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Health check: `http://127.0.0.1:8000/health`

### 5. Run the app

Open a second terminal at the project root and use the command for your target.

```powershell
# Android emulator
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000

# Physical device
flutter run -d <ANDROID_DEVICE_ID> --dart-define=API_BASE_URL=http://<PC_WIFI_IPV4>:8000

# Production backend
flutter run --dart-define=API_BASE_URL=https://meditrack-api-7wys.onrender.com
```

### 6. Build a release APK

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://meditrack-api-7wys.onrender.com
```

Output: `build/app/outputs/flutter-apk/app-release.apk`

## 🧪 Testing

```powershell
# From the project root
flutter analyze
flutter test

# From backend/
python -m compileall app
pytest -q
```

## 🔐 Security and Privacy

- Bearer-token authentication on protected API operations
- Password hashing on the backend
- Authentication tokens kept in secure device storage
- Protected access to private health documents
- Access boundaries for family and caregiver features
- Explicit consent before any AI-assisted explanation
- Production secrets kept out of source control

AI explanation requests contain the medicine query and retrieved public reference excerpts. Personal medication lists, schedules and patient records are not included.

Protect your login credentials and avoid uploading unnecessary sensitive information.

## ⚕️ Medical Disclaimer

> [!WARNING]
> MediTrack is a medication organisation and health-information app. **It is not a substitute for professional medical advice, diagnosis or treatment.**

- Medicine Intelligence provides reference information only.
- The app does not prescribe medicines, diagnose conditions, calculate doses, recommend treatments or perform comprehensive drug-interaction checks.
- Medicine-reference coverage is primarily U.S.-based and does not establish Indian regulatory approval or availability.
- Missing reference information does not mean a medicine is risk-free.
- Prescription OCR may be inaccurate. Verify extracted information manually.
- AI-generated explanations may be incomplete or incorrect. Check them against reliable sources.

Always consult a qualified healthcare professional before making medical decisions.

## 🤝 Contributing

1. Fork the repository.
2. Create a feature branch.
3. Make your changes.
4. Run the Flutter and backend tests.
5. Open a pull request with a clear description.

Report bugs and request features through [GitHub Issues](https://github.com/monishasundaram/MediTrack/issues).

## 📄 License

No open-source license has been specified. Contact the repository owner before redistributing or reusing the source code.

---

<div align="center">

Built with Flutter and FastAPI

[Repository](https://github.com/monishasundaram/MediTrack) · [Latest release](https://github.com/monishasundaram/MediTrack/releases/latest) · [Backend API](https://meditrack-api-7wys.onrender.com)

</div>
