# MediTrack Phase 8 — Flutter offline dose queue integration

## Added in this patch
- SQLite-backed durable queue for offline dose-status operations.
- Account partitioning using the authenticated server user ID stored in secure storage; access/refresh tokens are never written to SQLite.
- Offline fallback for Taken and Skipped only. Snooze, Undo, medication edits, and other record changes remain online-only.
- Manual push sync through the existing authenticated `/api/sync/push` endpoint, with idempotency UUIDs.
- Offline Sync screen linked from Profile, showing pending/rejected counts and manual sync/retry.

## Important limitations
- This is the first Flutter integration slice, not full offline-first mode. Medication/schedule/dashboard caches, pull sync, connectivity-triggered background sync, and OS background tasks are not included.
- Dose lists are not optimistically rewritten from SQLite; the queued action is confirmed with a local snackbar and becomes authoritative on successful server sync.
- A server-rejected operation is retained in SQLite and requires user review before retry. The current screen offers an explicit retry action but does not yet show per-operation clinical details.
- A user must have signed in online at least once so the stable account ID is cached securely.

## Apply and verify
Run `flutter pub get`, `flutter analyze`, and `flutter test`. Test on Android with network disabled: mark a due dose Taken or Skipped, confirm the offline message, reconnect, open Profile → Offline sync → Sync now, and confirm pending count returns to zero.
