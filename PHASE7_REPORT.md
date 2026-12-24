# MediTrack Phase 7 — Family & Caregiver Management

## Implementation status

This patch adds the Phase 7 family-management foundation to the repository at migration `0007`, using migration `0008`. It preserves the existing authentication system, FastAPI/SQLAlchemy backend, Flutter Riverpod/Dio architecture, and current theme.

**Do not treat Phase 7 as production-verified until the PostgreSQL migration, full backend tests, Flutter analysis/tests, and Android checks below pass.**

## Included

### Backend
- Family circle creation, listing, and owner-only renaming.
- Owner, Caregiver, and Viewer roles.
- Email-bound invitations with random one-time tokens; only SHA-256 token digests are stored.
- Invitation expiration (1–168 hours), acceptance, rejection, revocation, and status reporting.
- Granular permissions for medication viewing/management, appointment viewing/management, document metadata, dependent profiles, and adherence.
- Separate per-member consent switches for sharing medications, appointments, document metadata, and adherence.
- Consent-first shared views for existing medication schedules, appointments, document metadata, and daily adherence summaries.
- Caregiver update endpoints for shared medication records and appointments, guarded by both the caregiver's management permission and the record owner's sharing consent.
- Dependent profiles with basic personal and health information.
- Generic family invitation notifications; no health details or invitation tokens are placed in notification text.
- Family audit events, with a PostgreSQL trigger rejecting UPDATE and DELETE operations.
- Pagination limits on shared records, invitations, dependent profiles, and audit events.

### Flutter
- Family & Caregivers entry from Profile and a protected `/family` route.
- Circle creation and listing.
- Invitation creation with role and permission selection; one-time token display for manual secure sharing.
- Invitation code acceptance.
- Member list, owner-side permission editing, and member removal.
- Member-controlled consent switches.
- Dependent profile creation and listing.
- Shared medication, appointment, document-metadata, and adherence overview.
- API client support for JSON array responses, with a regression test.

### Security behavior
- Circle membership does not automatically grant access to health records.
- A viewer/caregiver needs the relevant permission, and the record owner must separately enable the corresponding sharing consent.
- Revoking consent immediately removes that member's records from subsequent shared queries.
- Removing a member disables their access and clears their sharing consent; their original medical records are not deleted.
- Invitation tokens are not stored in plaintext or included in audit details.
- Document sharing exposes metadata only; it does not expose private file download URLs.

## API routes

All routes require the existing bearer-token authentication unless otherwise stated.

| Method | Path | Purpose |
|---|---|---|
| POST | `/api/family/circles` | Create a circle |
| GET | `/api/family/circles` | List active memberships |
| GET | `/api/family/circles/{circle_id}` | Get circle details |
| PATCH | `/api/family/circles/{circle_id}` | Owner renames circle |
| POST | `/api/family/circles/{circle_id}/invitations` | Create invitation |
| GET | `/api/family/circles/{circle_id}/invitations` | Owner lists invitations |
| GET | `/api/family/invitations/pending` | List invitations for signed-in email |
| POST | `/api/family/invitations/accept` | Accept invitation using token |
| POST | `/api/family/invitations/reject` | Reject invitation using token |
| POST | `/api/family/circles/{circle_id}/invitations/{invitation_id}/revoke` | Revoke pending invitation |
| GET | `/api/family/circles/{circle_id}/members` | List members |
| PATCH | `/api/family/circles/{circle_id}/members/{member_id}` | Owner updates role/permissions |
| DELETE | `/api/family/circles/{circle_id}/members/{member_id}` | Owner removes member |
| DELETE | `/api/family/circles/{circle_id}/members/me` | Member leaves circle |
| PATCH | `/api/family/circles/{circle_id}/consent` | Signed-in member updates own consent |
| POST | `/api/family/circles/{circle_id}/dependents` | Owner creates dependent profile |
| GET | `/api/family/circles/{circle_id}/dependents` | List permitted dependent profiles |
| PATCH | `/api/family/circles/{circle_id}/dependents/{dependent_id}` | Owner updates dependent |
| DELETE | `/api/family/circles/{circle_id}/dependents/{dependent_id}` | Owner deletes dependent |
| GET | `/api/family/circles/{circle_id}/shared/medications` | View consented medication schedules |
| PATCH | `/api/family/circles/{circle_id}/shared/medications/{medication_id}` | Authorized caregiver updates shared medication |
| GET | `/api/family/circles/{circle_id}/shared/appointments` | View consented appointments |
| PATCH | `/api/family/circles/{circle_id}/shared/appointments/{appointment_id}` | Authorized caregiver updates shared appointment |
| GET | `/api/family/circles/{circle_id}/shared/documents` | View consented document metadata |
| GET | `/api/family/circles/{circle_id}/shared/adherence` | View consented daily adherence summaries |
| GET | `/api/family/circles/{circle_id}/audit` | Owner views audit history |

## Known limitations / remaining verification

1. Invitation delivery is manual: the owner copies the one-time code and shares it with the invited email address. This patch does not add a new email-delivery provider.
2. Shared appointment records are visible in the family overview, but shared appointment reminders are not yet wired into the existing Android reminder coordinator on the caregiver's device.
3. The family overview displays daily adherence summaries; it does not yet provide a per-dose caregiver action screen for marking another member's dose taken or skipped.
4. Dependent profiles store basic health information but are not yet linked to medication, appointment, or document rows. Existing medication and appointment records remain owned by their original user.
5. Shared document access is metadata-only; private document file bytes are not exposed through family routes.
6. Circle deletion and ownership transfer are intentionally not exposed in this patch so the audit history is not silently erased by a circle-delete operation.
7. Full Flutter checks and the existing PostgreSQL pytest suite have not been run in this environment.

## Apply in PowerShell

First commit or back up your current work. Ensure your backend is at migration `0007` before applying this patch.

```powershell
Set-Location "D:\Tasks\meditrack"

git status --short
git -c core.autocrlf=false apply --check --ignore-whitespace "$env:USERPROFILE\Downloads\meditrack_phase7.patch"
git -c core.autocrlf=false apply --ignore-whitespace "$env:USERPROFILE\Downloads\meditrack_phase7.patch"
```

If the patch check fails, stop and share the complete error; do not force-apply it.

## Database and backend verification

Back up your PostgreSQL database before migrating.

```powershell
Set-Location "D:\Tasks\meditrack\backend"
.\.venv\Scripts\Activate.ps1

alembic current
alembic upgrade head
alembic current
pytest -q
```

Expected migration head after a successful upgrade: `0008`.

## Flutter verification

```powershell
Set-Location "D:\Tasks\meditrack"
flutter pub get
flutter analyze
flutter test
flutter run -d ZA222T8Z4D
```

## Manual security checks

1. Create a circle as User A.
2. Invite User B as Viewer with medication-view permission.
3. Accept the invitation as User B.
4. Confirm User B sees no User A medication until User A enables medication sharing.
5. Enable sharing, then confirm User B sees the permitted medication schedule.
6. Disable sharing and confirm the record disappears from User B's shared view.
7. Confirm User B cannot edit member permissions, revoke invitations, or view the audit log.
8. Confirm a Viewer cannot use caregiver medication/appointment management endpoints.
9. Confirm a removed member can no longer access circle or shared-data endpoints.
10. Confirm invitation tokens are only shown once and the database stores only a digest.
11. Confirm document file download routes remain inaccessible through family sharing.
12. Confirm family notifications contain no medication names, appointment reasons, document titles, or invitation tokens.
