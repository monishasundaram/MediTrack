"""End-to-end privacy and ownership tests for medicine intelligence workflows."""

import pytest

from app.main import app
from app.medicine_reference.schemas import MedicineSearchOut
from app.storage import LocalDocumentStorage, get_storage
from tests.helpers import register

from .test_documents import upload


@pytest.fixture
def medicine_storage(tmp_path):
    storage = LocalDocumentStorage(tmp_path / "medicine-private")
    app.dependency_overrides[get_storage] = lambda: storage
    yield storage
    app.dependency_overrides.pop(get_storage, None)


def test_prescription_ocr_requires_authentication(client):
    response = client.post("/api/documents/00000000-0000-0000-0000-000000000001/prescription-ocr")
    assert response.status_code == 401


def test_prescription_ocr_is_owner_only_and_prescription_only(
    client, medicine_storage, monkeypatch
):
    owner = register(client)
    another_user = register(client, "another@example.com", "Another User")
    document = upload(client, owner).json()

    def should_not_run(*args, **kwargs):
        raise AssertionError("OCR must not run before ownership/category checks")

    monkeypatch.setattr("app.routers.documents.extract_prescription_text", should_not_run)
    url = f"/api/documents/{document['id']}/prescription-ocr"
    assert client.post(url, headers=another_user).status_code == 404

    changed = client.patch(
        f"/api/documents/{document['id']}",
        headers=owner,
        json={"category": "lab_report"},
    )
    assert changed.status_code == 200
    response = client.post(url, headers=owner)
    assert response.status_code == 422
    assert response.json()["detail"] == "not_a_prescription"


def test_prescription_ocr_returns_review_required_and_does_not_persist_text(
    client, medicine_storage, monkeypatch
):
    owner = register(client)
    document = upload(client, owner).json()
    extracted_text = "PRIVATE OCR TEXT: Metformin 500 mg"
    monkeypatch.setattr(
        "app.routers.documents.extract_prescription_text",
        lambda data, content_type: (extracted_text, "pdf_text"),
    )

    response = client.post(
        f"/api/documents/{document['id']}/prescription-ocr", headers=owner
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["status"] == "review_required"
    assert body["review_required"] is True
    assert body["extracted_text"] == extracted_text
    assert "No medicine" in body["notice"]

    metadata = client.get(f"/api/documents/{document['id']}", headers=owner)
    assert metadata.status_code == 200
    assert extracted_text not in metadata.text
    assert client.get("/api/medications", headers=owner).status_code == 200


def test_reviewed_prescription_search_uses_only_explicit_user_input(
    client, medicine_storage, monkeypatch
):
    owner = register(client)
    document = upload(client, owner).json()
    captured = {}

    async def fake_search(query, limit=10):
        captured["query"] = query
        captured["limit"] = limit
        return MedicineSearchOut(
            query=query,
            concepts=[],
            dailymed_labels=[],
            fda_labels=[],
            sources=[],
            disclaimer="Informational reference only.",
        )

    monkeypatch.setattr("app.routers.documents.search_medicine_reference", fake_search)
    response = client.post(
        f"/api/documents/{document['id']}/prescription-search",
        headers=owner,
        json={"medicine_name": "  Metformin   500 mg "},
    )
    assert response.status_code == 200, response.text
    assert captured == {"query": "Metformin 500 mg", "limit": 10}
    assert response.json()["query"] == "Metformin 500 mg"


def test_reviewed_prescription_search_rejects_invalid_or_unowned_requests(
    client, medicine_storage, monkeypatch
):
    owner = register(client)
    another_user = register(client, "other@example.com", "Other User")
    document = upload(client, owner).json()
    called = False

    async def should_not_run(*args, **kwargs):
        nonlocal called
        called = True
        raise AssertionError("Invalid requests must not call public providers")

    monkeypatch.setattr("app.routers.documents.search_medicine_reference", should_not_run)
    url = f"/api/documents/{document['id']}/prescription-search"
    assert client.post(url, headers=another_user, json={"medicine_name": "Metformin"}).status_code == 404
    assert client.post(url, headers=owner, json={"medicine_name": "x"}).status_code == 422
    assert not called
