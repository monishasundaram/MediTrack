"""The page the emailed link opens. Emails can't reliably contain app-scheme
links, so the email links to this https page and its button opens the app."""
import html
import re

from fastapi import APIRouter, Query
from fastapi.responses import HTMLResponse

from app.config import get_settings

router = APIRouter(include_in_schema=False)
_TOKEN_RE = re.compile(r"^[A-Za-z0-9_-]{16,128}$")

_PAGE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>Reset your MediTrack password</title>
<style>
body{margin:0;background:#F5EFEB;color:#2F4156;font-family:Poppins,system-ui,sans-serif}
main{max-width:420px;margin:12vh auto;padding:32px 24px;background:#fff;border-radius:20px;text-align:center}
h1{font-family:'Playfair Display',Georgia,serif;font-size:26px;margin:0 0 12px}
p{line-height:1.5;margin:0 0 20px}.note{font-size:13px;color:#567C8D}
a.btn{display:block;padding:14px;border-radius:14px;background:#2F4156;color:#fff;text-decoration:none;font-weight:600}
</style></head><body><main>
<h1>Reset your password</h1>
<p>Tap the button to continue in the MediTrack app.</p>
<a class="btn" href="__LINK__">Open MediTrack</a>
<p class="note" style="margin-top:20px">This link works once and expires soon. If you didn't ask for it, you can ignore it.</p>
</main></body></html>"""

_BAD = _PAGE.replace('<a class="btn" href="__LINK__">Open MediTrack</a>', "").replace(
    "Tap the button to continue in the MediTrack app.",
    "This link isn't valid. Please request a new reset email from the app.",
)
_HEADERS = {
    "Cache-Control": "no-store",
    "Referrer-Policy": "no-referrer",
    "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'",
}


@router.get("/reset-password")
def reset_landing(token: str = Query(default="", max_length=512)) -> HTMLResponse:
    if not _TOKEN_RE.fullmatch(token):
        return HTMLResponse(_BAD, status_code=400, headers=_HEADERS)
    link = html.escape(f"{get_settings().app_deep_link}?token={token}", quote=True)
    return HTMLResponse(_PAGE.replace("__LINK__", link), headers=_HEADERS)
