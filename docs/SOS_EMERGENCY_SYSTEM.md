# SOS Emergency System

## Features
Dashboard SOS entry, emergency screen (call 112, call primary contact, SMS alert,
location share), contact management (from SOS, Profile and Settings), alert history.

## Architecture
- Flutter: `lib/features/emergency/` (domain, data, providers, screens, widget),
  using the existing `ProtectedApi`, Riverpod and go_router.
- Numbers and timeouts: `lib/core/constants/emergency_config.dart`.
- Backend: `app/routers/emergency.py`, `app/schemas_emergency.py`, migration `0010`.
- The server never calls or texts anyone.

## API (bearer token required)
| Method | Path |
|---|---|
| GET, POST | `/api/emergency/contacts` |
| PUT, DELETE | `/api/emergency/contacts/{contact_id}` |
| GET (`limit`, `offset`), POST | `/api/emergency/alerts` |
| GET | `/api/emergency/alerts/{alert_id}` |

Limits: 10 contacts per user, 60 history records per hour. The limit affects
history only, never calling or SMS. A POSTed alert with a repeated `id` is stored once.

## Database
- `emergency_contacts`: id, user_id, contact_name, phone_number, phone_key,
  relationship, is_primary, is_active (receives alerts), created_at, updated_at.
  Unique (user_id, phone_key); one primary per user. phone_key is the last 10 digits.
- `emergency_alerts`: id, user_id, alert_type, message, latitude, longitude,
  location_timestamp, status, failure_reason, recipients (JSON), created_at.

## Behaviour
- **Call:** confirmation, then the dialer opens (`tel:`). The user presses call.
- **SMS:** message and recipients are shown, then the SMS app opens (`sms:`).
  The user presses send. No SMS permission. Delivery is never claimed.
- **Location:** read once, only after tapping alert or share. 12 s limit; a last
  known position under 1 hour old is used and labelled. Can be skipped.
- **Status:** the app records `sms_composer_opened`, `call_dialer_opened`,
  `cancelled` or `failed`. The API also accepts `prepared` and `user_confirmed`.
- **Offline:** contacts are cached in secure storage. History waits on the phone
  (up to 20 records) and uploads at the next action or history visit.

## Permissions
`ACCESS_COARSE_LOCATION` and `ACCESS_FINE_LOCATION` only. `<queries>` covers
dialer and SMS apps. No background location, call or SMS permission.

## Security and privacy
Every query filters on the signed-in user. Contact numbers, coordinates and
messages are not logged by the new code. The phone cache is keyed by account and
cleared on logout.

## Testing
`cd backend; pytest` and, from the project root, `flutter analyze; flutter test`.

## Known limitations
- SOS needs a signed-in session. An expired token signs the user out, and SOS is
  then unavailable until they sign in again.
- The cache fills when SOS or the contacts screen is opened with a connection.
- Multiple-recipient SMS handling differs between SMS apps; test on the device.
- No signal means no SMS, even though the SMS app opens.
- The app has no dark theme yet. The SOS screens follow the active color scheme,
  but shared widgets and the dashboard use fixed light colors.
