# Flutter integration (Dio)

New files only. Nothing of yours is overwritten. Copy `lib/` into your project, then:

    flutter pub add dio

## 1. Endpoints
Base URL is now the server root, and paths include `/api`:
`--dart-define=API_BASE_URL=http://10.0.2.2:8000` -> `/api/auth/login`, `/api/auth/register`, `/api/auth/me`.
Your Step 2 constants were `/auth/...` on the old `http` client; change them or stop using that client for auth.

## 2. Wire into RemoteAuthRepository (the only file that needs real edits)
```dart
// login
final session = await ref.read(authApiProvider).login(email: email, password: password);
await ref.read(tokenStorageProvider).saveAccessToken(session.accessToken);
// register: same, with authApiProvider.register(fullName:, email:, phone:, password:)
// startup session check: authApiProvider.me(); on ApiFailure.isSessionInvalid -> tokenStorage.clear()
// logout: tokenStorage.clear()
```
Catch `ApiFailure` and show `failure.message`; use `failure.fieldErrors['email']` for the "already registered" field message.
If you already store the session token in secure storage (Step 1), reuse that class instead of `TokenStorage`.

## 3. Navigation
Step 2 sends a new user to `/profile-setup`. This task asked for the Dashboard after registration:
change that redirect in `app_router.dart` if you want Dashboard directly.
