"""Upload rules: size, extension, and the file's real type (leading bytes).
The client's Content-Type header is ignored. This is not a malware scan."""
from pathlib import PurePosixPath

from app.errors import AppError

# extension -> (stored extension, content type, required leading bytes)
_TYPES = {
    "pdf": ("pdf", "application/pdf", b"%PDF-"),
    "jpg": ("jpg", "image/jpeg", b"\xff\xd8\xff"),
    "jpeg": ("jpg", "image/jpeg", b"\xff\xd8\xff"),
    "png": ("png", "image/png", b"\x89PNG\r\n\x1a\n"),
}


def safe_file_name(name: str | None) -> str:
    """Display / download name only. It is never used to build a path."""
    base = PurePosixPath((name or "").replace("\\", "/")).name
    base = "".join(c for c in base if c.isprintable() and c not in '<>:"|?*').strip(" .")
    if not base:
        return "document"
    if len(base) <= 150:
        return base
    stem, dot, ext = base.rpartition(".")
    return f"{stem[:149 - len(ext)]}.{ext}" if dot and len(ext) <= 10 else base[:150]


def check_file(name: str, data: bytes, max_bytes: int) -> tuple[str, str]:
    """Returns (stored extension, content type) or raises AppError."""
    extension = name.rpartition(".")[2].lower() if "." in name else ""
    if extension not in _TYPES:
        raise AppError(415, "unsupported_file_type", "Only PDF, JPG and PNG files are allowed.")
    if not data:
        raise AppError(422, "empty_file", "The file is empty.")
    if len(data) > max_bytes:
        raise AppError(413, "file_too_large", "The file is too large.")
    stored, content_type, magic = _TYPES[extension]
    if not data.startswith(magic):
        raise AppError(
            415, "file_content_mismatch", "The file's content does not match its extension."
        )
    return stored, content_type
