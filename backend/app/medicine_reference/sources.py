"""Registry of public medicine-reference sources and their known scope."""

from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class MedicineReferenceSource:
    source_id: str
    name: str
    jurisdiction: str
    homepage_url: str
    api_documentation_url: str
    supported_content: tuple[str, ...]
    limitations: tuple[str, ...]


SOURCE_CATALOG: tuple[MedicineReferenceSource, ...] = (
    MedicineReferenceSource(
        source_id="rxnorm",
        name="RxNorm (U.S. National Library of Medicine)",
        jurisdiction="United States terminology",
        homepage_url="https://rxnav.nlm.nih.gov/",
        api_documentation_url="https://lhncbc.nlm.nih.gov/RxNav/APIs/api-RxNorm.getDrugs.html",
        supported_content=(
            "normalized drug concepts",
            "ingredient and brand terminology",
            "clinical and branded dose-form concepts",
            "RxNorm concept identifiers (RxCUI)",
        ),
        limitations=(
            "Terminology coverage is not proof of market authorization or availability.",
            "Not a clinical interaction checker or prescribing source.",
        ),
    ),
    MedicineReferenceSource(
        source_id="dailymed",
        name="DailyMed (U.S. National Library of Medicine)",
        jurisdiction="United States labeling",
        homepage_url="https://dailymed.nlm.nih.gov/",
        api_documentation_url="https://dailymed.nlm.nih.gov/dailymed/app-support-web-services.cfm",
        supported_content=(
            "Structured Product Label (SPL) records",
            "label title, set identifier and published date",
            "label document retrieval by set identifier",
        ),
        limitations=(
            "U.S. labeling is not an Indian package insert or Indian approval record.",
            "A label record may be old, archived, or product-specific.",
        ),
    ),
    MedicineReferenceSource(
        source_id="openfda",
        name="openFDA Drug Labeling API (U.S. Food and Drug Administration)",
        jurisdiction="United States FDA labeling",
        homepage_url="https://open.fda.gov/",
        api_documentation_url="https://open.fda.gov/apis/drug/label/",
        supported_content=(
            "FDA drug-label records",
            "label sections when present in a returned record",
            "harmonized brand, generic and manufacturer fields when available",
        ),
        limitations=(
            "FDA states that API data are not validated for medical-care decisions.",
            "Harmonized fields are not present for every record.",
            "Not evidence of approval or availability in India.",
        ),
    ),
    MedicineReferenceSource(
        source_id="medlineplus_connect",
        name="MedlinePlus Connect (U.S. National Library of Medicine)",
        jurisdiction="United States consumer information",
        homepage_url="https://medlineplus.gov/",
        api_documentation_url="https://medlineplus.gov/medlineplus-connect/web-service/",
        supported_content=(
            "links to consumer medication information",
            "drug-code lookup using RxCUI or NDC",
        ),
        limitations=(
            "The service is code-oriented; it is not a general medicine-name search API.",
            "Responses may contain multiple matches or no match.",
            "MedlinePlus content may be linked to but not copied wholesale.",
        ),
    ),
)


def get_source(source_id: str) -> MedicineReferenceSource | None:
    """Return a source definition by stable identifier."""
    return next((source for source in SOURCE_CATALOG if source.source_id == source_id), None)
