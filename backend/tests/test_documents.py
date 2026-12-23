"""Uploads, file checks, metadata, filtering, deletion and owner isolation."""
import uuid

import pytest

from app.main import app
from app.storage import LocalDocumentStorage, get_storage
from app.upload_checks import safe_file_name
from tests.helpers import med_payload, register

DOCS = "/api/documents"
PDF = b"%PDF-1.4\n%test\n%%EOF"
JPG = b"\xff\xd8\xff\xe0" + b"0" * 20
PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 20


@pytest.fixture
def store(tmp_path):
    storage = LocalDocumentStorage(tmp_path / "private")
    app.dependency_overrides[get_storage] = lambda: storage
    yield storage
    app.dependency_overrides.pop(get_storage, None)


@pytest.fixture
def user(client):
    return register(client)


@pytest.fixture
def other(client):
    return register(client, "ravi@example.com", "Ravi K")


def files(store):
    return [p for p in store.root.rglob("*") if p.is_file()] if store.root.exists() else []


def upload(client, auth, name="rx.pdf", data=PDF, **fields):
    form = {"title": "My prescription", "category": "prescription", **fields}
    return client.post(DOCS, headers=auth, data=form,
                       files={"file": (name, data, "application/octet-stream")})


@pytest.mark.parametrize("name,data,mime", [
    ("a.pdf", PDF, "application/pdf"), ("a.JPG", JPG, "image/jpeg"),
    ("a.jpeg", JPG, "image/jpeg"), ("a.png", PNG, "image/png"),
])
def test_upload_and_download_each_type(client, user, store, name, data, mime):
    r = upload(client, user, name, data)
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["content_type"] == mime and body["file_size"] == len(data)
    assert "storage_key" not in body
    got = client.get(f"{DOCS}/{body['id']}/file", headers=user)
    assert got.status_code == 200 and got.content == data
    assert got.headers["content-type"] == mime
    assert got.headers["cache-control"] == "private, no-store"
    assert got.headers["x-content-type-options"] == "nosniff"
    assert got.headers["content-disposition"].startswith("inline")
    saved = client.get(f"{DOCS}/{body['id']}/file?download=true", headers=user)
    assert saved.headers["content-disposition"].startswith("attachment")


@pytest.mark.parametrize("name,data,status,code", [
    ("a.exe", PDF, 415, "unsupported_file_type"),
    ("noextension", PDF, 415, "unsupported_file_type"),
    ("fake.pdf", b"MZ\x90\x00 program", 415, "file_content_mismatch"),
    ("fake.png", JPG, 415, "file_content_mismatch"),
    ("empty.pdf", b"", 422, "empty_file"),
])
def test_invalid_files_are_rejected_and_nothing_is_stored(
        client, user, store, name, data, status, code):
    r = upload(client, user, name, data)
    assert (r.status_code, r.json()["detail"]) == (status, code), r.text
    assert files(store) == []
    assert client.get(DOCS, headers=user).json()["count"] == 0


def test_size_limit(client, user, store):
    limit = 10 * 1024 * 1024
    ok = upload(client, user, data=PDF + b"0" * (limit - len(PDF)))
    assert ok.status_code == 201, ok.text
    one_over = upload(client, user, data=PDF + b"0" * (limit - len(PDF) + 1))
    huge = upload(client, user, data=PDF + b"0" * (limit + 200_000))  # stopped early
    for r in (one_over, huge):
        assert (r.status_code, r.json()["detail"]) == (413, "file_too_large")
    assert len(files(store)) == 1


@pytest.mark.parametrize("fields", [
    {"title": "   "}, {"category": "selfie"}, {"title": "x" * 121},
])
def test_invalid_metadata(client, user, store, fields):
    assert upload(client, user, **fields).status_code == 422
    assert files(store) == []


def test_path_traversal_is_not_possible(client, user, store):
    r = upload(client, user, "../../../etc/evil.pdf")
    assert r.status_code == 201 and r.json()["file_name"] == "evil.pdf"
    (stored,) = files(store)
    assert stored.is_relative_to(store.root) and stored.name != "evil.pdf"
    for key in ("../x.pdf", "/etc/passwd", "a/../../b.pdf"):
        with pytest.raises(ValueError):
            store.read(key)
    assert safe_file_name("C:\\Users\\a\\..\\scan\r\n.png") == "scan.png"
    assert safe_file_name("..") == "document"
    assert safe_file_name("x" * 300 + ".pdf").endswith(".pdf")


def test_edit_metadata_and_medication_link(client, user, other, store):
    med = client.post("/api/medications", headers=user, json=med_payload()).json()
    theirs = client.post("/api/medications", headers=other, json=med_payload()).json()
    assert upload(client, user, medication_id=theirs["id"]).status_code == 404
    assert files(store) == []
    doc = upload(client, user, medication_id=med["id"], description="  dr. visit ").json()
    assert doc["medication_id"] == med["id"] and doc["description"] == "dr. visit"

    url = f"{DOCS}/{doc['id']}"
    r = client.patch(url, headers=user, json={"title": "New", "category": "lab_report"})
    assert r.status_code == 200
    assert (r.json()["title"], r.json()["category"]) == ("New", "lab_report")
    assert r.json()["medication_id"] == med["id"]  # untouched
    assert client.patch(url, headers=user, json={"medication_id": theirs["id"]}).status_code == 404
    assert client.patch(url, headers=user, json={"title": None}).status_code == 422
    cleared = client.patch(url, headers=user, json={"description": None, "medication_id": None})
    assert cleared.json()["description"] is None and cleared.json()["medication_id"] is None


def test_deleting_a_medicine_keeps_the_document(client, user, store):
    med = client.post("/api/medications", headers=user, json=med_payload()).json()
    doc = upload(client, user, medication_id=med["id"]).json()
    assert client.delete(f"/api/medications/{med['id']}", headers=user).status_code == 204
    r = client.get(f"{DOCS}/{doc['id']}", headers=user)
    assert r.status_code == 200 and r.json()["medication_id"] is None


def test_filters_search_and_summary(client, user, store):
    upload(client, user, title="Blood test", category="lab_report")
    upload(client, user, title="100% rest note", category="doctor_note")
    upload(client, user, title="Eye prescription")

    def titles(query):
        r = client.get(f"{DOCS}?{query}", headers=user)
        assert r.status_code == 200, r.text
        return sorted(d["title"] for d in r.json()["items"])

    assert titles("category=lab_report") == ["Blood test"]
    assert titles("q=BLOOD") == ["Blood test"]
    assert titles("q=%25") == ["100% rest note"]  # literal, not a wildcard
    assert titles("q=_") == []
    today = client.get(DOCS, headers=user).json()["items"][0]["created_at"][:10]
    assert len(titles(f"date_from={today}&date_to={today}")) == 3
    assert titles("date_to=2000-01-01") == []
    assert client.get(f"{DOCS}?date_from=2026-02-01&date_to=2026-01-01",
                      headers=user).status_code == 422
    page = client.get(f"{DOCS}?limit=2&offset=2", headers=user).json()
    assert page["count"] == 3 and len(page["items"]) == 1

    s = client.get(f"{DOCS}/summary", headers=user).json()
    assert s["total"] == 3 and s["by_category"]["lab_report"] == 1 and len(s["recent"]) == 3


def test_delete_removes_row_and_file(client, user, store):
    doc = upload(client, user).json()
    assert len(files(store)) == 1
    assert client.delete(f"{DOCS}/{doc['id']}", headers=user).status_code == 204
    assert files(store) == []
    assert client.get(f"{DOCS}/{doc['id']}", headers=user).status_code == 404


def test_missing_file_is_reported(client, user, store):
    doc = upload(client, user).json()
    files(store)[0].unlink()
    r = client.get(f"{DOCS}/{doc['id']}/file", headers=user)
    assert (r.status_code, r.json()["detail"]) == (404, "file_missing")


def test_another_user_cannot_see_or_change_a_document(client, user, other, store):
    doc = upload(client, user).json()
    url = f"{DOCS}/{doc['id']}"
    assert client.get(url, headers=other).status_code == 404
    assert client.get(f"{url}/file", headers=other).status_code == 404
    assert client.patch(url, headers=other, json={"title": "mine"}).status_code == 404
    assert client.delete(url, headers=other).status_code == 404
    assert client.get(DOCS, headers=other).json()["count"] == 0
    assert client.get(f"{DOCS}/summary", headers=other).json()["total"] == 0
    assert client.get(url, headers=user).json()["title"] == "My prescription"
    assert len(files(store)) == 1


def test_every_endpoint_requires_sign_in(client, store):
    url = f"{DOCS}/{uuid.uuid4()}"
    responses = [
        client.get(DOCS), client.get(f"{DOCS}/summary"), client.get(url),
        client.get(f"{url}/file"), client.patch(url, json={"title": "x"}), client.delete(url),
        upload(client, {}),
    ]
    assert [r.status_code for r in responses] == [401] * 7
    assert client.get(f"{DOCS}/summary", headers={"Authorization": "Bearer junk"}).status_code == 401
    assert files(store) == []
