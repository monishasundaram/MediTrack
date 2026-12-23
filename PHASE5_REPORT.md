# Phase 5: Medicine Refill Management

## Status
| Part | State |
|---|---|
| Backend and migration | Tested here: 231 pytest passed (183 existing + 48 new) on PostgreSQL |
| Flutter | **Not compiled or run** (no Flutter SDK in the build environment). Run the commands below |
| Alerts on the phone, Android build | Not verified |

## Apply and verify (PowerShell)
    cd D:\Tasks\meditrack
    git -c core.autocrlf=false apply --check --ignore-whitespace "$env:USERPROFILE\Downloads\meditrack_phase5.patch"
    git -c core.autocrlf=false apply --ignore-whitespace "$env:USERPROFILE\Downloads\meditrack_phase5.patch"

Back up the database first (the migration changes column types), then:

    cd backend
    .venv\Scripts\Activate.ps1
    alembic upgrade head          # 0005 -> 0006
    pytest -q                     # expect 231 passed
    cd ..
    flutter pub get               # no new packages
    flutter analyze
    flutter test
    flutter run -d ZA222T8Z4D

Restart the backend after the migration.

## Decisions
- **One stock service** (`backend/app/stock_service.py`). Dose actions, edits and refills all go through it, lock the medicine row first, and write a history row in the same transaction.
- **Units per dose is your own entry** (default 1). The dosage text ("500 mg") is never parsed.
- **Each dose remembers what it used**, so Undo returns exactly that. This also fixes an old bug: taking a dose at 0 stock and undoing it created 1 unit.
- **Bottles** are never reduced automatically and get no run-out date.
- **Run-out date** is the first day a saved dose time could not be covered, assuming every dose is taken. No date for paused or ended medicines, or when stock outlasts the course.
- **"Nearly finished"** means it runs out within 3 days.
- **Refill alerts** need a time chosen under Update stock (none is assumed). One phone alert per low-stock episode, sent through the existing reminder scheduler.
- **Refill edit/delete** is refused if the stock would become negative.
- **Total purchased** = opening stock + recorded refills. Manual corrections do not count.

## API (all require sign-in; other users' data returns 404)
| Method | Route | Purpose |
|---|---|---|
| GET | /api/stock?low_only= | Overview, low-stock list, nearest run-out |
| GET, PATCH | /api/stock/{id} | Details; correct quantity and settings |
| GET | /api/stock/{id}/history | Every stock change |
| GET, POST | /api/stock/{id}/refills | Refill history; add |
| PATCH, DELETE | /api/stock/{id}/refills/{refill_id} | Edit, delete |
| POST | /api/stock/alerts/sync | Schedule and return pending refill alerts |

Existing medicine and dashboard responses gained fields. `stock_quantity` can now be a decimal.

## Migration 0006
Stock columns become `numeric(10,2)`; adds unit, units per dose and alert fields to `medications`, `deducted` to `dose_logs`, and the `refills` and `stock_transactions` tables. Existing stock becomes the opening balance. Units follow the form (tablets, capsules, ml, units), so check them. Downgrading rounds decimals down.

## Flutter
New, in `lib/features/stock/`: Stock overview (with low-stock section), Stock details, Update stock, Add/Edit refill, Refill history. Entry points: the box icon on Medicines, "Stock & refills" on a medicine, and "Manage stock" on the dashboard. The add/edit medicine form has the unit and units per dose. New tests: `test/stock_test.dart`.

## Check on the phone
1. Add a medicine with stock 4, take a dose: stock shows 3. Undo: 4.
2. Stock & refills > Update stock: choose an alert time a few minutes ahead, leave the app, wait for the notification, tap it.
3. Add a refill, then delete it from Refill history.

## Known limits
- A refill alert is scheduled only when the app syncs, so a medicine that becomes low on another device alerts after you next open this one.
- Alerts are not scheduled while notification permission is denied.
- The history screen shows the latest 200 changes.
