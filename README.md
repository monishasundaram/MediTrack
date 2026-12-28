# MediTrack

MediTrack is a Flutter mobile application backed by a FastAPI service. It brings together medication management and dose tracking, appointments, family/caregiver features, a private document vault, refill/stock management, offline dose-operation queuing, and public medicine-reference tools.

## Technology

- Flutter / Dart with Riverpod and GoRouter
- FastAPI, Pydantic, SQLAlchemy and Alembic
- PostgreSQL for application data
- Authenticated bearer-token API
- Private server-side document storage
- RxNorm, DailyMed and openFDA public reference adapters
- Optional, explicitly consented AI explanations of retrieved public reference material
- Local server-side OCR for supported prescription images; PDF text extraction for text-based PDFs

## Quick start

See [SETUP.md](SETUP.md) for the full Windows development setup, environment configuration, database migrations, Android device networking, and test commands.

## Important medicine-safety boundaries

Medicine Intelligence provides informational reference material, not diagnosis, prescribing, interaction checking, dose calculation, or treatment recommendations. Its reference sources are primarily U.S.-based and do not establish Indian regulatory approval or availability. Missing source sections do not mean that a medicine has no risks.

Prescription extraction is a convenience for human review only. OCR output can be wrong; users must manually verify a medicine name. MediTrack does not create or change a medication from OCR text.

AI explanations are optional and require explicit consent. When configured and consented to, only the entered medicine query and retrieved public reference excerpts are sent to the configured AI provider. Patient records, prescriptions, medication lists, schedules and account details are not part of that request. AI output may be incomplete or incorrect and must be checked against cited source material.

## Release checklist

See [RELEASE_READINESS.md](RELEASE_READINESS.md) before a demo or deployment. Do not use development secrets, console email, debug builds, or a development database for a production deployment.
