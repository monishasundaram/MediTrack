# MediTrack Phase 8 — Offline Sync Foundation

## Implemented in this patch

- Adds migration `0009` with account-scoped idempotency receipts for offline operations.
- Adds authenticated `POST /api/sync/push` accepting batches of up to 50 dose-status operations.
- Supports only `taken` and `skipped` dose actions. Snooze, medication edits, appointment edits, and family-record mutations are deliberately not accepted offline.
- Reuses the existing medication dose handler, preserving its ownership checks and stock deduction/return logic.
- Uses a client-generated UUID per operation and a canonical payload hash. Reusing an operation UUID with a different payload returns a conflict.
- Persists processing/applied/rejected receipts so retries can distinguish completed operations from unresolved ones.
- Tokens are not stored by this feature. Authentication remains the existing bearer-token dependency.

## Important limitations

This is a backend sync foundation, **not a complete offline-first release**. This patch does not add a Flutter SQLite cache/queue, automatic connectivity-triggered sync, a sync-status screen, pull/cursor synchronization, or account-switch cache cleanup. The app's existing online dose buttons are unchanged. The backend currently accepts only today's dose actions because it delegates to the existing current-day dose handler.

A receipt left in `processing` after an unexpected interruption is returned as retry/in-progress; automatic recovery of these receipts is not implemented.

## Apply and verify

```powershell
Set-Location "D:\Tasks\meditrack"
git apply --check "$env:USERPROFILE\Downloads\meditrack_phase8.patch"
git apply "$env:USERPROFILE\Downloads\meditrack_phase8.patch"
```

```powershell
Set-Location "D:\Tasks\meditrack\backend"
.\.venv\Scripts\Activate.ps1
alembic upgrade head
alembic current
pytest -q
```

```powershell
Set-Location "D:\Tasks\meditrack"
flutter pub get
flutter analyze
flutter test
```

Expected Alembic head: `0009`. Run the migration only after taking a database backup.
