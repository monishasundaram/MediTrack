"""Local-only prescription text extraction helpers.

OCR text is transient: callers must display it for human review. This module
never persists OCR output or creates/updates a medication.
"""
from __future__ import annotations

from io import BytesIO

from app.errors import AppError

MAX_IMAGE_PIXELS = 20_000_000
MAX_EXTRACTED_CHARS = 30_000


def extract_prescription_text(data: bytes, content_type: str) -> tuple[str, str]:
    """Return (text, method). No network calls are made by this function."""
    if content_type == "application/pdf":
        try:
            from pypdf import PdfReader
        except ImportError as exc:  # pragma: no cover - installation guard
            raise AppError(503, "document_text_extraction_unavailable",
                           "PDF text extraction is not installed on this server.") from exc
        try:
            reader = PdfReader(BytesIO(data), strict=True)
            if reader.is_encrypted:
                raise AppError(422, "encrypted_document",
                               "This PDF is encrypted and cannot be read.")
            parts = []
            for page in reader.pages[:20]:
                parts.append(page.extract_text() or "")
            return "\n\n".join(parts)[:MAX_EXTRACTED_CHARS].strip(), "pdf_text"
        except AppError:
            raise
        except Exception as exc:
            raise AppError(422, "document_read_failed",
                           "The PDF could not be read. Try another copy.") from exc

    if content_type not in {"image/jpeg", "image/png"}:
        raise AppError(415, "unsupported_document_for_ocr",
                       "Only prescription PDFs, JPG and PNG images are supported.")
    try:
        from PIL import Image, UnidentifiedImageError
        import pytesseract
    except ImportError as exc:  # pragma: no cover - installation guard
        raise AppError(503, "ocr_unavailable",
                       "Local OCR dependencies are not installed on this server.") from exc

    try:
        with Image.open(BytesIO(data)) as image:
            if image.width * image.height > MAX_IMAGE_PIXELS:
                raise AppError(413, "image_too_large_for_ocr",
                               "This image has too many pixels to process safely.")
            if image.format not in {"JPEG", "PNG"}:
                raise AppError(415, "unsupported_document_for_ocr",
                               "Only JPG and PNG images are supported for OCR.")
            image.load()
            text = pytesseract.image_to_string(image, timeout=15)
            return (text or "")[:MAX_EXTRACTED_CHARS].strip(), "tesseract"
    except AppError:
        raise
    except (UnidentifiedImageError, OSError, RuntimeError) as exc:
        raise AppError(422, "ocr_failed",
                       "The image could not be processed. Try a clearer image.") from exc
