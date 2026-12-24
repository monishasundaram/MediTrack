from pydantic import BaseModel, ConfigDict, Field, field_validator


class PrescriptionOcrOut(BaseModel):
    model_config = ConfigDict(extra="forbid")

    document_id: str
    extraction_method: str
    status: str
    extracted_text: str
    review_required: bool = True
    notice: str = (
        "OCR can be inaccurate. Review and correct the text before searching. "
        "No medicine, dosage, or schedule has been created or changed."
    )


class PrescriptionMedicineSearchIn(BaseModel):
    model_config = ConfigDict(extra="forbid")

    medicine_name: str = Field(min_length=2, max_length=100)

    @field_validator("medicine_name")
    @classmethod
    def clean_medicine_name(cls, value: str) -> str:
        cleaned = " ".join(value.split())
        if len(cleaned) < 2 or any(ord(ch) < 32 for ch in cleaned):
            raise ValueError("Enter a valid medicine name.")
        return cleaned
