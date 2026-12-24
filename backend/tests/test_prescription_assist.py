import sys
import types
from io import BytesIO

import pytest

from app.errors import AppError
from app.prescription_assist import extract_prescription_text
from app.schemas_prescription_assist import PrescriptionMedicineSearchIn


def test_pdf_text_is_extracted_without_external_service(monkeypatch):
    class Page:
        def extract_text(self):
            return "Metformin 500 mg\nTake one tablet"

    class Reader:
        def __init__(self, _stream, strict=True):
            self.is_encrypted = False
            self.pages = [Page()]

    monkeypatch.setitem(sys.modules, "pypdf", types.SimpleNamespace(PdfReader=Reader))
    text, method = extract_prescription_text(b"%PDF-fake", "application/pdf")
    assert "Metformin 500 mg" in text
    assert method == "pdf_text"


def test_encrypted_pdf_is_rejected(monkeypatch):
    class Reader:
        def __init__(self, _stream, strict=True):
            self.is_encrypted = True
            self.pages = []

    monkeypatch.setitem(sys.modules, "pypdf", types.SimpleNamespace(PdfReader=Reader))
    with pytest.raises(AppError) as exc:
        extract_prescription_text(b"%PDF-fake", "application/pdf")
    assert exc.value.code == "encrypted_document"


def test_unsupported_content_type_is_rejected():
    with pytest.raises(AppError) as exc:
        extract_prescription_text(b"data", "text/plain")
    assert exc.value.status_code == 415


def test_reviewed_medicine_name_is_normalized():
    request = PrescriptionMedicineSearchIn(medicine_name="  Metformin   500 mg ")
    assert request.medicine_name == "Metformin 500 mg"


def test_short_medicine_name_is_rejected():
    with pytest.raises(ValueError):
        PrescriptionMedicineSearchIn(medicine_name="x")
