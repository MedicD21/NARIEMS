"""
Field extraction API endpoint
Extracts structured EMS data from transcripts
"""

from fastapi import APIRouter, HTTPException, Depends
from sqlalchemy.orm import Session
import logging

from app.core.database import get_db
from app.models.schemas import FieldExtractionRequest, ExtractedFields
from app.services.extraction.field_extractor import FieldExtractorService

logger = logging.getLogger(__name__)
router = APIRouter()

# Initialize extraction service
extraction_service = FieldExtractorService()

@router.post("/extract-fields", response_model=ExtractedFields)
async def extract_fields(
    request: FieldExtractionRequest,
    db: Session = Depends(get_db)
):
    """
    Extract structured fields from transcript

    IMPORTANT GUARDRAIL: Never invents clinical facts.
    Only extracts explicitly stated information.

    Args:
        request: Contains transcript text

    Returns:
        ExtractedFields with populated data
    """
    try:
        logger.info(f"Extracting fields from transcript ({len(request.transcript)} chars)")

        # Extract fields
        fields = await extraction_service.extract(request.transcript)

        logger.info("Field extraction completed")
        return fields

    except Exception as e:
        logger.error(f"Field extraction error: {e}", exc_info=True)
        raise HTTPException(
            status_code=500,
            detail=f"Field extraction failed: {str(e)}"
        )
