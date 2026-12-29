::: {align="center"}
# MediTrack 💊

### Your Health. Your Schedule. Your Care.

**A smarter way to organize medications, manage family care, and stay on
top of everyday healthcare routines.**

[![Download
APK](https://img.shields.io/badge/Download-Android%20App-2F4156?style=for-the-badge&logo=android&logoColor=white)](https://github.com/monishasundaram/MediTrack/releases/latest)

![Version](https://img.shields.io/badge/Version-1.0.2-2F4156?style=flat-square)
![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?style=flat-square&logo=android&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat-square&logo=fastapi&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?style=flat-square&logo=postgresql&logoColor=white)

[Features](#-features) · [Screenshots](#-application-preview) ·
[Architecture](#-system-architecture) · [Technology](#-technology-stack)
· [Installation](#-getting-started) · [Security](#-security--privacy)
:::

------------------------------------------------------------------------

## 📌 About the Project

Managing medications, remembering dosage schedules, monitoring medicine
supplies, and coordinating care for family members can become
challenging when information is scattered across different applications.

**MediTrack** is an Android medication management and family-care
application that brings these activities together in one place.

Developed using **Flutter and FastAPI**, the application provides tools
for organizing medicines, tracking dose activity, managing refills,
maintaining health documents, organizing appointments, and coordinating
family-care relationships.

MediTrack aims to make everyday healthcare organization more structured,
accessible, and convenient.

### 🎯 Project Objectives

-   Simplify medication and dosage management.
-   Help users maintain consistent medication routines.
-   Make medicine stock and refill information easier to monitor.
-   Support family members and caregivers through managed access.
-   Keep healthcare-related documents and appointments organized.
-   Provide access to public medicine-reference information.

## ✨ Features

  -----------------------------------------------------------------------
  Module                              Capabilities
  ----------------------------------- -----------------------------------
  💊 Medication Management            Add, update, and manage medicines,
                                      dosage information, and medication
                                      schedules.

  ⏰ Medication Reminders             Receive scheduled notifications and
                                      record doses as Taken, Snoozed, or
                                      Skipped.

  📊 Adherence Tracking               Review medication activity and
                                      monitor adherence progress.

  📦 Stock & Refill Management        Track available medicine stock,
                                      units per dose, refills, and stock
                                      history.

  👨‍👩‍👧 Family & Caregivers              Create and manage family circles,
                                      members, and care relationships
                                      with access boundaries.

  🚨 Emergency Management             Maintain emergency contacts and
                                      review alert history. Emergency
                                      communication is user-initiated.

  📁 Health Records                   Upload and preview supported
                                      documents using protected
                                      server-side storage.

  📝 Prescription OCR                 Extract text from supported
                                      prescription images for manual
                                      verification.

  🏥 Appointment Management           Organize healthcare appointments
                                      and related information.

  🤖 Medicine Intelligence            Search public medicine references
                                      using RxNorm, DailyMed, and
                                      openFDA, with optional
                                      consent-based AI explanations.

  📶 Limited Offline Support          Queue supported dose actions
                                      offline and manually synchronize
                                      them after reconnecting.
  -----------------------------------------------------------------------

## 📱 Application Preview

The following screenshots showcase the MediTrack Android application.

### Welcome & Dashboard

```{=html}
<p align="center">
```
`<img src="screenshots/welcome.webp" width="260" alt="MediTrack welcome screen"/>`{=html}
  
`<img src="screenshots/dashboard.webp" width="260" alt="MediTrack dashboard"/>`{=html}
```{=html}
</p>
```
### Emergency Assistance

```{=html}
<p align="center">
```
`<img src="screenshots/emergency.webp" width="260" alt="MediTrack emergency management"/>`{=html}
```{=html}
</p>
```
### Medicine Intelligence

```{=html}
<p align="center">
```
`<img src="screenshots/medicine-intelligence.webp" width="260" alt="MediTrack medicine intelligence"/>`{=html}
```{=html}
</p>
```
> Screenshots are stored in the repository's `screenshots/` directory.
> Replace the image filenames above if your actual screenshot filenames
> differ.

## 📥 Download the Application

::: {align="center"}
### MediTrack v1.0.2

[![Download
MediTrack](https://img.shields.io/badge/Download%20Latest%20APK-2F4156?style=for-the-badge&logo=android&logoColor=white)](https://github.com/monishasundaram/MediTrack/releases/latest)
:::

Download the universal Android APK from the [GitHub Releases
page](https://github.com/monishasundaram/MediTrack/releases/latest).

**APK filename:** `MediTrack-v1.0.2.apk`

**Minimum supported Android version:** Android 9 (Pie) or later.

### Installation Instructions

1.  Open the latest release page.
2.  Download `MediTrack-v1.0.2.apk`.
3.  Open the downloaded file on your Android device.
4.  Allow installation from the selected source if Android requests
    permission.
5.  Complete the installation.
6.  Register an account or sign in to start using MediTrack.

For updates, install the newer APK over the existing installation. Avoid
uninstalling the existing application unless you have backed up any
locally stored information you need.

## 🏗️ System Architecture

MediTrack follows a client-server architecture, separating the mobile
application, backend services, database, and external integrations.

``` mermaid
flowchart TD
    A[Flutter Android Application]
    B[Riverpod State Management]
    C[FastAPI REST API]
    D[(PostgreSQL Database)]
    E[Private Document Storage]
    F[Medicine Reference Services]
    G[Optional AI Provider]

    A --> B
    B -->|HTTPS / REST| C
    C --> D
    C --> E
    C --> F
    C --> G
```

### Architecture Components

  -----------------------------------------------------------------------
  Component                           Responsibility
  ----------------------------------- -----------------------------------
  Flutter Application                 Mobile interface, navigation, user
                                      interactions, and local
                                      functionality.

  Riverpod                            Application state management.

  FastAPI                             Backend APIs, authentication,
                                      validation, and business logic.

  PostgreSQL                          Persistent application data
                                      storage.

  Private Document Storage            Protected storage for supported
                                      health documents.

  Medicine Reference Services         Retrieval of public
                                      medicine-reference information.

  Optional AI Provider                Consent-based explanations using
                                      retrieved reference information.
  -----------------------------------------------------------------------

## 🛠️ Technology Stack

  Layer                 Technologies
  --------------------- -----------------------------
  Mobile Development    Flutter, Dart
  State Management      Riverpod
  Navigation            GoRouter
  API Communication     Dio, HTTP
  Local Database        SQLite
  Secure Storage        Flutter Secure Storage
  Notifications         Flutter Local Notifications
  Backend               Python, FastAPI
  Data Validation       Pydantic
  ORM                   SQLAlchemy
  Database Migrations   Alembic
  Database              PostgreSQL
  Document Processing   Tesseract OCR, PyPDF
  Medicine References   RxNorm, DailyMed, openFDA
  Deployment            Render
  Version Control       Git, GitHub

## 📂 Project Structure

``` text
MediTrack/
│
├── android/                     # Android configuration
│
├── assets/                      # Images, icons, and branding
│
├── lib/
│   ├── core/                    # Shared application functionality
│   └── features/                # Feature-based application modules
│
├── backend/
│   ├── app/                     # FastAPI application
│   ├── migrations/              # Alembic database migrations
│   ├── tests/                   # Backend test suite
│   ├── requirements.txt
│   └── .env.example
│
├── screenshots/                 # Application screenshots
│
├── test/                        # Flutter tests
│
├── pubspec.yaml
├── pubspec.lock
├── README.md
├── SETUP.md
└── RELEASE_READINESS.md
```

## 🚀 Getting Started

Follow these instructions to run MediTrack in a local development
environment.

### Prerequisites

Install the following:

-   Flutter SDK compatible with the Dart SDK constraint in
    `pubspec.yaml`
-   Android Studio and Android SDK
-   Python 3.12
-   PostgreSQL
-   Git

### 1. Clone the Repository

``` powershell
git clone https://github.com/monishasundaram/MediTrack.git
Set-Location MediTrack
```

Install Flutter dependencies:

``` powershell
flutter pub get
```

### 2. Set Up the Backend

Navigate to the backend directory:

``` powershell
Set-Location backend
```

Create a Python virtual environment:

``` powershell
py -3.12 -m venv .venv
```

Activate the environment:

``` powershell
.\.venv\Scripts\Activate.ps1
```

Install dependencies:

``` powershell
python -m pip install --upgrade pip
pip install -r requirements.txt
```

Create the environment configuration:

``` powershell
Copy-Item .env.example .env
```

### 3. Configure Environment Variables

Open `backend/.env` and configure the required values:

-   PostgreSQL database connection
-   JWT secret
-   Email configuration, where required
-   Optional medicine-reference provider settings
-   Optional AI provider settings

Generate a secure JWT secret:

``` powershell
python -c "import secrets; print(secrets.token_urlsafe(64))"
```

**Important:** Never commit `.env` files, passwords, API keys, database
credentials, or signing keys to version control.

### 4. Run Database Migrations

From the `backend/` directory:

``` powershell
alembic upgrade head
```

Start the backend server:

``` powershell
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Backend health check:

``` text
http://127.0.0.1:8000/health
```

### 5. Run the Flutter Application

Open another terminal at the project root.

**Android emulator:**

``` powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

**Physical Android device:**

Replace the placeholders with your Android device ID and computer's
Wi-Fi IPv4 address.

``` powershell
flutter run -d <ANDROID_DEVICE_ID> --dart-define=API_BASE_URL=http://<PC_WIFI_IPV4>:8000
```

**Production backend:**

``` powershell
flutter run --dart-define=API_BASE_URL=https://meditrack-api-7wys.onrender.com
```

### 6. Build the Release APK

From the project root:

``` powershell
flutter build apk --release --dart-define=API_BASE_URL=https://meditrack-api-7wys.onrender.com
```

The generated APK will be available at:

``` text
build/app/outputs/flutter-apk/app-release.apk
```

## 🧪 Testing

MediTrack includes Flutter and backend test suites.

### Flutter

Run static analysis:

``` powershell
flutter analyze
```

Run Flutter tests:

``` powershell
flutter test
```

### Backend

Run these commands from the `backend/` directory.

Validate Python source files:

``` powershell
python -m compileall app
```

Run backend tests:

``` powershell
pytest -q
```

## 🔐 Security & Privacy

Security and privacy are important considerations because MediTrack
works with personal and health-related information.

The application includes the following security measures:

-   Bearer-token authentication for protected API operations.
-   Backend password hashing.
-   Secure device storage for authentication tokens.
-   Protected access to private health documents.
-   Access boundaries for family and caregiver functionality.
-   Explicit user consent for AI-assisted explanations.
-   Separation of production secrets from source-controlled
    configuration.

AI explanation requests include the medicine query and retrieved public
reference excerpts. Personal medication lists, schedules, and patient
records are not included in those explanation requests.

Users should protect their login credentials and avoid uploading
unnecessary sensitive information.

## ⚕️ Medical Disclaimer

MediTrack is a medication organization and health-information
application.

**It is not a substitute for professional medical advice, diagnosis, or
treatment.**

Please consider the following limitations:

-   Medicine Intelligence provides reference information only.
-   The application does not prescribe medicines, diagnose medical
    conditions, calculate doses, recommend treatments, or perform
    comprehensive drug-interaction checks.
-   Medicine-reference coverage is primarily U.S.-based and does not
    establish Indian regulatory approval or availability.
-   Missing reference information does not mean a medicine is risk-free.
-   Prescription OCR may produce inaccurate results. Extracted
    information must be manually verified.
-   AI-generated explanations may be incomplete or incorrect. Verify
    information against reliable sources.

Always consult a qualified healthcare professional before making medical
decisions.

## 🤝 Contributing

Contributions, suggestions, and bug reports are welcome.

To contribute:

1.  Fork the repository.
2.  Create a feature branch.
3.  Implement your changes.
4.  Run the Flutter and backend tests.
5.  Submit a pull request with a clear description.

For bugs and feature requests, visit [GitHub
Issues](https://github.com/monishasundaram/MediTrack/issues).

## 📄 License

No open-source license has currently been specified for this repository.
Contact the repository owner before redistributing or reusing the source
code.

------------------------------------------------------------------------

::: {align="center"}
### MediTrack

**Your Health. Your Schedule. Your Care.**

Built with Flutter and FastAPI.

[GitHub Repository](https://github.com/monishasundaram/MediTrack) ·
[Download Latest
Release](https://github.com/monishasundaram/MediTrack/releases/latest) ·
[Backend API](https://meditrack-api-7wys.onrender.com)
:::
