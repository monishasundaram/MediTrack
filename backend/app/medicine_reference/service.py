"""Orchestration for public medicine reference providers.

Only the explicit, validated medicine-name query is sent to public providers.
No user medication list, prescription, identity, or health record is read here.
"""

import asyncio
from dataclasses import asdict
from datetime import datetime, timezone
from typing import Any

from app.config import get_settings
from app.medicine_reference.providers import (
    DailyMedProvider,
    MedicineReferenceProviderError,
    OpenFdaProvider,
    RxNormProvider,
)
from app.medicine_reference.schemas import (
    ConceptOut,
    DailyMedLabelOut,
    MedicineSearchOut,
    OpenFdaLabelOut,
    SourceStatusOut,
)
from app.medicine_reference.sources import get_source

DISCLAIMER = (
    "Informational reference only. These results are not a diagnosis, a treatment "
    "recommendation, proof of approval or availability in India, or a substitute "
    "for advice from a qualified healthcare professional. Do not start, stop, "
    "or change a medicine based on this information."
)


def _provider_status(
    source_id: str,
    status: str,
    count: int,
    message: str | None,
    retrieved_at: datetime | None,
) -> SourceStatusOut:
    source = get_source(source_id)
    assert source is not None
    return SourceStatusOut(
        source_id=source.source_id,
        source_name=source.name,
        jurisdiction=source.jurisdiction,
        status=status,
        result_count=count,
        retrieved_at=retrieved_at,
        message=message,
        homepage_url=source.homepage_url,
        api_documentation_url=source.api_documentation_url,
        limitations=list(source.limitations),
    )


async def _run_provider(source_id: str, operation: Any) -> tuple[list[Any], SourceStatusOut]:
    try:
        results = await operation
        latest = max((item.retrieved_at for item in results), default=datetime.now(timezone.utc))
        status = "available" if results else "no_match"
        message = None if results else "No matching records were returned."
        return results, _provider_status(source_id, status, len(results), message, latest)
    except MedicineReferenceProviderError:
        return [], _provider_status(
            source_id,
            "unavailable",
            0,
            "This reference source is temporarily unavailable. Try again later.",
            None,
        )
    except (ValueError, TypeError):
        # Defensive provider-boundary handling. Do not expose upstream details.
        return [], _provider_status(
            source_id,
            "unavailable",
            0,
            "This reference source returned an unusable response.",
            None,
        )


async def search_medicine_reference(query: str, limit: int = 10) -> MedicineSearchOut:
    """Search all enabled public sources concurrently with isolated failures."""
    settings = get_settings()
    timeout = settings.medicine_reference_timeout_seconds
    rxnorm = RxNormProvider(timeout_seconds=timeout)
    dailymed = DailyMedProvider(timeout_seconds=timeout)
    openfda = OpenFdaProvider(
        timeout_seconds=timeout,
        api_key=(settings.openfda_api_key.get_secret_value() if settings.openfda_api_key else None),
    )

    (concepts, rx_status), (labels, daily_status), (fda, fda_status) = await asyncio.gather(
        _run_provider("rxnorm", rxnorm.search(query, limit=limit)),
        _run_provider("dailymed", dailymed.search(query, limit=limit)),
        _run_provider("openfda", openfda.search(query, limit=min(limit, 5))),
    )

    suggestions: list[str] = []
    if not (concepts or labels or fda):
        try:
            suggestions = await rxnorm.suggestions(query)
        except (MedicineReferenceProviderError, ValueError, TypeError):
            pass  # Suggestions are a convenience; the source statuses still show.

    return MedicineSearchOut(
        suggestions=suggestions,
        query=query.strip(),
        concepts=[ConceptOut.model_validate(asdict(item)) for item in concepts],
        dailymed_labels=[DailyMedLabelOut.model_validate(asdict(item)) for item in labels],
        fda_labels=[OpenFdaLabelOut.model_validate(asdict(item)) for item in fda],
        sources=[rx_status, daily_status, fda_status],
        disclaimer=DISCLAIMER,
    )
