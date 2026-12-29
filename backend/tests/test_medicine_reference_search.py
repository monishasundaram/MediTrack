"""Authenticated API contract tests for medicine-reference search."""

from datetime import datetime, timezone

import pytest

from app.medicine_reference import service
from app.medicine_reference.providers import (
    DailyMedLabel,
    DrugConcept,
    MedicineReferenceProviderError,
    OpenFdaLabel,
)
from app.errors import AppError
from app.routers import medicine_reference as medicine_reference_router
from tests.helpers import register

_NOW = datetime(2026, 12, 24, 10, 0, tzinfo=timezone.utc)


class _FakeRxNorm:
    async def search(self, query, *, limit=10):
        assert query == "metformin"
        return [DrugConcept(
            rxcui="6809", name="metformin", term_type="IN", synonym=None,
            source_id="rxnorm", source_name="RxNorm", source_url="https://rxnav.nlm.nih.gov/REST/drugs.json?name=metformin",
            jurisdiction="United States terminology", retrieved_at=_NOW,
        )]


class _FakeDailyMed:
    async def search(self, query, *, limit=10):
        assert query == "metformin"
        return [DailyMedLabel(
            set_id="spl-1", title="METFORMIN HYDROCHLORIDE TABLET", spl_version="2",
            published_date="Dec 01, 2026", label_url="https://dailymed.nlm.nih.gov/dailymed/drugInfo.cfm?setid=spl-1",
            source_id="dailymed", source_name="DailyMed", source_url="https://dailymed.nlm.nih.gov/api",
            jurisdiction="United States labeling", retrieved_at=_NOW,
        )]


class _FakeOpenFda:
    async def search(self, query, *, limit=5):
        assert query == "metformin"
        return [OpenFdaLabel(
            record_id="fda-1", brand_names=("ExampleBrand",), generic_names=("metformin",),
            manufacturers=("Example Labs",), dosage_forms=("TABLET",), routes=("ORAL",),
            label_sections={"warnings": ("Example source warning.",)}, source_id="openfda",
            source_name="openFDA", source_url="https://api.fda.gov/drug/label.json",
            jurisdiction="United States FDA labeling", retrieved_at=_NOW,
        )]


def _install_successful_providers(monkeypatch):
    monkeypatch.setattr(service, "RxNormProvider", lambda **_: _FakeRxNorm())
    monkeypatch.setattr(service, "DailyMedProvider", lambda **_: _FakeDailyMed())
    monkeypatch.setattr(service, "OpenFdaProvider", lambda **_: _FakeOpenFda())


def test_search_requires_authentication(client):
    response = client.get("/api/medicine-reference/search", params={"q": "metformin"})
    assert response.status_code == 401


def test_search_returns_source_backed_results_and_scope(client, monkeypatch):
    _install_successful_providers(monkeypatch)
    headers = register(client)

    response = client.get(
        "/api/medicine-reference/search", params={"q": "metformin"}, headers=headers
    )

    assert response.status_code == 200, response.text
    body = response.json()
    assert body["query"] == "metformin"
    assert body["concepts"][0]["rxcui"] == "6809"
    assert body["dailymed_labels"][0]["set_id"] == "spl-1"
    assert body["fda_labels"][0]["brand_names"] == ["ExampleBrand"]
    assert body["fda_labels"][0]["label_sections"]["warnings"] == ["Example source warning."]
    assert {item["status"] for item in body["sources"]} == {"available"}
    assert all(item["retrieved_at"] for item in body["sources"])
    assert "not a diagnosis" in body["disclaimer"].lower()
    assert "India" not in body["sources"][0]["jurisdiction"]


def test_search_isolates_provider_outage_and_reports_unavailable(client, monkeypatch):
    _install_successful_providers(monkeypatch)

    class _UnavailableOpenFda:
        async def search(self, query, *, limit=5):
            raise MedicineReferenceProviderError("private upstream detail")

    monkeypatch.setattr(service, "OpenFdaProvider", lambda **_: _UnavailableOpenFda())
    headers = register(client)
    response = client.get(
        "/api/medicine-reference/search", params={"q": "metformin"}, headers=headers
    )

    assert response.status_code == 200
    body = response.json()
    statuses = {item["source_id"]: item for item in body["sources"]}
    assert statuses["rxnorm"]["status"] == "available"
    assert statuses["dailymed"]["status"] == "available"
    assert statuses["openfda"]["status"] == "unavailable"
    assert "private upstream detail" not in response.text


def test_search_rejects_invalid_query_and_limit(client):
    headers = register(client)
    short = client.get("/api/medicine-reference/search?q=x", headers=headers)
    whitespace = client.get("/api/medicine-reference/search?q=%20%20", headers=headers)
    too_many = client.get(
        "/api/medicine-reference/search?q=metformin&limit=11", headers=headers
    )
    assert short.status_code == 422
    assert whitespace.status_code == 422
    assert too_many.status_code == 422


def test_search_marks_empty_source_as_no_match(client, monkeypatch):
    class _EmptyRxNorm:
        async def search(self, query, *, limit=10):
            return []

        async def suggestions(self, query):
            return ["ibuprofen"]

    class _EmptyDailyMed:
        async def search(self, query, *, limit=10):
            return []

    class _EmptyOpenFda:
        async def search(self, query, *, limit=5):
            return []

    monkeypatch.setattr(service, "RxNormProvider", lambda **_: _EmptyRxNorm())
    monkeypatch.setattr(service, "DailyMedProvider", lambda **_: _EmptyDailyMed())
    monkeypatch.setattr(service, "OpenFdaProvider", lambda **_: _EmptyOpenFda())
    headers = register(client)
    response = client.get(
        "/api/medicine-reference/search", params={"q": "unknownmed"}, headers=headers
    )
    assert response.status_code == 200
    assert response.json()["concepts"] == []
    assert response.json()["suggestions"] == ["ibuprofen"]
    assert {item["status"] for item in response.json()["sources"]} == {"no_match"}


def test_search_rate_limit_is_scoped_to_user_and_returns_retry_after(monkeypatch):
    medicine_reference_router._SEARCH_REQUESTS.clear()
    monkeypatch.setattr(medicine_reference_router, "_SEARCH_REQUESTS_PER_WINDOW", 1)

    medicine_reference_router._enforce_search_rate_limit("user-a")
    with pytest.raises(AppError) as error:
        medicine_reference_router._enforce_search_rate_limit("user-a")
    assert error.value.status_code == 429
    assert error.value.headers["Retry-After"]

    # A separate authenticated user has an independent bucket.
    medicine_reference_router._enforce_search_rate_limit("user-b")
    medicine_reference_router._SEARCH_REQUESTS.clear()
