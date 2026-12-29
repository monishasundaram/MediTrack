# MediTrack 1.0.1 (not yet released)

## Changes
- Reset emails can be sent through Brevo's HTTPS API (Render free blocks SMTP).
- Medicine search: spelling suggestions, one retry on transient failures.
- AI explanation: dosage label text is no longer sent to the model.
- Edit profile, change password, sign out on all devices, Privacy and Security screens.
- Family: rename, delete and leave a circle; edit and remove dependents.
- SOS: call or text a chosen contact.
- Circular reveal transitions and light card polish.

## Deploy the backend BEFORE installing the new app
1. `alembic upgrade head` (adds `users.token_version`, migration 0011).
   The server refuses to start without it.
2. Set on Render: `EMAIL_BACKEND=brevo`, `BREVO_API_KEY`, `SMTP_FROM` (a sender
   verified in Brevo), `APP_ENV=production`,
   `RESET_LINK_BASE_URL=https://meditrack-api-7wys.onrender.com/reset-password`.
3. Check `MEDICINE_AI_BASE_URL`, `MEDICINE_AI_MODEL`, `MEDICINE_AI_API_KEY`.

## Build
    flutter pub get
    flutter analyze
    flutter test
    flutter build apk --release --split-per-abi --dart-define=API_BASE_URL=https://meditrack-api-7wys.onrender.com

## Known limitations
- No account deletion, data export, legal privacy policy or terms.
- No dark theme or language choice.
- The release build is still signed with the debug key.
