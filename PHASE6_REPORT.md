# Phase 6: Appointment Management

## Status
**Phase 6 is not complete yet.** It is complete once the Flutter checks and the Android test below pass.

| Part | State |
|---|---|
| Backend and migration 0007 | Tested here: 267 pytest passed (231 existing + 36 new) on PostgreSQL |
| Flutter code and tests | Written, **not compiled or run** (no Flutter SDK here). Only imports and bracket balance were checked |
| Android reminders on a phone | Not verified |

## Apply and verify (PowerShell)
Phase 5 must already be applied.

    cd D:\Tasks\meditrack
    git -c core.autocrlf=false apply --check --ignore-whitespace "$env:USERPROFILE\Downloads\meditrack_phase6.patch"
    git -c core.autocrlf=false apply --ignore-whitespace "$env:USERPROFILE\Downloads\meditrack_phase6.patch"

Back up the database, then:

    cd backend
    .venv\Scripts\Activate.ps1
    alembic upgrade head          # 0006 -> 0007
    pytest -q                     # expect 267 passed
    cd ..
    flutter pub get               # no new packages
    flutter analyze
    flutter test
    flutter run -d ZA222T8Z4D

Restart the backend after the migration. Update backend and app together: the old app cannot create appointments against the new API.

## 1. Files created
- `backend/app/appointment_service.py`, `backend/app/schemas_appointments.py`
- `backend/migrations/versions/0007_appointment_management.py`
- `backend/tests/test_appointments.py`
- `lib/features/appointments/presentation/screens/appointment_browser_screen.dart`
- `lib/features/appointments/presentation/screens/appointment_form_screen.dart`
- `lib/features/appointments/presentation/widgets/appointment_filter_sheet.dart`
- `test/appointments_test.dart`
- `PHASE6_REPORT.md`

## 2. Files modified
- Backend: `models.py`, `schemas_health.py`, `routers/appointments.py`, `routers/dashboard.py`
- Backend tests: `helpers.py`, `test_dashboard.py`, `test_user_isolation.py`, `test_appointments_notifications.py`, `test_migrations.py`
- App: appointments domain, repository, provider, list tab, details screen, tile; dashboard summary, provider, screen, section; reminder plan, coordinator, scheduler, host; router, strings, API error messages, API client
- App tests: `fakes.dart`, `phase3_test.dart`, `stock_test.dart`
- Removed: `add_appointment_screen.dart` (replaced by the form screen)

Some older backend tests changed because new appointments now need more fields and a future date.

## 3. Database migration 0007 (after 0006)
- Adds `speciality`, `reason`, `appointment_type`, `contact_number`, `status`, `remind_24h`, `remind_1h`, `remind_30m`, `updated_at`
- Check constraints on status and type; index on (user_id, status, starts_at)
- Existing rows are kept: status `scheduled`, type `other`, no reminders, `updated_at` = `created_at`
- Date and time are stored together in the existing `starts_at` column (UTC)
- No earlier migration was edited. Downgrade drops the new columns and their data

## 4. API endpoints (sign-in required; other users' records return 404)
| Method | Path |
|---|---|
| POST | `/api/appointments` |
| GET | `/api/appointments` |
| GET | `/api/appointments/upcoming` |
| GET | `/api/appointments/history` |
| GET | `/api/appointments/specialities` |
| GET | `/api/appointments/{id}` |
| PATCH | `/api/appointments/{id}` |
| PATCH | `/api/appointments/{id}/status` |
| DELETE | `/api/appointments/{id}` |

List filters: `status`, `doctor`, `speciality`, `type`, `date`, `date_from`, `date_to`, `limit` (1-50), `offset`.

Rules: new or rescheduled visits must be in the future; a visit can be completed only on or after its day; an identical scheduled visit is refused.

## 5. Flutter screens
Appointment dashboard (the Appointments tab), list, add, edit, details, history. The home dashboard now shows the upcoming count, doctor, hospital and status.

## 6. Notifications
- Uses the existing coordinator and scheduler; no second service. Visits have their own Android channel so they can be muted separately
- 24 h, 1 h and 30 min before, chosen per appointment (24 h and 1 h preselected)
- One stable id per appointment and offset, so editing replaces the alarm
- Cancel, complete and delete remove the alarms; past times are never scheduled
- Tapping a reminder opens the appointment
- A source that fails to load keeps its existing alarms. This also fixes a Phase 5 bug where a failed refill fetch cancelled pending refill alerts
- Restart and timezone handling come from the existing Phase 3 setup

## 7. Backend test results
`267 passed, 1 warning` (a Starlette deprecation notice). Includes the upgrade of an existing 0006 database and a model-versus-migration comparison.

## 8. Flutter test and analysis results
None. Please run `flutter analyze` and `flutter test` and send the full output.

## 9. Known limitations
- Alarms cover the next 50 upcoming visits, within the app's overall alarm limit
- Changes made on another device reach the phone's alarms only when the app next syncs
- The doctor search term is part of the URL, so it appears in server access logs
- With exact alarms not allowed, Android may deliver reminders late

## 10. Manual Android test
1. Add a visit 2 days ahead with all three reminders. Allow notifications when asked.
2. Check it on the home dashboard and the Appointments tab.
3. Add a visit 35 minutes ahead with only "30 minutes before". The reminder should arrive in about 5 minutes; tap it.
4. Add another the same way, reboot the phone, and confirm the reminder still arrives.
5. Edit a visit's time, then check the reminder follows the new time.
6. Cancel one and delete another, each with a reminder pending. Neither should fire.
7. Try saving with empty fields and with a past time.
8. Wait until a visit's day, then mark it completed.
9. In History, try Upcoming, Completed, Cancelled, doctor search and filters.
10. Turn off the network and open the list: an error with "Try again" should show.
