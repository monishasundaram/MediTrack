"""Rejects oversized uploads BEFORE the multipart body is read and spooled to
disk. A declared length is required; the server enforces that the body matches."""
from starlette.responses import JSONResponse
from starlette.types import ASGIApp, Receive, Scope, Send

from app.config import get_settings

_FORM_OVERHEAD = 64 * 1024  # multipart boundaries and the text fields


class UploadSizeLimit:
    def __init__(self, app: ASGIApp):
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if (
            scope["type"] == "http"
            and scope["method"] == "POST"
            and scope["path"].rstrip("/") == "/api/documents"
        ):
            length = dict(scope["headers"]).get(b"content-length", b"")
            if not length.isdigit():
                await self._reject(411, "length_required", "Upload size is missing.",
                                   scope, receive, send)
                return
            if int(length) > get_settings().max_upload_bytes + _FORM_OVERHEAD:
                await self._reject(413, "file_too_large", "The file is too large.",
                                   scope, receive, send)
                return
        await self.app(scope, receive, send)

    @staticmethod
    async def _reject(status, code, message, scope, receive, send) -> None:
        response = JSONResponse({"detail": code, "message": message}, status_code=status)
        await response(scope, receive, send)
