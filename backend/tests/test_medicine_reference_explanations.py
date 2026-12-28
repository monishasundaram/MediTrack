"""Tests for grounded medicine explanations and privacy boundaries."""

from datetime import datetime, timezone
import asyncio
from unittest.mock import patch

import pytest
from pydantic import SecretStr

from app.errors import AppError
from app.medicine_reference import explanations
from app.medicine_reference.schemas import MedicineSearchOut, ConceptOut


def _search_result(concepts=None):
    return MedicineSearchOut(
        query="metformin", concepts=concepts or [], dailymed_labels=[],
        fda_labels=[], sources=[], disclaimer="Informational reference only; not a diagnosis.",
    )


def test_explanation_requires_authentication(client):
    response = client.post("/api/medicine-reference/explain", json={"query": "metformin"})
    assert response.status_code == 401


def test_explanation_requires_explicit_consent(client):
    from tests.helpers import register
    headers = register(client)

    missing = client.post("/api/medicine-reference/explain",
                          json={"query": "metformin"}, headers=headers)
    assert missing.status_code == 403
    assert missing.json()["detail"] == "medicine_ai_consent_required"

    declined = client.post("/api/medicine-reference/explain",
                           json={"query": "metformin", "consent": False},
                           headers=headers)
    assert declined.status_code == 403
    assert declined.json()["detail"] == "medicine_ai_consent_required"


def test_explanation_requires_public_evidence(client, monkeypatch):
    async def no_evidence(*args, **kwargs):
        return _search_result()
    monkeypatch.setattr(explanations, "search_medicine_reference", no_evidence)
    from tests.helpers import register
    response = client.post("/api/medicine-reference/explain",
                           json={"query": "metformin", "consent": True}, headers=register(client))
    assert response.status_code == 422
    assert response.json()["detail"] == "insufficient_reference_data"


def test_explanation_response_has_source_citations(client, monkeypatch):
    now = datetime(2026, 12, 24, tzinfo=timezone.utc)
    concept = ConceptOut(
        rxcui="6809", name="metformin", term_type="IN", synonym=None,
        source_id="rxnorm", source_name="RxNorm",
        source_url="https://rxnav.nlm.nih.gov/REST/drugs.json?name=metformin",
        jurisdiction="United States terminology", retrieved_at=now,
    )
    async def evidence(*args, **kwargs):
        return _search_result([concept])
    async def explanation(query, evidence, allowed_ids):
        assert query == "metformin"
        assert allowed_ids == {"rxnorm"}
        assert "patient" not in str(evidence).lower()
        return {"summary": "Metformin is a medicine name in the terminology source.",
                "points": [{"text": "The source lists metformin as an ingredient concept.",
                            "source_ids": ["rxnorm"]}]}
    monkeypatch.setattr(explanations, "search_medicine_reference", evidence)
    monkeypatch.setattr(explanations, "_request_explanation", explanation)
    from tests.helpers import register
    response = client.post("/api/medicine-reference/explain",
                           json={"query": "metformin", "consent": True}, headers=register(client))
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["citations"][0]["source_id"] == "rxnorm"
    assert body["points"][0]["source_ids"] == ["rxnorm"]
    assert any("No patient-specific" in item for item in body["limitations"])


def test_provider_rejects_unknown_citation_ids():
    class _Response:
        def raise_for_status(self): pass
        def json(self):
            return {"choices": [{"message": {"content":
                '{"summary":"x","points":[{"text":"unsupported","source_ids":["forged"]}]}'}}]}
    class _Client:
        async def __aenter__(self): return self
        async def __aexit__(self, *args): pass
        async def post(self, *args, **kwargs): return _Response()
    settings = explanations.get_settings()
    with patch("app.medicine_reference.explanations.get_settings") as mocked:
        mocked.return_value = settings.model_copy(update={
            "medicine_ai_base_url": "https://example.test/v1",
            "medicine_ai_model": "test-model",
            "medicine_ai_api_key": SecretStr("test-secret"),
        })
        with patch("app.medicine_reference.explanations.httpx.AsyncClient", return_value=_Client()):
            with pytest.raises(AppError) as error:
                asyncio.run(explanations._request_explanation(
                    "metformin", [{"source_id": "rxnorm", "text": "evidence"}], {"rxnorm"}
                ))
    assert error.value.status_code == 503
