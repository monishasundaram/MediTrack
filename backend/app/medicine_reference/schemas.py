"""API schemas for source-backed public medicine reference search."""

from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field


class ConceptOut(BaseModel):
    rxcui: str
    name: str
    term_type: str
    synonym: str | None
    source_id: str
    source_name: str
    source_url: str
    jurisdiction: str
    retrieved_at: datetime


class DailyMedLabelOut(BaseModel):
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


class OpenFdaLabelOut(BaseModel):
    record_id: str | None
    brand_names: list[str]
    generic_names: list[str]
    manufacturers: list[str]
    dosage_forms: list[str]
    routes: list[str]
    label_sections: dict[str, list[str]]
    source_id: str
    source_name: str
    source_url: str
    jurisdiction: str
    retrieved_at: datetime


class SourceStatusOut(BaseModel):
    source_id: str
    source_name: str
    jurisdiction: str
    status: str = Field(pattern=r"^(available|no_match|unavailable)$")
    result_count: int
    retrieved_at: datetime | None
    message: str | None
    homepage_url: str
    api_documentation_url: str
    limitations: list[str]


class MedicineSearchOut(BaseModel):
    model_config = ConfigDict(extra="forbid")

    suggestions: list[str] = []
    query: str
    concepts: list[ConceptOut]
    dailymed_labels: list[DailyMedLabelOut]
    fda_labels: list[OpenFdaLabelOut]
    sources: list[SourceStatusOut]
    disclaimer: str


class MedicineExplanationRequest(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    query: str = Field(min_length=2, max_length=100)
    # Explicit acknowledgement is required before any public reference text is
    # forwarded to the configured external AI provider.
    consent: bool = False


class ExplanationPointOut(BaseModel):
    text: str = Field(min_length=1, max_length=1200)
    source_ids: list[str] = Field(min_length=1, max_length=8)


class MedicineExplanationOut(BaseModel):
    query: str
    summary: str
    points: list[ExplanationPointOut]
    citations: list[dict[str, str]]
    limitations: list[str]
    disclaimer: str


class MedicineSafetySectionOut(BaseModel):
    section_id: str
    title: str
    content: list[str]
    source_id: str
    source_name: str
    source_url: str
    jurisdiction: str
    retrieved_at: datetime


class MedicineSafetySourceStatusOut(BaseModel):
    source_id: str
    source_name: str
    jurisdiction: str
    status: str = Field(pattern=r"^(available|no_match|unavailable)$")
    retrieved_at: datetime | None
    message: str | None
    homepage_url: str
    api_documentation_url: str


class MedicineSafetyOut(BaseModel):
    model_config = ConfigDict(extra="forbid")

    query: str
    side_effects: list[MedicineSafetySectionOut]
    serious_warnings: list[MedicineSafetySectionOut]
    precautions: list[MedicineSafetySectionOut]
    contraindications: list[MedicineSafetySectionOut]
    sources: list[MedicineSafetySourceStatusOut]
    limitations: list[str]
    disclaimer: str
