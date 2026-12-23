"""One error shape for the whole API:

    {"detail": "<machine_code>", "message": "<human text>", "fields": {"email": "..."}}

`detail` stays a plain string code so clients can switch on it.
"""
from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException


class AppError(Exception):
    def __init__(
        self,
        status_code: int,
        code: str,
        message: str,
        fields: dict[str, str] | None = None,
        headers: dict[str, str] | None = None,
    ):
        self.status_code = status_code
        self.code = code
        self.message = message
        self.fields = fields
        self.headers = headers


def _body(code: str, message: str, fields: dict[str, str] | None = None) -> dict:
    body: dict = {"detail": code, "message": message}
    if fields:
        body["fields"] = fields
    return body


def register_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def _app_error(_: Request, exc: AppError) -> JSONResponse:
        return JSONResponse(
            _body(exc.code, exc.message, exc.fields),
            status_code=exc.status_code,
            headers=exc.headers,
        )

    @app.exception_handler(RequestValidationError)
    async def _validation_error(_: Request, exc: RequestValidationError):
        # FastAPI's default 422 body echoes the submitted input, which would
        # include the plain-text password. Build our own and never include it.
        fields: dict[str, str] = {}
        for err in exc.errors():
            loc = [str(p) for p in err["loc"] if p not in ("body", "query", "path")]
            name = ".".join(loc) or "body"
            message = str(err["msg"]).removeprefix("Value error, ")
            fields.setdefault(name, message)
        return JSONResponse(
            _body("validation_error", "Please check the highlighted fields.", fields),
            status_code=422,
        )

    @app.exception_handler(StarletteHTTPException)
    async def _http_error(_: Request, exc: StarletteHTTPException):
        message = "Not found." if exc.status_code == 404 else "Request failed."
        return JSONResponse(
            _body(f"http_{exc.status_code}", message),
            status_code=exc.status_code,
            headers=getattr(exc, "headers", None),
        )

    @app.exception_handler(Exception)
    async def _unexpected(_: Request, __: Exception):
        # Details go to server logs via uvicorn; never leak them to the client.
        return JSONResponse(
            _body("server_error", "Something went wrong. Please try again."),
            status_code=500,
        )
