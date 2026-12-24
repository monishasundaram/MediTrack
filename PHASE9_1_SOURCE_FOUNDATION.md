# MediTrack Phase 9.1 — Repository Audit and Medicine-Reference Foundation

## Repository audit (uploaded Phase 8 snapshot)

- Backend: FastAPI, Pydantic Settings, SQLAlchemy 2, Alembic and bearer-token authentication.
- User medication records are stored in `medications` and contain a user's own medicine name, dosage, form, instructions, schedule and stock. They are not a public medicine catalogue and remain separate.
- Document Vault metadata is in `documents`; document bytes are served only through an authenticated, ownership-checked endpoint backed by private storage.
- No OCR/document text extraction implementation was found. Prescription-assisted lookup is therefore not implemented in this stage.
- No existing AI provider, model integration, medicine-reference route, or public medicine catalogue was found.
- Flutter already has `/medicine-search`, but it currently routes to `ComingSoonScreen`.
- Phase 8 contains SQLite offline dose-operation queue code and a manual push-sync screen. The Phase 8 integration notes describe the actual Flutter behavior more accurately than the older Phase 8 report.

## Source evaluation

| Source | Role in MediTrack | Scope and limitation |
|---|---|---|
| RxNorm | Normalize generic/brand terminology and resolve RxCUIs | U.S. terminology; not proof of marketing authorization, availability or clinical suitability |
| DailyMed v2 | Retrieve SPL label metadata and label links | U.S. product labeling; label records can be product-specific or archived |
| openFDA Drug Label API | Retrieve FDA label records and selected source sections | U.S. FDA labeling; FDA warns that API data are not validated for medical-care decisions and harmonized fields can be absent |
| MedlinePlus Connect | Link to consumer medicine information using RxCUI/NDC | Code-oriented lookup, not a general text-search endpoint; may return no match or multiple matches |

No Indian regulator/authoritative public medicine API with a documented, permitted public API contract was verified for this implementation. The source catalog therefore does not claim Indian approval, Indian brand completeness, or Indian availability. An India-specific source requires separate verification of official ownership, API access terms, data rights and update behavior before integration.

## Implemented in 9.1

- Adds a source registry with source names, jurisdiction, documentation links, supported content and explicit limitations.
- Adds bounded asynchronous adapters for RxNorm, DailyMed v2 SPL metadata and openFDA drug-label records.
- Adds normalized result objects with source identity, jurisdiction, actual request/source URL and UTC retrieval timestamp.
- Adds strict query length/result-limit validation, finite timeouts, HTTPS-only fixed provider hosts, no redirects, safe provider error messages, and narrow response-field mapping.
- Adds optional server-side `OPENFDA_API_KEY` configuration. It is never sent to the Flutter client.
- Adds explicit `httpx` runtime dependency and provider contract tests using mocked HTTP transports.
- Does not send patient records, prescription text, dosage, schedules, account identifiers or other private health information to these providers. Only the explicit public medicine-name query is sent.

## Deliberately not implemented yet

- No API route or Flutter UI is connected in this foundation stage; those belong to Phase 9.2.
- No AI model, prompt, embedding store, or AI conversation cache is configured.
- No OCR, prescription parsing, interaction checker, dose recommendation or treatment advice is implemented.
- No new database migration or public reference database is introduced.
- No claims of India-specific medicine approval or availability are made.

## Source documentation

- RxNorm `getDrugs`: https://lhncbc.nlm.nih.gov/RxNav/APIs/api-RxNorm.getDrugs.html
- DailyMed Web Services (v2 resources): https://dailymed.nlm.nih.gov/dailymed/app-support-web-services.cfm
- DailyMed `/spls` v2: https://dailymed.nlm.nih.gov/dailymed/webservices-help/v2/spls_api.cfm
- openFDA Drug Label endpoint: https://open.fda.gov/apis/drug/label/how-to-use-the-endpoint/
- openFDA authentication/rate limits: https://open.fda.gov/apis/authentication/
- MedlinePlus Connect Web Service: https://medlineplus.gov/medlineplus-connect/web-service/

## Verification

Run backend tests from `backend/` after applying the patch. The new tests use `httpx.MockTransport` and do not make live requests to external medical sources.
