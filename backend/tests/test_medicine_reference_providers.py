"""Contract tests for public medicine-reference provider adapters."""

import asyncio
from datetime import timezone

import httpx
import pytest

from app.medicine_reference.providers import (
    DailyMedProvider,
    MedicineReferenceProviderError,
    OpenFdaProvider,
    ProviderResponseError,
    RxNormProvider,
)
from app.medicine_reference.sources import SOURCE_CATALOG, get_source


def _client(handler):
    return httpx.AsyncClient(transport=httpx.MockTransport(handler))


def test_source_catalog_documents_scope_and_indian_coverage_is_not_claimed():
    ids = {source.source_id for source in SOURCE_CATALOG}
    assert ids == {"rxnorm", "dailymed", "openfda", "medlineplus_connect"}
    assert get_source("dailymed").jurisdiction == "United States labeling"
    assert get_source("unknown") is None
    assert all("India" not in source.jurisdiction for source in SOURCE_CATALOG)


def test_rxnorm_provider_maps_generic_and_brand_concepts():
    def handler(request):
        assert request.url.path == "/REST/drugs.json"
        assert request.url.params["name"] == "atorvastatin"
        return httpx.Response(
            200,
            json={
                "drugGroup": {
                    "conceptGroup": [
                        {"tty": "IN", "conceptProperties": [{"rxcui": "83367", "name": "atorvastatin", "tty": "IN"}]},
                        {"tty": "SBD", "conceptProperties": [{"rxcui": "617314", "name": "atorvastatin 10 MG Oral Tablet [Lipitor]", "tty": "SBD", "synonym": "Lipitor"}]},
                    ]
                }
            },
        )

    async def run():
        async with _client(handler) as client:
            return await RxNormProvider(client=client).search("atorvastatin")

    results = asyncio.run(run())
    assert [item.rxcui for item in results] == ["83367", "617314"]
    assert results[1].term_type == "SBD"
    assert results[1].synonym == "Lipitor"
    assert results[0].retrieved_at.tzinfo == timezone.utc
    assert "rxnav.nlm.nih.gov" in results[0].source_url


def test_dailymed_provider_maps_label_metadata_and_link():
    def handler(request):
        assert request.url.path.endswith("/v2/spls.json")
        assert request.url.params["name_type"] == "both"
        return httpx.Response(
            200,
            json={"data": [{"setid": "abc-123", "title": "ATORVASTATIN TABLET", "spl_version": "4", "published_date": "Dec 01, 2026"}]},
        )

    async def run():
        async with _client(handler) as client:
            return await DailyMedProvider(client=client).search("atorvastatin")

    results = asyncio.run(run())
    assert len(results) == 1
    assert results[0].set_id == "abc-123"
    assert results[0].label_url.endswith("setid=abc-123")
    assert results[0].published_date == "Dec 01, 2026"


def test_openfda_provider_keeps_only_known_label_sections():
    def handler(request):
        assert request.url.host == "api.fda.gov"
        assert "openfda.generic_name" in request.url.params["search"]
        assert "OR" in request.url.params["search"]
        return httpx.Response(
            200,
            json={"results": [{
                "id": "record-1",
                "openfda": {
                    "brand_name": ["Example"],
                    "generic_name": ["example ingredient"],
                    "manufacturer_name": ["Example Labs"],
                    "dosage_form": ["TABLET"],
                    "route": ["ORAL"],
                },
                "warnings": ["Source warning text."],
                "unreviewed_extra_field": ["must not be copied"],
            }]},
        )

    async def run():
        async with _client(handler) as client:
            return await OpenFdaProvider(client=client).search("Example")

    result = asyncio.run(run())[0]
    assert result.brand_names == ("Example",)
    assert result.generic_names == ("example ingredient",)
    assert result.label_sections == {"warnings": ("Source warning text.",)}
    assert "unreviewed_extra_field" not in result.label_sections
    assert "api.fda.gov" in result.source_url


def test_provider_rejects_short_or_long_queries_before_network():
    async def run():
        provider = RxNormProvider()
        with pytest.raises(ValueError):
            await provider.search("a")
        with pytest.raises(ValueError):
            await provider.search("x" * 101)

    asyncio.run(run())


def test_provider_maps_network_failure_to_safe_error():
    def handler(_request):
        raise httpx.ConnectError("private network details")

    async def run():
        async with _client(handler) as client:
            with pytest.raises(MedicineReferenceProviderError) as error:
                await RxNormProvider(client=client).search("aspirin")
            assert "private network details" not in str(error.value)

    asyncio.run(run())


def test_provider_rejects_malformed_provider_payload():
    def handler(_request):
        return httpx.Response(200, json={"drugGroup": {"conceptGroup": "not-a-list"}})

    async def run():
        async with _client(handler) as client:
            with pytest.raises(ProviderResponseError):
                await RxNormProvider(client=client).search("aspirin")

    asyncio.run(run())


def test_provider_rejects_malformed_drug_group():
    def handler(_request):
        return httpx.Response(200, json={"drugGroup": "unexpected"})

    async def run():
        async with _client(handler) as client:
            with pytest.raises(ProviderResponseError):
                await RxNormProvider(client=client).search("aspirin")

    asyncio.run(run())
