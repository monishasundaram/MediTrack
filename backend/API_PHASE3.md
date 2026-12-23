# Phase 3 API additions (all require `Authorization: Bearer <token>`; send `?utc_offset=<minutes east of UTC>`)

| Method | Path | Purpose |
|---|---|---|
| GET  | /api/medications/today | (existing) now also returns `scheduled_date`, `period`, `snoozed_until`, `snooze_count` per dose |
| GET  | /api/medications/doses/upcoming?hours=24 | pending doses whose reminder time is still ahead (max 336 h) |
| GET  | /api/medications/doses/history?start=&end=&medication_id= | taken / skipped / missed doses, newest first (default last 7 days, max 92) |
| GET  | /api/medications/adherence?days=7 | per-day and overall adherence (pending doses are not counted) |
| PUT  | /api/medications/doses/{schedule_id} | (existing) `{"status": "taken"|"skipped"|"pending"}`; `recorded_at` = time of the latest action |
| POST | /api/medications/doses/{schedule_id}/snooze | `{"minutes": 1-120}` -> `{snoozed_until (UTC), snooze_count, status:"pending"}`; never creates a dose record |
| POST | /api/medications/{id}/deactivate , /activate | stop / resume scheduling; history is kept |
| GET  | /api/medications?include_inactive=true , /{id}?include_inactive=true | also return inactive medicines |

Errors keep the usual shape `{"detail": "<code>", "message": "...", "fields": {...}}`.
New codes: `dose_already_recorded` (409), `dose_missed` (409), `not_scheduled_today` (409), `snooze_too_late` (422).

Rules: a dose is `pending` until 60 minutes after its time, then `missed`; a snooze extends that until the snooze ends.
Periods: morning 05:00-11:59, afternoon 12:00-16:59, evening 17:00-20:59, night 21:00-04:59 (display grouping only).
This API only records what the user did. It never suggests taking, repeating or doubling a dose.
