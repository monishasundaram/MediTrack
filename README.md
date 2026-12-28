<div align="center">
 
# MediTrack 💊
 
**Your Health. Your Schedule. Your Care.**
 
A medication management and family care app for Android, built with Flutter and FastAPI.
 
[![Download APK](https://img.shields.io/badge/Download-Android%20App-2F4156?style=for-the-badge&logo=android&logoColor=white)](https://github.com/monishasundaram/MediTrack/releases/latest)
 
![Version](https://img.shields.io/badge/Version-1.0.0-2F4156?style=flat-square)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat-square&logo=fastapi&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?style=flat-square&logo=postgresql&logoColor=white)
 
[Features](#-features) · [Download](#-download) · [Architecture](#-architecture) · [Setup](#-getting-started) · [Security](#-security--privacy) · [Disclaimer](#-medical-disclaimer)
 
</div>
 
---
 
## 📌 Overview
 
Managing medicines for yourself or your family means tracking schedules, doses, stock, prescriptions and appointments. MediTrack keeps them in one app.
 
## ✨ Features
 
| Area | What you can do |
|---|---|
| 💊 **Medications** | Add medications, set dosages and schedules, view dose history |
| ⏰ **Reminders** | Get notifications, mark doses Taken, Snoozed or Skipped, track adherence |
| 📦 **Stock & Refills** | Track units and consumption, manage refills, view stock history |
| 👨‍👩‍👧 **Family** | Manage family members and care relationships, with access boundaries |
| 🚨 **Emergency** | Manage contacts, start emergency communication yourself, view alert history |
| 📁 **Health Records** | Upload and preview supported files in private server-side storage; extract text from supported prescription images for human review |
| 🏥 **Appointments** | Keep healthcare appointments organized |
| 🤖 **Medicine Intelligence** | Look up public reference data from RxNorm, DailyMed and openFDA, with optional, consent-based AI explanations |
| 📶 **Offline (limited)** | Queue supported dose actions offline, then sync them manually when back online |
 
## 📥 Download
 
| APK | For |
|---|---|
| [**ARM64** (recommended)](https://github.com/monishasundaram/MediTrack/releases/latest/download/MediTrack-arm64-v8a.apk) | Modern 64-bit Android phones |
| [ARM32](https://github.com/monishasundaram/MediTrack/releases/latest/download/MediTrack-armeabi-v7a.apk) | Older 32-bit ARM devices |
| [x86_64](https://github.com/monishasundaram/MediTrack/releases/latest/download/MediTrack-x86_64.apk) | x86_64 devices and emulators |
 
**Requires Android 9 (Pie) or later.** Download the APK, open it, allow installation from that source if asked, then register or sign in.
 
## 🏗️ Architecture
 
```mermaid
flowchart TD
    A[Flutter app] --> B[Riverpod state layer]
    B -->|HTTPS / REST| C[FastAPI backend]
    C --> D[(PostgreSQL)]
    C --> E[Private file storage]
    C --> F[RxNorm / DailyMed / openFDA]
```
 
## 🛠️ Tech Stack
 
| Layer | Technologies |
|---|---|
| Mobile | Flutter, Dart, Riverpod, GoRouter |
| Networking | Dio, HTTP |
| On-device | SQLite, Flutter Secure Storage, Flutter Local Notifications |
| Backend | Python, FastAPI, Pydantic, SQLAlchemy, Alembic |
| Database | PostgreSQL |
| Processing | Tesseract OCR, PyPDF |
| Deployment | Render |
 
## 📂 Project Structure
 
```text
MediTrack/
├── android/              # Android configuration
├── ios/                  # iOS configuration
├── lib/
│   ├── core/             # Shared functionality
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
 
These steps are for Windows (PowerShell). See [SETUP.md](SETUP.md) for the full guide.
 
**Prerequisites:** Flutter SDK (matching the project's Dart constraint), Android Studio and SDK, Python 3.12, PostgreSQL, Git.
 
### 1. Clone and set up Flutter
 
```bash
git clone https://github.com/monishasundaram/MediTrack.git
cd MediTrack
flutter pub get
```
 
### 2. Set up the backend
 
```powershell
cd backend
py -3.12 -m venv .venv
.venv\Scripts\activate
python -m pip install --upgrade pip
pip install -r requirements.txt
Copy-Item .env.example .env
```
 
### 3. Configure `backend/.env`
 
- PostgreSQL connection credentials
- JWT secret
- Email configuration
- Medicine-reference API settings (optional)
- AI provider settings (optional)
 
Generate a JWT secret:
 
```bash
python -c "import secrets; print(secrets.token_urlsafe(64))"
```
 
> Never commit `.env` files, credentials, API keys or signing keys.
 
### 4. Migrate and run
 
```bash
alembic upgrade head
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```
 
Health check: `http://127.0.0.1:8000/health`
 
### 5. Run the app
 
In a second terminal, from the project root, use the command for your target:
 
```bash
# Android emulator
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
 
# Physical device (your computer's Wi-Fi IPv4 address)
flutter run --dart-define=API_BASE_URL=http://YOUR_PC_IP:8000
 
# Deployed backend
flutter run --dart-define=API_BASE_URL=https://meditrack-api-7wys.onrender.com
```
 
## 🧪 Testing
 
```bash
# Flutter (project root)
flutter analyze
flutter test
 
# Backend (from backend/)
python -m compileall app
pytest -q
```
 
## 🔐 Security & Privacy
 
- Bearer-token authentication on protected API operations
- Password hashing on the backend and secure token storage on the device
- Private server-side document storage
- AI explanations require explicit consent. Requests include only the medicine query you enter and retrieved public reference excerpts.
- Patient records, prescriptions, medication lists, schedules and account details are **not** included in AI explanation requests.
 
Do not use production credentials in development environments or expose private configuration files.
 
## ⚕️ Medical Disclaimer
 
MediTrack is a medication organization and health-information app. **It is not a substitute for qualified medical advice, diagnosis or treatment.**
 
- Medicine Intelligence is reference information only. It does not prescribe, diagnose, check interactions, calculate doses or recommend treatment.
- Reference coverage is primarily U.S.-based and does not establish Indian regulatory approval or availability.
- Missing reference information does not mean a medicine has no risks.
- Prescription OCR may be inaccurate. Manually verify all extracted text.
- AI explanations may be incomplete or incorrect. Check them against the cited sources.
 
Always consult a qualified healthcare professional for medical decisions.
 
## 🌱 Roadmap
 
- Broader medicine-reference coverage
- Better accessibility and usability
- Stronger family-care workflows
- Health analytics
- Improved notifications and sync
 
## 🤝 Contributing
 
Fork the repo, create a feature branch, make your changes, run the Flutter and backend tests, and open a pull request with a clear description. Report bugs and feature requests in [Issues](https://github.com/monishasundaram/MediTrack/issues).
 
## 📄 License
 
No open-source license has been specified. Contact the repository owner before redistributing or reusing the source code.
 
---
 
<div align="center">
 
[Repository](https://github.com/monishasundaram/MediTrack) · [Latest Release](https://github.com/monishasundaram/MediTrack/releases/latest) · [Backend API](https://meditrack-api-7wys.onrender.com)
 
</div>
 