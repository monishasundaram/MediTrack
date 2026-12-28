# MediTrack — Final release-readiness checklist

This checklist is a handoff aid, not a certification or a claim that a production deployment has been security-audited.

## A. Build and regression checks

Run from the repository root:

```powershell
flutter pub get
flutter analyze
flutter test
```

Run from `backend/` with the project virtual environment active:

```powershell
python -m compileall app
pytest -q
alembic current
alembic heads
```

Confirm that `alembic current` is at the single expected head. If it is behind, review the migration history and run `alembic upgrade head` against the intended database before starting the API.

## B. Security and privacy checks

- [ ] `backend/.env` is local-only and is not committed or included in a submission archive.
- [ ] `JWT_SECRET` is a unique, randomly generated secret of at least 32 characters.
- [ ] PostgreSQL credentials are unique and not reused from development.
- [ ] Production uses `APP_ENV=production` and SMTP (not console email).
- [ ] HTTPS is terminated by a correctly configured reverse proxy or hosting platform; API and admin access are not exposed over plain HTTP.
- [ ] CORS contains only required trusted origins.
- [ ] `private_storage/`, database dumps, logs containing personal data, signing keys and service credentials are excluded from public/static hosting and source control.
- [ ] Document endpoints are tested with two accounts to confirm owner-only access.
- [ ] Family/caregiver permissions are tested with owner, invited member and unrelated account roles.
- [ ] Offline queue data is checked on a shared device after logout/account switch; no bearer token is stored in the queue.
- [ ] API rate limits are supplemented by a shared gateway limit in multi-worker/production deployments. The medicine-reference limiter in this app is process-local.

## C. Medicine Intelligence safety checks

- [ ] Search and safety endpoints require authentication.
- [ ] Provider outage and no-match states are shown distinctly from a successful result.
- [ ] Each displayed reference identifies its source and jurisdiction; retrieved timestamps are retained where provided.
- [ ] Do not present a missing label section as proof that no side effects or warnings exist.
- [ ] Keep the U.S.-source limitation visible. Do not claim Indian approval, availability, brand completeness or Indian clinical guidance.
- [ ] Do not describe the feature as an interaction checker, diagnosis tool, dose calculator or prescribing assistant.
- [ ] AI explanations stay disabled unless the server-side HTTPS endpoint, model and API key are configured.
- [ ] The user must explicitly consent before each AI explanation request. Only the typed medicine query and retrieved public reference excerpts are sent to that provider.
- [ ] AI output displays its citations and is clearly described as potentially incomplete and not medical advice.
- [ ] OCR is treated as untrusted text. Users manually review it and separately type a medicine name before lookup.
- [ ] OCR output is not saved to document metadata and does not create or change medication records.
- [ ] Scanned PDF OCR is not advertised; supported image OCR requires Tesseract on the backend host.

## D. Device and workflow smoke test

Use a non-production test account and test data. On the intended Android device, check:

1. Register, sign in, sign out, and sign back in.
2. Request and complete password reset using the configured email backend.
3. Add, edit and view a medicine; verify its schedule and dose status.
4. Record Taken/Skipped while online; confirm dashboard/adherence refresh.
5. Upload, preview and delete a document; verify a second account cannot access it.
6. Create, edit and view an appointment.
7. Test family invitation/membership and role restrictions.
8. Disable network, queue supported dose operations, restore network and run manual sync; confirm retries do not duplicate operations.
9. Search a medicine with results, no match and provider unavailable.
10. Review safety sections and source limitations.
11. Try AI with consent declined; confirm no AI request is made. If configured, try consent accepted and inspect the citations.
12. Run prescription OCR on a test image; edit the extracted text, enter a medicine name manually and verify no medication is automatically created.

## E. Submission hygiene

- [ ] Remove test accounts, sample prescriptions and real personal/health data.
- [ ] Use synthetic demo data only.
- [ ] Do not include `.env`, private storage, database files, signing keys, Tesseract binaries or local build caches in the source ZIP.
- [ ] Confirm app name, icon, version/build number, package ID and API base URL.
- [ ] Build a release APK/AAB only after the intended production API endpoint and HTTPS certificate are ready.
- [ ] Test the release build on the actual target device; a successful debug build is not a release-build test.
- [ ] Include this README, SETUP guide, and a concise known-limitations statement in the submission.

## F. Known limitations to disclose

MediTrack's medicine-reference sources are primarily U.S.-based and do not establish Indian approval or availability. Medicine Intelligence is informational only. OCR is not a clinical parser and requires manual verification. AI is optional and requires explicit consent. Offline support is limited to the implemented dose-operation queue and manual push sync; it is not full offline access or automatic background synchronization.

A completed checklist does not replace a professional security review, clinical validation, privacy/legal review, or platform-store compliance review.
