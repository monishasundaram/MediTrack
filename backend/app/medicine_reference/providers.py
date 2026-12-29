"""Small, provider-specific clients for public medicine-reference APIs.

Only the explicit medicine-name query is sent to these services. Do not pass
prescription text, patient details, medication schedules, or other private data.
"""

from __future__ import annotations

import asyncio
import re
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any
from urllib.parse import quote

import httpx

from app.medicine_reference.sources import get_source

RXNORM_BASE_URL = "https://rxnav.nlm.nih.gov/REST"
DAILYMED_BASE_URL = "https://dailymed.nlm.nih.gov/dailymed/services/v2"
OPENFDA_LABEL_URL = "https://api.fda.gov/drug/label.json"
_USER_AGENT = "MediTrack-MedicineReference/1.0 (public-reference lookup)"
_CONTROL_CHARS = re.compile(r"[\x00-\x1f\x7f]")


class MedicineReferenceProviderError(RuntimeError):
    """A configured public reference provider could not be reached."""


class ProviderResponseError(MedicineReferenceProviderError):
    """A provider returned a response that did not match its documented shape."""


@dataclass(frozen=True, slots=True)
class DrugConcept:
    rxcui: str
    name: str
    term_type: str
    synonym: str | None
    source_id: str
    source_name: str
    source_url: str
    jurisdiction: str
    retrieved_at: datetime


@dataclass(frozen=True, slots=True)
class DailyMedLabel:
    set_id: str
    title: str
    spl_version: str | None
    published_date: str | None
    label_url: str
    source_id: str
    source_name: str
    source_url: str
    jurisdiction: str
    retrieved_at: datetime


@dataclass(frozen=True, slots=True)
class OpenFdaLabel:
    record_id: str | None
    brand_names: tuple[str, ...]
    generic_names: tuple[str, ...]
    manufacturers: tuple[str, ...]
    dosage_forms: tuple[str, ...]
    routes: tuple[str, ...]
    label_sections: dict[str, tuple[str, ...]]
    source_id: str
    source_name: str
    source_url: str
    jurisdiction: str
    retrieved_at: datetime


# The sources are U.S. based and use U.S. names for these medicines.
_US_NAMES = {
    "paracetamol": "acetaminophen",
    "salbutamol": "albuterol",
    "adrenaline": "epinephrine",
    "noradrenaline": "norepinephrine",
    "pethidine": "meperidine",
    "glibenclamide": "glyburide",
    "rifampicin": "rifampin",
    "frusemide": "furosemide",
    "lignocaine": "lidocaine",
}


def us_name(value: str) -> str:
    """Collapse extra spaces and translate a known non-U.S. medicine name."""
    query = " ".join(value.split())
    return _US_NAMES.get(query.lower(), query)


def _clean_query(value: str) -> str:
    query = us_name(_CONTROL_CHARS.sub("", value))
    if len(query) < 2 or len(query) > 100:
        raise ValueError("Medicine search must contain 2 to 100 characters.")
    return query


def _limit(value: int, maximum: int = 10) -> int:
    if value < 1 or value > maximum:
        raise ValueError(f"Result limit must be between 1 and {maximum}.")
    return value


def _strings(value: Any) -> tuple[str, ...]:
    if value is None:
        return ()
    if isinstance(value, str):
        values = [value]
    elif isinstance(value, list):
        values = value
    else:
        return ()
    return tuple(item.strip() for item in values if isinstance(item, str) and item.strip())


class _JsonProvider:
    def __init__(
        self,
        *,
        timeout_seconds: float = 8.0,
        client: httpx.AsyncClient | None = None,
    ) -> None:
        if timeout_seconds <= 0 or timeout_seconds > 30:
            raise ValueError("Provider timeout must be greater than 0 and at most 30 seconds.")
        self.timeout_seconds = timeout_seconds
        self._client = client

    async def _get_json(self, url: str, params: dict[str, Any]) -> dict[str, Any]:
        """One retry for failures that are usually momentary."""
        try:
            return await self._get_json_once(url, params)
        except ProviderResponseError:
            raise
        except MedicineReferenceProviderError as exc:
            cause = exc.__cause__
            if isinstance(cause, httpx.HTTPStatusError) and cause.response.status_code < 500:
                raise
            await asyncio.sleep(0.3)
            return await self._get_json_once(url, params)

    async def _get_json_once(self, url: str, params: dict[str, Any]) -> dict[str, Any]:
        try:
            if self._client is not None:
                response = await self._client.get(url, params=params)
            else:
                async with httpx.AsyncClient(
                    timeout=httpx.Timeout(self.timeout_seconds),
                    headers={"User-Agent": _USER_AGENT, "Accept": "application/json"},
                    follow_redirects=False,
                ) as client:
                    response = await client.get(url, params=params)
            if response.status_code == 404:
                return {}
            response.raise_for_status()
            payload = response.json()
        except httpx.TimeoutException as exc:
            raise MedicineReferenceProviderError("Medicine reference provider timed out.") from exc
        except httpx.HTTPStatusError as exc:
            raise MedicineReferenceProviderError(
                f"Medicine reference provider returned HTTP {exc.response.status_code}."
            ) from exc
        except httpx.RequestError as exc:
            raise MedicineReferenceProviderError("Medicine reference provider is unavailable.") from exc
        except ValueError as exc:
            raise ProviderResponseError("Medicine reference provider returned invalid JSON.") from exc

        if not isinstance(payload, dict):
            raise ProviderResponseError("Medicine reference provider returned an unexpected response.")
        return payload


class RxNormProvider(_JsonProvider):
    """Resolve a name to RxNorm concepts (not an approval/availability check)."""

    async def search(self, name: str, *, limit: int = 10) -> list[DrugConcept]:
        query = _clean_query(name)
        limit = _limit(limit)
        payload = await self._get_json(
            f"{RXNORM_BASE_URL}/drugs.json", {"name": query, "expand": "psn"}
        )
        drug_group = payload.get("drugGroup") or {}
        if not isinstance(drug_group, dict):
            raise ProviderResponseError("RxNorm returned an unexpected drug-group structure.")
        groups = drug_group.get("conceptGroup") or []
        if not isinstance(groups, list):
            raise ProviderResponseError("RxNorm returned an unexpected concept-group structure.")

        source = get_source("rxnorm")
        assert source is not None
        retrieved_at = datetime.now(timezone.utc)
        results: list[DrugConcept] = []
        seen: set[str] = set()
        for group in groups:
            if not isinstance(group, dict):
                continue
            concepts = group.get("conceptProperties") or []
            if isinstance(concepts, dict):
                concepts = [concepts]
            if not isinstance(concepts, list):
                continue
            for concept in concepts:
                if not isinstance(concept, dict):
                    continue
                rxcui = concept.get("rxcui")
                concept_name = concept.get("name")
                if not isinstance(rxcui, str) or not isinstance(concept_name, str):
                    continue
                if rxcui in seen:
                    continue
                seen.add(rxcui)
                results.append(
                    DrugConcept(
                        rxcui=rxcui,
                        name=concept_name,
                        term_type=str(concept.get("tty") or group.get("tty") or ""),
                        synonym=(
                            concept.get("synonym")
                            if isinstance(concept.get("synonym"), str)
                            else None
                        ),
                        source_id=source.source_id,
                        source_name=source.name,
                        source_url=(
                        f"{RXNORM_BASE_URL}/drugs.json?name={quote(query, safe='')}"
                        "&expand=psn"
                    ),
                        jurisdiction=source.jurisdiction,
                        retrieved_at=retrieved_at,
                    )
                )
                if len(results) >= limit:
                    return results
        return results


    async def suggestions(self, name: str, *, limit: int = 5) -> list[str]:
        """Spelling candidates from RxNorm. The person picks; nothing is assumed."""
        query = _clean_query(name)
        payload = await self._get_json(
            f"{RXNORM_BASE_URL}/spellingsuggestions.json", {"name": query}
        )
        group = payload.get("suggestionGroup")
        found = group.get("suggestionList") if isinstance(group, dict) else None
        if not isinstance(found, dict):
            return []
        return [s for s in _strings(found.get("suggestion")) if s.lower() != query.lower()][:limit]


class DailyMedProvider(_JsonProvider):
    """Search DailyMed v2 SPL metadata by generic or brand drug name."""

    async def search(self, name: str, *, limit: int = 10) -> list[DailyMedLabel]:
        query = _clean_query(name)
        limit = _limit(limit, maximum=100)
        payload = await self._get_json(
            f"{DAILYMED_BASE_URL}/spls.json",
            {"drug_name": query, "name_type": "both", "pagesize": limit, "page": 1},
        )
        data = payload.get("data") or []
        if not isinstance(data, list):
            raise ProviderResponseError("DailyMed returned an unexpected label-list structure.")

        source = get_source("dailymed")
        assert source is not None
        retrieved_at = datetime.now(timezone.utc)
        results: list[DailyMedLabel] = []
        for item in data:
            if not isinstance(item, dict):
                continue
            set_id = item.get("setid")
            title = item.get("title")
            if not isinstance(set_id, str) or not isinstance(title, str):
                continue
            results.append(
                DailyMedLabel(
                    set_id=set_id,
                    title=title,
                    spl_version=(str(item["spl_version"]) if item.get("spl_version") is not None else None),
                    published_date=(str(item["published_date"]) if item.get("published_date") else None),
                    label_url=f"https://dailymed.nlm.nih.gov/dailymed/drugInfo.cfm?setid={quote(set_id)}",
                    source_id=source.source_id,
                    source_name=source.name,
                    source_url=(
                        f"{DAILYMED_BASE_URL}/spls.json?drug_name={quote(query, safe='')}"
                        f"&name_type=both&pagesize={limit}&page=1"
                    ),
                    jurisdiction=source.jurisdiction,
                    retrieved_at=retrieved_at,
                )
            )
        return results


class OpenFdaProvider(_JsonProvider):
    """Retrieve a bounded set of public FDA drug-label records."""

    def __init__(
        self,
        *,
        timeout_seconds: float = 8.0,
        api_key: str | None = None,
        client: httpx.AsyncClient | None = None,
    ) -> None:
        super().__init__(timeout_seconds=timeout_seconds, client=client)
        self.api_key = api_key.strip() if api_key else None

    async def search(self, name: str, *, limit: int = 5) -> list[OpenFdaLabel]:
        query = _clean_query(name)
        limit = _limit(limit, maximum=10)
        escaped = query.replace("\\", "\\\\").replace('"', '\\"')
        search = (
            f'openfda.generic_name:"{escaped}" OR '
            f'openfda.brand_name:"{escaped}"'
        )
        params: dict[str, Any] = {"search": search, "limit": limit}
        if self.api_key:
            params["api_key"] = self.api_key
        payload = await self._get_json(OPENFDA_LABEL_URL, params)
        data = payload.get("results") or []
        if not isinstance(data, list):
            raise ProviderResponseError("openFDA returned an unexpected label-list structure.")

        source = get_source("openfda")
        assert source is not None
        retrieved_at = datetime.now(timezone.utc)
        results: list[OpenFdaLabel] = []
        for item in data:
            if not isinstance(item, dict):
                continue
            openfda = item.get("openfda") if isinstance(item.get("openfda"), dict) else {}
            sections = {
                key: _strings(item.get(key))
                for key in (
                    "indications_and_usage",
                    "adverse_reactions",
                    "warnings",
                    "precautions",
                    "boxed_warning",
                    "contraindications",
                    "dosage_and_administration",
                    "do_not_use",
                    "ask_doctor",
                    "ask_doctor_or_pharmacist",
                    "stop_use",
                )
                if _strings(item.get(key))
            }
            results.append(
                OpenFdaLabel(
                    record_id=(str(item["id"]) if item.get("id") else None),
                    brand_names=_strings(openfda.get("brand_name")),
                    generic_names=_strings(openfda.get("generic_name")),
                    manufacturers=_strings(openfda.get("manufacturer_name")),
                    dosage_forms=_strings(openfda.get("dosage_form")),
                    routes=_strings(openfda.get("route")),
                    label_sections=sections,
                    source_id=source.source_id,
                    source_name=source.name,
                    source_url=(
                        f"{OPENFDA_LABEL_URL}?search={quote(search, safe='')}"
                        f"&limit={limit}"
                    ),
                    jurisdiction=source.jurisdiction,
                    retrieved_at=retrieved_at,
                )
            )
        return results
