# MediTrack Phase 9.2 — Medicine Search API

## Endpoint

`GET /api/medicine-reference/search?q=<medicine-name>&limit=10`

Requires the existing bearer access token. Query length is bounded to 2–100 characters after trimming/control-character removal. `limit` is 1–10. No patient profile, medication list, prescription document, dosage, schedule, or identity data is read or sent to reference providers.

## Sources

The endpoint concurrently queries:

- RxNorm: terminology concepts, RxCUIs, term type, synonym when supplied.
- DailyMed: SPL metadata and the official label link.
- openFDA: harmonized brand/generic/manufacturer/form/route fields and selected label sections when present.

The openFDA query uses an explicit generic-name OR brand-name match. Each provider has a bounded timeout. A source failure does not discard results from other sources.

## Response behavior

Each source reports one of `available`, `no_match`, or `unavailable`, with source name, jurisdiction, retrieval timestamp, documentation link, and source limitations. An empty result is not described as a negative clinical finding. An unavailable source is not described as having no information. Raw provider errors and upstream response details are not returned to clients.

The response includes a safety disclaimer. These U.S.-oriented sources do not establish Indian approval, availability, or Indian package-insert coverage. No AI-generated explanations, diagnosis, treatment recommendations, interaction checks, or dose guidance are provided in this phase.

## Data and privacy

This phase adds no database tables, migrations, persistent cache, or per-user search history. Public reference results are fetched on demand. Only the explicitly entered medicine-name query is sent to providers. The endpoint is authenticated and does not accept prescription text or user health records. A process-local per-user guard allows 30 requests per 60 seconds and returns HTTP 429 with `Retry-After`; multi-worker production deployments should additionally enforce a shared gateway/API-management limit.

## Flutter

The existing `/medicine-search` placeholder is intentionally unchanged in this backend-only phase. Flutter search UX and details are planned for a later phase after the API contract is validated.
