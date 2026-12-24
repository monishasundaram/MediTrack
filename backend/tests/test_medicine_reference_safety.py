from datetime import datetime, timezone
from types import SimpleNamespace

import pytest

from tests.helpers import register
import app.medicine_reference.safety as safety
from app.medicine_reference.providers import MedicineReferenceProviderError


def _record(sections):
    now = datetime.now(timezone.utc)
    return SimpleNamespace(
        label_sections=sections,
        source_id="openfda",
        source_name="openFDA Drug Labeling API (U.S. Food and Drug Administration)",
        source_url="https://api.fda.gov/drug/label.json?search=example",
        jurisdiction="United States FDA labeling",
        retrieved_at=now,
    )


def test_safety_endpoint_requires_authentication(client):
    response = client.get("/api/medicine-reference/safety?q=metformin")
    assert response.status_code == 401


def test_safety_endpoint_maps_only_supported_label_sections(client, monkeypatch):
    class _FakeProvider:
        def __init__(self, **kwargs):
            pass

        async def search(self, query, *, limit=5):
            assert query == "metformin"
            assert limit == 5
            return [_record({
                "adverse_reactions": ("Nausea", "Diarrhea"),
                "boxed_warning": ("Source boxed warning text.",),
                "precautions": ("Source precaution text.",),
                "contraindications": ("Source contraindication text.",),
                "warnings": ("Source warning text.",),
                "untrusted_extra": ("Must not appear",),
            })]

    monkeypatch.setattr(safety, "OpenFdaProvider", _FakeProvider)
    headers = register(client)
    response = client.get("/api/medicine-reference/safety?q=metformin", headers=headers)
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["side_effects"][0]["content"] == ["Nausea", "Diarrhea"]
    assert len(body["serious_warnings"]) == 2
    assert body["precautions"][0]["content"] == ["Source precaution text."]
    assert body["contraindications"][0]["content"] == ["Source contraindication text."]
    assert all(item["source_url"].startswith("https://") for key in (
        "side_effects", "serious_warnings", "precautions", "contraindications"
    ) for item in body[key])
    assert "Must not appear" not in response.text
    assert "does not check medicine interactions" in " ".join(body["limitations"])
    assert "does not mean there are no side effects" in " ".join(body["limitations"])
    assert body["sources"][0]["status"] == "available"


def test_safety_empty_results_are_not_presented_as_no_side_effects(client, monkeypatch):
    class _EmptyProvider:
        def __init__(self, **kwargs):
            pass

        async def search(self, query, *, limit=5):
            return []

    monkeypatch.setattr(safety, "OpenFdaProvider", _EmptyProvider)
    headers = register(client)
    response = client.get("/api/medicine-reference/safety?q=unknownmedicine", headers=headers)
    assert response.status_code == 200
    body = response.json()
    assert body["sources"][0]["status"] == "no_match"
    assert body["side_effects"] == []
    assert "does not mean there are no side effects" in " ".join(body["limitations"])


def test_safety_provider_outage_is_reported_as_unavailable(client, monkeypatch):
    class _UnavailableProvider:
        def __init__(self, **kwargs):
            pass

        async def search(self, query, *, limit=5):
            raise MedicineReferenceProviderError("secret upstream details")

    monkeypatch.setattr(safety, "OpenFdaProvider", _UnavailableProvider)
    headers = register(client)
    response = client.get("/api/medicine-reference/safety?q=metformin", headers=headers)
    assert response.status_code == 200
    assert response.json()["sources"][0]["status"] == "unavailable"
    assert "secret upstream details" not in response.text


def test_safety_rejects_invalid_queries(client):
    headers = register(client)
    assert client.get("/api/medicine-reference/safety?q=x", headers=headers).status_code == 422
    assert client.get("/api/medicine-reference/safety?q=%20%20", headers=headers).status_code == 422
