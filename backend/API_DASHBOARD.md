# Dashboard API (all endpoints need `Authorization: Bearer <token>`)

Every row is tied to the signed-in user (`user_id` filter on every query).
Another user's id answers **404**, never 403, so ids cannot be probed.
Date-dependent endpoints accept `?utc_offset=<minutes east of UTC>` (the app sends it).

| Method | Path | Purpose |
|---|---|---|
| GET | /api/users/me | profile of the signed-in user |
| GET | /api/dashboard/summary | everything for Home in ONE call |
| GET | /api/medications | active medicines `{items, count}` |
| POST | /api/medications | create (name, dosage, form, times[], stock_quantity, low_stock_threshold, instructions?, end_date?) |
| GET / PATCH / DELETE | /api/medications/{id} | details / update stock / delete |
| GET | /api/medications/today | today's doses + adherence |
| PUT | /api/medications/doses/{schedule_id} | body `{status: taken|skipped|pending}` (pending = undo) |
| GET | /api/appointments/upcoming | future appointments, soonest first |
| POST | /api/appointments | create (title, starts_at WITH time zone, doctor_name?, location?, notes?) |
| GET / DELETE | /api/appointments/{id} | details / delete |
| GET | /api/notifications | `{items, count, unread_count}` |
| POST | /api/notifications/{id}/read, /api/notifications/read-all | mark read |

Rules
* Dose status: taken / skipped are stored; otherwise `pending`, or `missed`
  once 60 minutes past the scheduled time.
* Taking a dose uses 1 unit of stock (undo returns it). Skipping does not.
* A low-stock notification is created once per episode (stock <= threshold)
  and re-armed after stock goes back above the threshold.
* New tables are created automatically at startup (`create_all`); existing
  users/tokens are untouched. Replace with Alembic before production.
