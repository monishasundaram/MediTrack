"""Phase 3 backend tests: scheduling, upcoming doses, snooze, history,
adherence history, (de)activation and isolation. Everything runs against real
PostgreSQL with a frozen clock (the app takes "now" from the caller's clock)."""
import threading
import uuid
from datetime import date, datetime, time, timedelta, timezone

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text

from app.clock import ClientClock, get_client_clock
from app.health_logic import period_of
from app.main import app
from app.models import DoseLog, DoseSnooze

MEDS = "/api/medications"
NOW = datetime(2026, 12, 18, 12, 0)  # a Friday, noon (caller's wall clock)


@pytest.fixture
def at():
    def _set(now: datetime, offset: int = 0):
        app.dependency_overrides[get_client_clock] = lambda: ClientClock(
            now=now, utc_offset=offset
        )

    _set(NOW)
    yield _set
    app.dependency_overrides.pop(get_client_clock, None)


def inst(value: str) -> datetime:
    """Parse an API timestamp into an aware instant, so tests do not depend on
    the time zone the database session happens to use."""
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def utc(*args) -> datetime:
    return datetime(*args, tzinfo=timezone.utc)


def make_user(client) -> dict:
    email = f"user{uuid.uuid4().hex[:8]}@example.com"
    r = client.post(
        "/api/auth/register",
        json={"full_name": "Test User", "email": email, "phone": "9876543210",
              "password": "Str0ngPassw0rd"},
    )
    assert r.status_code == 201, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def add_med(client, h, name="Metformin", times=("08:00",), dosage="500 mg", **extra) -> dict:
    body = {"name": name, "dosage": dosage, "times": list(times),
            "stock_quantity": 30, **extra}
    r = client.post(MEDS, json=body, headers=h)
    assert r.status_code == 201, r.text
    return r.json()


def sched_id(med: dict, hhmm: str) -> str:
    return next(s["id"] for s in med["schedules"] if s["time_of_day"] == hhmm)


@pytest.fixture
def user(client):
    return make_user(client)


# ------------------------------------------------------------ scheduling
@pytest.mark.parametrize(
    "t,expected",
    [("04:59", "night"), ("05:00", "morning"), ("11:59", "morning"),
     ("12:00", "afternoon"), ("16:59", "afternoon"), ("17:00", "evening"),
     ("20:59", "evening"), ("21:00", "night"), ("00:00", "night")],
)
def test_period_boundaries(t, expected):
    h, m = t.split(":")
    assert period_of(time(int(h), int(m))) == expected


def test_multiple_daily_times_generate_one_dose_each_exactly_as_saved(client, user, at):
    add_med(client, user, "Amoxicillin", ("07:30", "13:00", "19:45", "22:00"),
            dosage="250 mg after food")
    r = client.get(f"{MEDS}/today", headers=user).json()
    assert [(d["time"], d["period"]) for d in r["items"]] == [
        ("07:30", "morning"), ("13:00", "afternoon"),
        ("19:45", "evening"), ("22:00", "night"),
    ]
    assert {d["dosage"] for d in r["items"]} == {"250 mg after food"}  # never modified
    assert all(d["scheduled_date"] == "2026-12-18" for d in r["items"])


def test_expired_future_and_inactive_medicines_are_not_scheduled(client, user, at):
    add_med(client, user, "Ended", ("09:00",), start_date="2026-12-01", end_date="2026-12-17")
    add_med(client, user, "Future", ("09:00",), start_date="2026-12-19")
    add_med(client, user, "Active", ("09:00",), start_date="2026-12-10")
    names = [d["medication_name"] for d in client.get(f"{MEDS}/today", headers=user).json()["items"]]
    assert names == ["Active"]


def test_end_date_stops_upcoming_doses_after_it(client, user, at):
    add_med(client, user, "Course", ("09:00",), start_date="2026-12-18", end_date="2026-12-19")
    r = client.get(f"{MEDS}/doses/upcoming?hours=96", headers=user).json()
    assert [d["scheduled_date"] for d in r["items"]] == ["2026-12-19"]  # 18th 09:00 already passed


def test_deactivate_and_activate(client, user, at, db):
    med = add_med(client, user, "Pausable", ("20:00",))
    assert client.get(f"{MEDS}/today", headers=user).json()["adherence"]["total"] == 1

    r = client.post(f"{MEDS}/{med['id']}/deactivate", headers=user)
    assert r.status_code == 200 and r.json()["is_active"] is False
    assert client.get(f"{MEDS}/today", headers=user).json()["items"] == []
    assert client.get(f"{MEDS}/doses/upcoming", headers=user).json()["items"] == []
    assert client.get(MEDS, headers=user).json()["count"] == 0
    assert client.get(f"{MEDS}?include_inactive=true", headers=user).json()["count"] == 1
    assert client.get(f"{MEDS}/{med['id']}", headers=user).status_code == 404
    assert client.get(f"{MEDS}/{med['id']}?include_inactive=true", headers=user).status_code == 200
    assert client.put(f"{MEDS}/doses/{sched_id(med, '20:00')}", headers=user,
                      json={"status": "taken"}).status_code == 404

    r = client.post(f"{MEDS}/{med['id']}/activate", headers=user)
    assert r.json()["is_active"] is True
    assert client.get(f"{MEDS}/today", headers=user).json()["adherence"]["total"] == 1


# -------------------------------------------------------------- upcoming
def test_upcoming_is_sorted_future_only_and_respects_the_window(client, user, at):
    add_med(client, user, "A", ("08:00", "14:00", "21:00"))
    r = client.get(f"{MEDS}/doses/upcoming?hours=24", headers=user).json()
    assert [(d["scheduled_date"], d["time"]) for d in r["items"]] == [
        ("2026-12-18", "14:00"), ("2026-12-18", "21:00"), ("2026-12-19", "08:00"),
    ]
    r = client.get(f"{MEDS}/doses/upcoming?hours=3", headers=user).json()
    assert [d["time"] for d in r["items"]] == ["14:00"] and r["count"] == 1


def test_taken_and_skipped_doses_leave_the_upcoming_list(client, user, at):
    med = add_med(client, user, "B", ("14:00", "21:00"))
    client.put(f"{MEDS}/doses/{sched_id(med, '14:00')}", headers=user, json={"status": "taken"})
    client.put(f"{MEDS}/doses/{sched_id(med, '21:00')}", headers=user, json={"status": "skipped"})
    times = [(d["scheduled_date"], d["time"]) for d in
             client.get(f"{MEDS}/doses/upcoming?hours=30", headers=user).json()["items"]]
    assert times == [("2026-12-19", "14:00")]  # tomorrow's doses are still pending


def test_timezone_offset_decides_what_today_is(client, user):
    # 23:30 on the 18th in India (UTC+5:30) is 18:00 UTC on the same day.
    app.dependency_overrides[get_client_clock] = lambda: ClientClock(
        now=datetime(2026, 12, 18, 23, 30), utc_offset=330)
    try:
        add_med(client, user, "Late", ("23:45", "00:15"))
        r = client.get(f"{MEDS}/doses/upcoming?hours=2", headers=user).json()
        assert [(d["scheduled_date"], d["time"]) for d in r["items"]] == [
            ("2026-12-18", "23:45"), ("2026-12-19", "00:15")]
    finally:
        app.dependency_overrides.pop(get_client_clock, None)


# ------------------------------------------------------------ dose actions
def test_taken_records_one_row_with_timestamp_and_changes_in_place(client, user, at, db):
    med = add_med(client, user, "C", ("11:00",))
    sid = sched_id(med, "11:00")
    r = client.put(f"{MEDS}/doses/{sid}", headers=user, json={"status": "taken"})
    assert r.status_code == 200 and r.json()["status"] == "taken"
    first = r.json()["recorded_at"]
    assert first is not None

    client.put(f"{MEDS}/doses/{sid}", headers=user, json={"status": "taken"})  # repeat
    assert db.query(DoseLog).count() == 1
    assert db.query(DoseLog).one().recorded_at == inst(first)  # unchanged by a repeat

    r = client.put(f"{MEDS}/doses/{sid}", headers=user, json={"status": "skipped"})
    assert r.json()["status"] == "skipped" and inst(r.json()["recorded_at"]) >= inst(first)
    assert db.query(DoseLog).count() == 1

    client.put(f"{MEDS}/doses/{sid}", headers=user, json={"status": "pending"})
    assert db.query(DoseLog).count() == 0


def test_dashboard_numbers_follow_every_action(client, user, at):
    med = add_med(client, user, "D", ("09:00", "13:00", "20:00"))
    s = lambda t: sched_id(med, t)  # noqa: E731
    def adh():
        return client.get("/api/dashboard/summary", headers=user).json()["adherence"]
    a = adh()  # 09:00 is 3h past -> missed; 13:00 and 20:00 pending
    assert (a["total"], a["taken"], a["missed"], a["pending"]) == (3, 0, 1, 2)
    client.put(f"{MEDS}/doses/{s('13:00')}", headers=user, json={"status": "taken"})
    client.put(f"{MEDS}/doses/{s('09:00')}", headers=user, json={"status": "taken"})
    a = adh()
    assert (a["taken"], a["missed"], a["pending"], a["percent"]) == (2, 0, 1, 67)
    client.put(f"{MEDS}/doses/{s('20:00')}", headers=user, json={"status": "skipped"})
    assert adh()["skipped"] == 1


def test_parallel_requests_never_create_duplicate_records_or_double_stock_use(client, user, at, db):
    med = add_med(client, user, "E", ("11:00",), stock_quantity=10)
    sid = sched_id(med, "11:00")
    statuses, barrier = [], threading.Barrier(8)

    def hit():
        with TestClient(app) as c:
            barrier.wait()
            statuses.append(c.put(f"{MEDS}/doses/{sid}", headers=user,
                                  json={"status": "taken"}).status_code)
    threads = [threading.Thread(target=hit) for _ in range(8)]
    [t.start() for t in threads]
    [t.join() for t in threads]
    assert statuses == [200] * 8
    assert db.query(DoseLog).count() == 1
    assert client.get(f"{MEDS}/{med['id']}", headers=user).json()["stock_quantity"] == 9


# ---------------------------------------------------------------- snooze
def test_snooze_stores_a_reminder_time_not_a_dose_record(client, user, at, db):
    med = add_med(client, user, "F", ("11:30",))
    sid = sched_id(med, "11:30")
    r = client.post(f"{MEDS}/doses/{sid}/snooze", headers=user, json={"minutes": 15})
    assert r.status_code == 200, r.text
    b = r.json()
    assert b["snooze_count"] == 1 and b["status"] == "pending"
    assert inst(b["snoozed_until"]) == utc(2026, 12, 18, 12, 15)
    assert db.query(DoseLog).count() == 0 and db.query(DoseSnooze).count() == 1

    r = client.post(f"{MEDS}/doses/{sid}/snooze", headers=user, json={"minutes": 10})
    assert r.json()["snooze_count"] == 2 and inst(r.json()["snoozed_until"]) == utc(2026, 12, 18, 12, 10)
    assert db.query(DoseSnooze).count() == 1 and db.query(DoseLog).count() == 0

    today = client.get(f"{MEDS}/today", headers=user).json()["items"][0]
    assert today["snooze_count"] == 2 and inst(today["snoozed_until"]) == utc(2026, 12, 18, 12, 10)


def test_snooze_uses_the_callers_utc_offset(client, user, at):
    at(datetime(2026, 12, 18, 12, 0), offset=330)  # 12:00 IST = 06:30 UTC
    med = add_med(client, user, "G", ("11:30",))
    r = client.post(f"{MEDS}/doses/{sched_id(med, '11:30')}/snooze", headers=user, json={"minutes": 15})
    assert inst(r.json()["snoozed_until"]) == utc(2026, 12, 18, 6, 45)


def test_snoozed_dose_stays_pending_past_the_normal_window_then_becomes_missed(client, user, at):
    med = add_med(client, user, "H", ("11:00",))  # normal missed time is 12:00
    sid = sched_id(med, "11:00")
    at(datetime(2026, 12, 18, 11, 50))
    client.post(f"{MEDS}/doses/{sid}/snooze", headers=user, json={"minutes": 30})  # until 12:20
    at(datetime(2026, 12, 18, 12, 10))
    assert client.get(f"{MEDS}/today", headers=user).json()["items"][0]["status"] == "pending"
    at(datetime(2026, 12, 18, 12, 25))
    assert client.get(f"{MEDS}/today", headers=user).json()["items"][0]["status"] == "missed"


def test_snoozed_dose_appears_in_upcoming_at_its_new_time(client, user, at):
    med = add_med(client, user, "I", ("11:50",))
    client.post(f"{MEDS}/doses/{sched_id(med, '11:50')}/snooze", headers=user, json={"minutes": 30})
    items = client.get(f"{MEDS}/doses/upcoming?hours=2", headers=user).json()["items"]
    assert len(items) == 1 and inst(items[0]["snoozed_until"]) == utc(2026, 12, 18, 12, 30)


def test_taking_a_snoozed_dose_works_and_adds_no_second_record(client, user, at, db):
    med = add_med(client, user, "J", ("11:30",))
    sid = sched_id(med, "11:30")
    client.post(f"{MEDS}/doses/{sid}/snooze", headers=user, json={"minutes": 5})
    r = client.put(f"{MEDS}/doses/{sid}", headers=user, json={"status": "taken"})
    assert r.json()["status"] == "taken"
    assert db.query(DoseLog).count() == 1


def test_cannot_snooze_recorded_missed_or_out_of_day_doses(client, user, at):
    med = add_med(client, user, "K", ("09:00", "11:30", "23:50"))
    snooze = lambda t, m=10: client.post(  # noqa: E731
        f"{MEDS}/doses/{sched_id(med, t)}/snooze", headers=user, json={"minutes": m})
    assert snooze("09:00").json()["detail"] == "dose_missed"
    client.put(f"{MEDS}/doses/{sched_id(med, '11:30')}", headers=user, json={"status": "taken"})
    assert snooze("11:30").json()["detail"] == "dose_already_recorded"
    at(datetime(2026, 12, 18, 23, 45))
    r = snooze("23:50", 30)
    assert r.status_code == 422 and r.json()["detail"] == "snooze_too_late"


@pytest.mark.parametrize("minutes", [0, -5, 121, "ten"])
def test_snooze_rejects_invalid_minutes(client, user, at, minutes):
    med = add_med(client, user, "L", ("11:30",))
    r = client.post(f"{MEDS}/doses/{sched_id(med, '11:30')}/snooze", headers=user,
                    json={"minutes": minutes})
    assert r.status_code == 422


# --------------------------------------------------------------- history
def _log(db, user_id, schedule_id, day: date, status: str):
    db.add(DoseLog(user_id=user_id, schedule_id=schedule_id, scheduled_date=day, status=status))
    db.commit()


def _me(client, h):
    return uuid.UUID(client.get("/api/auth/me", headers=h).json()["id"])


def test_history_lists_taken_skipped_and_missed_newest_first(client, user, at, db):
    med = add_med(client, user, "M", ("08:00", "20:00"), start_date="2026-12-15")
    uid, s8 = _me(client, user), uuid.UUID(sched_id(med, "08:00"))
    _log(db, uid, s8, date(2026, 12, 16), "taken")
    _log(db, uid, s8, date(2026, 12, 17), "skipped")
    r = client.get(f"{MEDS}/doses/history", headers=user).json()
    got = [(d["scheduled_date"], d["time"], d["status"]) for d in r["items"]]
    assert got == [
        ("2026-12-18", "08:00", "missed"),       # today, 4h past, nothing recorded
        ("2026-12-17", "20:00", "missed"),
        ("2026-12-17", "08:00", "skipped"),
        ("2026-12-16", "20:00", "missed"),
        ("2026-12-16", "08:00", "taken"),
        ("2026-12-15", "20:00", "missed"),
        ("2026-12-15", "08:00", "missed"),
    ]                                              # 20:00 today is still pending -> not history
    assert r["adherence"] == {"total": 7, "taken": 1, "skipped": 1, "missed": 5,
                              "pending": 0, "percent": 14}
    assert all(d["recorded_at"] for d in r["items"] if d["status"] in ("taken", "skipped"))


def test_history_filters_and_validation(client, user, at, db):
    a = add_med(client, user, "A", ("08:00",), start_date="2026-12-17")
    b = add_med(client, user, "B", ("08:00",), start_date="2026-12-17")
    only_a = client.get(f"{MEDS}/doses/history?medication_id={a['id']}", headers=user).json()
    assert {d["medication_name"] for d in only_a["items"]} == {"A"}
    one_day = client.get(f"{MEDS}/doses/history?start=2026-12-17&end=2026-12-17", headers=user).json()
    assert {d["scheduled_date"] for d in one_day["items"]} == {"2026-12-17"} and one_day["count"] == 2
    assert client.get(f"{MEDS}/doses/history?start=2026-12-10&end=2026-12-01", headers=user).status_code == 422
    assert client.get(f"{MEDS}/doses/history?start=2026-01-01&end=2026-12-18", headers=user).status_code == 422
    future = client.get(f"{MEDS}/doses/history?start=2026-12-19&end=2026-12-25", headers=user).json()
    assert future["items"] == []


def test_deleted_and_deactivated_medicines_in_history(client, user, at, db):
    med = add_med(client, user, "N", ("08:00",), start_date="2026-12-17")
    uid, sid = _me(client, user), uuid.UUID(sched_id(med, "08:00"))
    _log(db, uid, sid, date(2026, 12, 17), "taken")
    client.post(f"{MEDS}/{med['id']}/deactivate", headers=user)
    items = client.get(f"{MEDS}/doses/history", headers=user).json()["items"]
    assert [(d["scheduled_date"], d["status"]) for d in items] == [("2026-12-17", "taken")]
    client.post(f"{MEDS}/{med['id']}/activate", headers=user)
    client.delete(f"{MEDS}/{med['id']}", headers=user)
    assert client.get(f"{MEDS}/doses/history", headers=user).json()["items"] == []
    assert db.query(DoseLog).count() == 0 and db.query(DoseSnooze).count() == 0


def test_adherence_history_per_day_and_overall(client, user, at, db):
    med = add_med(client, user, "O", ("08:00", "20:00"), start_date="2026-12-15")
    uid, s8 = _me(client, user), uuid.UUID(sched_id(med, "08:00"))
    s20 = uuid.UUID(sched_id(med, "20:00"))
    _log(db, uid, s8, date(2026, 12, 16), "taken")
    _log(db, uid, s20, date(2026, 12, 16), "taken")
    _log(db, uid, s8, date(2026, 12, 17), "taken")
    r = client.get(f"{MEDS}/adherence?days=4", headers=user).json()
    assert (r["start"], r["end"], r["days"]) == ("2026-12-15", "2026-12-18", 4)
    by = {d["date"]: d for d in r["items"]}
    assert (by["2026-12-15"]["total"], by["2026-12-15"]["missed"], by["2026-12-15"]["percent"]) == (2, 2, 0)
    assert (by["2026-12-16"]["taken"], by["2026-12-16"]["percent"]) == (2, 100)
    assert (by["2026-12-17"]["taken"], by["2026-12-17"]["missed"], by["2026-12-17"]["percent"]) == (1, 1, 50)
    assert (by["2026-12-18"]["total"], by["2026-12-18"]["missed"], by["2026-12-18"]["pending"]) == (1, 1, 0)
    assert r["summary"] == {"total": 7, "taken": 3, "skipped": 0, "missed": 4, "pending": 0, "percent": 43}


def test_adherence_for_a_new_user_is_all_zero_not_misleading(client, user, at):
    r = client.get(f"{MEDS}/adherence?days=7", headers=user).json()
    assert r["summary"]["total"] == 0 and r["summary"]["percent"] == 0
    assert len(r["items"]) == 7 and all(d["total"] == 0 for d in r["items"])
    assert client.get(f"{MEDS}/adherence?days=0", headers=user).status_code == 422
    assert client.get(f"{MEDS}/adherence?days=93", headers=user).status_code == 422


# ------------------------------------------------------------- isolation
def test_other_users_cannot_see_or_touch_these_records(client, user, at, db):
    med = add_med(client, user, "Private", ("14:00",), start_date="2026-12-10")
    sid = sched_id(med, "14:00")
    client.put(f"{MEDS}/doses/{sid}", headers=user, json={"status": "taken"})
    other = make_user(client)
    for path in (f"{MEDS}/today", f"{MEDS}/doses/upcoming?hours=48",
                 f"{MEDS}/doses/history", f"{MEDS}/adherence"):
        body = client.get(path, headers=other).json()
        assert "Private" not in str(body), path
    assert client.get(f"{MEDS}/doses/history?medication_id={med['id']}", headers=other).json()["items"] == []
    assert client.post(f"{MEDS}/doses/{sid}/snooze", headers=other, json={"minutes": 5}).status_code == 404
    assert client.put(f"{MEDS}/doses/{sid}", headers=other, json={"status": "skipped"}).status_code == 404
    assert client.post(f"{MEDS}/{med['id']}/deactivate", headers=other).status_code == 404
    assert client.post(f"{MEDS}/{med['id']}/activate", headers=other).status_code == 404
    assert client.get(f"{MEDS}/{med['id']}?include_inactive=true", headers=other).status_code == 404
    assert client.get(f"{MEDS}?include_inactive=true", headers=other).json()["count"] == 0
    still = client.get(f"{MEDS}/today", headers=user).json()["items"][0]
    assert still["status"] == "taken"


@pytest.mark.parametrize("method,path,body", [
    ("get", f"{MEDS}/doses/upcoming", None),
    ("get", f"{MEDS}/doses/history", None),
    ("get", f"{MEDS}/adherence", None),
    ("post", f"{MEDS}/doses/{uuid.uuid4()}/snooze", {"minutes": 5}),
    ("post", f"{MEDS}/{uuid.uuid4()}/deactivate", None),
    ("post", f"{MEDS}/{uuid.uuid4()}/activate", None),
])
def test_new_endpoints_require_authentication(client, method, path, body):
    r = getattr(client, method)(path, **({"json": body} if body else {}))
    assert r.status_code == 401
