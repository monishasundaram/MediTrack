"""Source-backed, non-personalized medicine safety label sections."""

from datetime import datetime, timezone

from app.config import get_settings
from app.medicine_reference.providers import (
    MedicineReferenceProviderError, OpenFdaProvider, ProviderResponseError,
)
from app.medicine_reference.schemas import (
    MedicineSafetyOut, MedicineSafetySectionOut, MedicineSafetySourceStatusOut,
)
from app.medicine_reference.service import DISCLAIMER
from app.medicine_reference.sources import get_source

SECTION_MAP = {
    "adverse_reactions": ("side_effects", "Side effects reported in the source label"),
    "warnings": ("serious_warnings", "Warnings"),
    "boxed_warning": ("serious_warnings", "Boxed warning"),
    "precautions": ("precautions", "Precautions"),
    "contraindications": ("contraindications", "Contraindications"),
    "do_not_use": ("contraindications", "Do not use"),
    "stop_use": ("serious_warnings", "Stop use instructions"),
}

LIMITATIONS = [
    "These are excerpts from U.S. FDA labeling records, not individualized risk assessments.",
    "A missing section means the retrieved record did not provide it; it does not mean there are no side effects, warnings, or contraindications.",
    "Records may differ by product, formulation, manufacturer, and label revision. Confirm the exact product with a pharmacist or clinician.",
    "This information does not establish Indian approval, availability, or Indian package-insert requirements.",
    "This feature does not check medicine interactions, diagnose conditions, or recommend treatment or dose changes.",
]


async def get_medicine_safety_information(query: str) -> MedicineSafetyOut:
    settings = get_settings()
    source = get_source("openfda")
    assert source is not None
    try:
        provider = OpenFdaProvider(
            timeout_seconds=settings.medicine_reference_timeout_seconds,
            api_key=(settings.openfda_api_key.get_secret_value() if settings.openfda_api_key else None),
        )
        records = await provider.search(query, limit=5)
    except (MedicineReferenceProviderError, ProviderResponseError, ValueError):
        status = "unavailable"
        retrieved_at = None
        message = "The FDA label source is temporarily unavailable or returned unusable data."
        records = []
    else:
        status = "available" if records else "no_match"
        retrieved_at = max((item.retrieved_at for item in records), default=datetime.now(timezone.utc))
        message = None if records else "No matching FDA label records were returned."

    sections = {key: [] for key in ("side_effects", "serious_warnings", "precautions", "contraindications")}
    for record in records:
        for raw_key, values in record.label_sections.items():
            mapped = SECTION_MAP.get(raw_key)
            if not mapped or not values:
                continue
            target, title = mapped
            sections[target].append(MedicineSafetySectionOut(
                section_id=raw_key, title=title, content=list(values),
                source_id=record.source_id, source_name=record.source_name,
                source_url=record.source_url, jurisdiction=record.jurisdiction,
                retrieved_at=record.retrieved_at,
            ))

    return MedicineSafetyOut(
        query=query.strip(),
        side_effects=sections["side_effects"],
        serious_warnings=sections["serious_warnings"],
        precautions=sections["precautions"],
        contraindications=sections["contraindications"],
        sources=[MedicineSafetySourceStatusOut(
            source_id=source.source_id, source_name=source.name,
            jurisdiction=source.jurisdiction, status=status, retrieved_at=retrieved_at,
            message=message, homepage_url=source.homepage_url,
            api_documentation_url=source.api_documentation_url,
        )],
        limitations=LIMITATIONS, disclaimer=DISCLAIMER,
    )
