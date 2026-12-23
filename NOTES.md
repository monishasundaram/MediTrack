# MediTrack Phase 2 – Medication management (install & verify)

Copy everything in this zip over your project (all files are new or full
replacements): lib\  test\  backend\

## 1. Backend (PowerShell) – order matters
cd D:\Tasks\meditrack\backend
.venv\Scripts\Activate.ps1
# stop uvicorn first (Ctrl+C in its window)
python -m pip install -r requirements-dev.txt      # adds alembic
alembic upgrade head                                # adds updated_at + CHECK constraints, creates alembic_version
python -m pytest                                    # expect 121 passed
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

* `alembic upgrade head` is safe on your existing database: it skips tables that
  already exist and keeps all rows. Check:
    psql -U meditrack -d meditrack -c "SELECT * FROM alembic_version;"      -> 0003
    psql -U meditrack -d meditrack -c "\d medications"                       -> updated_at + 3 ck_ constraints
* From now on the API refuses to start if the schema is behind the code and tells
  you to run `alembic upgrade head`. (Set REQUIRE_MIGRATIONS=false only for debugging.)
* Future schema changes:  alembic revision -m "describe change"  (then edit, then upgrade).

## 2. Flutter
cd D:\Tasks\meditrack
flutter pub get
flutter analyze
flutter test

## 3. Phone check
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8000 tcp:8000
flutter run -d ZA222T8Z4D --dart-define=API_BASE_URL=http://127.0.0.1:8000

[ ] Medicines tab -> Add medicine -> pick a time (Add time -> OK) -> Save -> appears in the list
[ ] Home tab shows it under "Today's schedule" (no manual refresh needed)
[ ] Open it -> Edit (pencil) -> change dosage + times -> Save -> details & Home update
[ ] Edit -> clear Instructions -> Save -> instructions row disappears
[ ] Update stock to 3 -> "Low stock" card on Home + notification
[ ] Delete -> confirm -> gone from list and from Home
[ ] Turn off Wi-Fi/USB reverse -> Save shows the "Unable to connect" banner, form stays
[ ] Second account sees none of the first account's medicines
