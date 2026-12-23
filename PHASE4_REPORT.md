# MediTrack Phase 4 report: Prescription and Document Vault

## Status
- Backend: 183 pytest tests pass on real PostgreSQL 16 (21 are new).
- Flutter: **not compiled or tested** (no Flutter SDK where this was written).
- Camera, file picker, PDF preview and Save As: **not tested on a device**.
- Phase 3's Flutter code has also not been confirmed by a test run.

## Features
- Upload PDF, JPG, JPEG or PNG (up to 10 MB) from storage or camera, with a preview first.
- Title, description, category and optional medicine link.
- List with category filter, title search and upload date range.
- Details, preview, save a copy, edit, delete with confirmation.
- Health records on the Dashboard: saved count and the three latest uploads.

## Database
- New table `documents` (migration `0005`). It holds metadata only.
- Deleting a medicine keeps its documents and clears the link.

## API (all need a JWT; other users' ids return 404)
| Method | Path |
|---|---|
| POST | /api/documents (multipart) |
| GET | /api/documents?category=&q=&date_from=&date_to=&medication_id=&limit=&offset= |
| GET | /api/documents/summary |
| GET, PATCH, DELETE | /api/documents/{id} |
| GET | /api/documents/{id}/file?download=true |

## Storage
- Files are in `backend/private_storage`, with server-generated names. There is no public URL.
- The extension and the file's leading bytes must agree. Oversized uploads are refused.
- To use cloud storage, implement `DocumentStorage` with a private bucket.

## Files
- Backend new: `storage.py`, `upload_checks.py`, `body_limit.py`, `schemas_documents.py`,
  `routers/documents.py`, `0005_documents.py`, `tests/test_documents.py`.
- Backend changed: `models.py`, `main.py`, `config.py`, `requirements.txt`, `.env.example`, `.gitignore`.
- Flutter new: `lib/features/documents/`, `test/documents_test.dart`.
- Flutter changed: API client, protected API, router, strings, error messages, data refresher,
  Health overview section, Dashboard test, `pubspec.yaml`.

## Flutter screens
Health Records, Document List, Upload, Details, Preview, Edit.

## Packages
`file_picker`, `image_picker`, `pdfx`; backend `python-multipart`.

## Remaining issues
- Files are **not encrypted at rest** and are **not scanned for malware**.
- Traffic is plain HTTP in your current setup. Use HTTPS before real medical data.
- No per-user storage quota.
- Back up `private_storage` together with the database.
- The list shows the newest 100 matches.
- If Android closes the app while the camera is open, the photo is lost; take it again.
- The stored file of an uploaded document cannot be replaced; delete and upload again.

## Phone test checklist
1. Upload a PDF, a gallery image and a camera photo; preview each.
2. Try a renamed non-PDF file and a file over 10 MB; both must be refused.
3. Save a copy of a document and open it from the phone.
4. Edit, filter, search and delete.
5. Restart the app and the server; documents must still be there.
6. Sign in as a second user; the list must be empty.
