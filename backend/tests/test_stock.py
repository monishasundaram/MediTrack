"""Phase 5: stock, automatic deduction, refills, history, estimates, alerts."""
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime

import pytest

from tests.helpers import freeze_clock, med_payload, register, unfreeze_clock

NOW = datetime(2026, 12, 10, 7, 0)  # before both default dose times


@pytest.fixture(autouse=True)
def _clock():
    freeze_clock(NOW)
    yield
    unfreeze_clock()


def make(client, h, **over) -> dict:
    over.setdefault("start_date", "2026-12-01")
    r = client.post("/api/medications", json=med_payload(**over), headers=h)
    assert r.status_code == 201, r.text
    return r.json()


def detail(client, h, med) -> dict:
    r = client.get(f"/api/stock/{med['id']}", headers=h)
    assert r.status_code == 200, r.text
    return r.json()


def history(client, h, med) -> list:
    return client.get(f"/api/stock/{med['id']}/history", headers=h).json()["items"]


def dose(client, h, med, status, index=0):
    sid = med["schedules"][index]["id"]
    r = client.put(f"/api/medications/doses/{sid}", json={"status": status}, headers=h)
    assert r.status_code == 200, r.text


def refill(client, h, med, quantity, **extra):
    return client.post(
        f"/api/stock/{med['id']}/refills", json={"quantity": quantity, **extra}, headers=h
    )


def alerts(client, h) -> list:
    r = client.post("/api/stock/alerts/sync", headers=h)
    assert r.status_code == 200, r.text
    return r.json()["items"]


# ---------------- initial stock and manual updates ----------------
def test_initial_stock_is_recorded(client):
    h = register(client)
    med = make(client, h)
    d = detail(client, h, med)
    assert (d["stock_quantity"], d["total_purchased"], d["stock_unit"]) == (30, 30, "tablets")
    assert d["daily_consumption"] == 2 and d["refill_count"] == 0
    assert d["last_updated_at"] is not None
    assert [(t["kind"], t["change"], t["balance_after"]) for t in history(client, h, med)] == [
        ("opening", 30, 30)
    ]


@pytest.mark.parametrize("form,unit", [("syrup", "ml"), ("capsule", "capsules"),
                                       ("injection", "units")])
def test_unit_follows_the_form_unless_chosen(client, form, unit):
    h = register(client)
    assert make(client, h, form=form)["stock_unit"] == unit
    assert make(client, h, name="B", form=form, stock_unit="bottles")["stock_unit"] == "bottles"


def test_manual_update_is_logged_with_a_note(client):
    h = register(client)
    med = make(client, h)
    r = client.patch(f"/api/stock/{med['id']}",
                     json={"stock_quantity": 22.5, "note": "counted"}, headers=h)
    assert r.status_code == 200, r.text
    assert r.json()["stock_quantity"] == 22.5
    assert r.json()["total_purchased"] == 30  # a correction is not a purchase
    latest = history(client, h, med)[0]
    assert (latest["kind"], latest["change"], latest["note"]) == ("correction", -7.5, "counted")


def test_saving_the_same_quantity_adds_no_history(client):
    h = register(client)
    med = make(client, h)
    client.patch(f"/api/stock/{med['id']}", json={"stock_quantity": 30}, headers=h)
    client.patch(f"/api/medications/{med['id']}", json={"stock_quantity": 30}, headers=h)
    assert len(history(client, h, med)) == 1


@pytest.mark.parametrize("body", [
    {}, {"note": "only a note"}, {"stock_quantity": -1}, {"stock_quantity": 100001},
    {"stock_quantity": 1.234}, {"stock_quantity": "abc"}, {"stock_quantity": None},
    {"units_per_dose": 0}, {"low_stock_threshold": -2}, {"stock_unit": "boxes"},
])
def test_invalid_stock_updates_are_rejected(client, body):
    h = register(client)
    med = make(client, h)
    r = client.patch(f"/api/stock/{med['id']}", json=body, headers=h)
    assert r.status_code == 422, r.text
    assert r.json()["detail"] == "validation_error"
    assert detail(client, h, med)["stock_quantity"] == 30


# ---------------- automatic deduction ----------------
def test_taken_uses_units_per_dose_once_and_undo_returns_it(client):
    h = register(client)
    med = make(client, h, units_per_dose=2.5)
    dose(client, h, med, "taken")
    dose(client, h, med, "taken")  # duplicate request
    assert detail(client, h, med)["stock_quantity"] == 27.5
    dose(client, h, med, "pending")
    dose(client, h, med, "pending")
    assert detail(client, h, med)["stock_quantity"] == 30
    assert [t["kind"] for t in history(client, h, med)] == ["dose_reversal", "dose", "opening"]


def test_skip_and_snooze_use_no_stock(client):
    h = register(client)
    med = make(client, h)
    sid = med["schedules"][0]["id"]
    r = client.post(f"/api/medications/doses/{sid}/snooze", json={"minutes": 10}, headers=h)
    assert r.status_code == 200, r.text
    dose(client, h, med, "skipped")
    assert detail(client, h, med)["stock_quantity"] == 30
    assert len(history(client, h, med)) == 1


def test_changing_taken_to_skipped_returns_the_stock(client):
    h = register(client)
    med = make(client, h)
    dose(client, h, med, "taken")
    dose(client, h, med, "skipped")
    assert detail(client, h, med)["stock_quantity"] == 30


def test_undo_never_creates_stock_that_did_not_exist(client):
    h = register(client)
    med = make(client, h, stock_quantity=0)
    dose(client, h, med, "taken")
    dose(client, h, med, "pending")
    assert detail(client, h, med)["stock_quantity"] == 0

    half = make(client, h, name="Half", stock_quantity=0.5)
    dose(client, h, half, "taken")
    assert detail(client, h, half)["stock_quantity"] == 0
    dose(client, h, half, "pending")
    assert detail(client, h, half)["stock_quantity"] == 0.5


def test_undo_after_units_per_dose_changed_returns_what_was_used(client):
    h = register(client)
    med = make(client, h)
    dose(client, h, med, "taken")
    client.patch(f"/api/stock/{med['id']}", json={"units_per_dose": 3}, headers=h)
    dose(client, h, med, "pending")
    assert detail(client, h, med)["stock_quantity"] == 30


def test_concurrent_taken_requests_deduct_once(client):
    h = register(client)
    med = make(client, h)
    sid = med["schedules"][0]["id"]
    with ThreadPoolExecutor(max_workers=4) as pool:
        codes = list(pool.map(
            lambda _: client.put(f"/api/medications/doses/{sid}",
                                 json={"status": "taken"}, headers=h).status_code,
            range(4)))
    assert codes == [200] * 4
    assert detail(client, h, med)["stock_quantity"] == 29


def test_bottles_are_never_deducted_automatically(client):
    h = register(client)
    med = make(client, h, form="syrup", stock_unit="bottles", stock_quantity=2,
               low_stock_threshold=1)
    dose(client, h, med, "taken")
    d = detail(client, h, med)
    assert d["stock_quantity"] == 2 and d["deducts_automatically"] is False
    assert d["estimate_status"] == "not_tracked" and d["run_out_date"] is None


# ---------------- low stock and estimates ----------------
def test_low_stock_statuses_and_list(client):
    h = register(client)
    make(client, h, name="Plenty", stock_quantity=100)
    make(client, h, name="Low", stock_quantity=12, low_stock_threshold=12)
    make(client, h, name="Soon", stock_quantity=4, low_stock_threshold=5)
    make(client, h, name="Gone", stock_quantity=0)
    body = client.get("/api/stock", headers=h).json()
    assert {i["name"]: i["status"] for i in body["items"]} == {
        "Plenty": "ok", "Low": "low", "Soon": "nearly_finished", "Gone": "out"}
    assert body["low_count"] == 3
    assert body["nearest_run_out"]["name"] == "Gone"
    low = client.get("/api/stock?low_only=true", headers=h).json()
    assert [i["name"] for i in low["items"]] == ["Gone", "Low", "Soon"]


@pytest.mark.parametrize("stock,upd,expected", [
    (0, 1, "2026-12-10"),    # nothing for today
    (1, 1, "2026-12-10"),    # only the morning dose
    (2, 1, "2026-12-11"),    # exactly today
    (30, 1, "2026-12-25"),   # 15 whole days
    (30, 2, "2026-12-17"),   # two units per dose
    (1.5, 0.5, "2026-12-11"),
])
def test_run_out_date_counts_saved_dose_times(client, stock, upd, expected):
    h = register(client)
    med = make(client, h, stock_quantity=stock, units_per_dose=upd)
    d = detail(client, h, med)
    assert d["run_out_date"] == expected, d
    assert d["estimate_status"] == "ok"


def test_run_out_date_does_not_count_doses_already_recorded(client):
    h = register(client)
    med = make(client, h, stock_quantity=4)
    assert detail(client, h, med)["run_out_date"] == "2026-12-12"
    dose(client, h, med, "taken")  # stock 3, one dose left today
    assert detail(client, h, med)["run_out_date"] == "2026-12-12"


def test_no_misleading_estimate(client):
    h = register(client)
    course = make(client, h, name="Course", end_date="2026-12-12")
    d = detail(client, h, course)
    assert (d["estimate_status"], d["run_out_date"]) == ("covers_course", None)

    ended = make(client, h, name="Ended", end_date="2026-12-05")
    assert detail(client, h, ended)["estimate_status"] == "ended"

    paused = make(client, h, name="Paused")
    client.post(f"/api/medications/{paused['id']}/deactivate", headers=h)
    d = detail(client, h, paused)  # still manageable while paused
    assert (d["estimate_status"], d["run_out_date"]) == ("paused", None)

    later = make(client, h, name="Later", start_date="2026-12-20", stock_quantity=2)
    assert detail(client, h, later)["run_out_date"] == "2026-12-21"


# ---------------- refills ----------------
def test_refill_create_edit_delete_keeps_stock_and_history_accurate(client):
    h = register(client)
    med = make(client, h, stock_quantity=10)
    r = refill(client, h, med, 20, notes="  City   pharmacy ", refill_date="2026-12-09")
    assert r.status_code == 201, r.text
    rid = r.json()["id"]
    assert r.json()["notes"] == "City pharmacy"
    d = detail(client, h, med)
    assert (d["stock_quantity"], d["total_purchased"], d["refill_count"]) == (30, 30, 1)

    url = f"/api/stock/{med['id']}/refills/{rid}"
    r = client.patch(url, json={"quantity": 25}, headers=h)
    assert r.status_code == 200 and r.json()["quantity"] == 25, r.text
    assert detail(client, h, med)["stock_quantity"] == 35
    client.patch(url, json={"notes": None}, headers=h)  # no stock change
    assert client.delete(url, headers=h).status_code == 204
    d = detail(client, h, med)
    assert (d["stock_quantity"], d["total_purchased"], d["refill_count"]) == (10, 10, 0)

    rows = history(client, h, med)
    assert [(t["kind"], t["change"], t["balance_after"]) for t in rows] == [
        ("refill_delete", -25, 10),
        ("refill_edit", 5, 35),
        ("refill", 20, 30),
        ("opening", 10, 10),
    ]


def test_used_refill_cannot_be_removed_below_zero(client):
    h = register(client)
    med = make(client, h, stock_quantity=0)
    rid = refill(client, h, med, 5).json()["id"]
    dose(client, h, med, "taken")
    url = f"/api/stock/{med['id']}/refills/{rid}"
    for r in (client.delete(url, headers=h),
              client.patch(url, json={"quantity": 0.5}, headers=h)):
        assert r.status_code == 409 and r.json()["detail"] == "refill_in_use", r.text
    assert detail(client, h, med)["stock_quantity"] == 4
    listed = client.get(f"/api/stock/{med['id']}/refills", headers=h).json()
    assert listed["items"][0]["quantity"] == 5


@pytest.mark.parametrize("body", [
    {}, {"quantity": 0}, {"quantity": -3}, {"quantity": 1.005},
    {"quantity": 5, "refill_date": "2026-12-11"},  # future
])
def test_invalid_refills_are_rejected(client, body):
    h = register(client)
    med = make(client, h)
    r = client.post(f"/api/stock/{med['id']}/refills", json=body, headers=h)
    assert r.status_code == 422, r.text
    assert detail(client, h, med)["stock_quantity"] == 30


def test_refill_cannot_exceed_the_stock_limit(client):
    h = register(client)
    med = make(client, h, stock_quantity=99999)
    r = refill(client, h, med, 5)
    assert r.status_code == 409 and r.json()["detail"] == "stock_limit"
    assert client.get(f"/api/stock/{med['id']}/refills", headers=h).json()["count"] == 0


# ---------------- alerts and notifications ----------------
def test_refill_alert_is_scheduled_once_per_low_episode(client):
    h = register(client)
    med = make(client, h, stock_quantity=4, refill_reminder_time="09:00")
    first = alerts(client, h)
    assert [a["alert_at"] for a in first] == ["2026-12-10T09:00:00Z"]
    assert alerts(client, h) == first  # same instant, not a second alert

    freeze_clock(datetime(2026, 12, 11, 8, 0))  # it has fired
    assert alerts(client, h) == []

    refill(client, h, med, 30)  # no longer low
    assert alerts(client, h) == []
    client.patch(f"/api/stock/{med['id']}", json={"stock_quantity": 3}, headers=h)
    assert [a["alert_at"] for a in alerts(client, h)] == ["2026-12-11T09:00:00Z"]


def test_refill_alert_preferences(client):
    h = register(client)
    med = make(client, h, stock_quantity=4)
    assert alerts(client, h) == []  # no time chosen, so no phone alert
    url = f"/api/stock/{med['id']}"
    client.patch(url, json={"refill_reminder_time": "06:00"}, headers=h)
    assert alerts(client, h)[0]["alert_at"] == "2026-12-11T06:00:00Z"  # already past today
    client.patch(url, json={"refill_reminder_time": "18:30"}, headers=h)
    assert alerts(client, h)[0]["alert_at"] == "2026-12-10T18:30:00Z"  # rescheduled
    client.patch(url, json={"refill_reminder_enabled": False}, headers=h)
    assert alerts(client, h) == []
    client.patch(url, json={"refill_reminder_enabled": True}, headers=h)
    assert len(alerts(client, h)) == 1
    client.post(f"/api/medications/{med['id']}/deactivate", headers=h)
    assert alerts(client, h) == []


def test_low_stock_notification_is_not_repeated(client):
    h = register(client)
    med = make(client, h, stock_quantity=6)
    dose(client, h, med, "taken", 0)
    dose(client, h, med, "taken", 1)
    client.patch(f"/api/stock/{med['id']}", json={"stock_quantity": 2}, headers=h)
    notes = client.get("/api/notifications", headers=h).json()["items"]
    assert [n["body"] for n in notes] == ["Only 5 tablets left. Time to refill."]


# ---------------- ownership, auth, errors ----------------
def test_users_cannot_reach_each_others_stock(client):
    a = register(client)
    b = register(client, email="ben@example.com", name="Ben")
    med = make(client, a, stock_quantity=4, refill_reminder_time="09:00")
    rid = refill(client, a, med, 1).json()["id"]
    own = make(client, b, name="Bens")
    base = f"/api/stock/{med['id']}"
    for method, url, body in [
        ("get", base, None),
        ("patch", base, {"stock_quantity": 0}),
        ("get", f"{base}/history", None),
        ("get", f"{base}/refills", None),
        ("post", f"{base}/refills", {"quantity": 1}),
        ("patch", f"{base}/refills/{rid}", {"quantity": 2}),
        ("delete", f"{base}/refills/{rid}", None),
        # another user's refill id under the caller's own medicine
        ("delete", f"/api/stock/{own['id']}/refills/{rid}", None),
    ]:
        kwargs = {"headers": b} | ({"json": body} if body else {})
        r = getattr(client, method)(url, **kwargs)
        assert r.status_code == 404 and r.json()["detail"] == "not_found", (method, url)
    assert [i["name"] for i in client.get("/api/stock", headers=b).json()["items"]] == ["Bens"]
    assert alerts(client, b) == []
    assert detail(client, a, med)["stock_quantity"] == 5


def test_stock_routes_require_authentication(client):
    for method, url in [("get", "/api/stock"), ("post", "/api/stock/alerts/sync")]:
        assert getattr(client, method)(url).status_code == 401


def test_deleting_a_medicine_removes_its_stock_records(client, db):
    from app.models import Refill, StockTransaction

    h = register(client)
    med = make(client, h)
    refill(client, h, med, 3)
    assert client.delete(f"/api/medications/{med['id']}", headers=h).status_code == 204
    assert db.query(Refill).count() == 0 and db.query(StockTransaction).count() == 0


# ---------------- dashboard ----------------
def test_dashboard_reports_real_stock_data(client):
    h = register(client)
    empty = client.get("/api/dashboard/summary", headers=h).json()
    assert empty["low_stock"] == [] and empty["nearest_run_out"] is None
    make(client, h, name="Plenty", stock_quantity=100)
    make(client, h, name="Low", stock_quantity=4)
    body = client.get("/api/dashboard/summary", headers=h).json()
    assert [(i["name"], i["stock_unit"], i["run_out_date"]) for i in body["low_stock"]] == [
        ("Low", "tablets", "2026-12-12")]
    assert body["nearest_run_out"]["name"] == "Low"
    assert body["nearest_run_out"]["run_out_date"] == "2026-12-12"
