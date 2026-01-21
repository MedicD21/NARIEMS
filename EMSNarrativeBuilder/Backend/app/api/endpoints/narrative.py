"""
Narrative generation API endpoint
Generates EMS narratives with strict guardrails
"""

from fastapi import APIRouter, HTTPException, Depends
from sqlalchemy.orm import Session
import logging

from app.core.database import get_db
from app.models.schemas import NarrativeGenerationRequest, NarrativeGenerationResponse
from app.services.narrative.narrative_generator import NarrativeGeneratorService

logger = logging.getLogger(__name__)
router = APIRouter()

# Initialize narrative service
narrative_service = NarrativeGeneratorService()

@router.post("/generate-narrative", response_model=NarrativeGenerationResponse)
async def generate_narrative(
    request: NarrativeGenerationRequest,
    db: Session = Depends(get_db)
):
    """
    Generate EMS narrative from structured data

    CRITICAL GUARDRAILS:
    - Never fabricates vitals, meds, procedures, times
    - Inserts placeholders for missing critical data
    - No diagnosis beyond EMS scope

    Args:
        request: Structured data, style, length preferences

    Returns:
        Generated narrative text
    """
    try:
        logger.info(f"Generating narrative (style: {request.style}, length: {request.length})")

        # Generate narrative
        response = await narrative_service.generate(request)

        logger.info("Narrative generation completed")
        return response

    except Exception as e:
        logger.error(f"Narrative generation error: {e}", exc_info=True)
        raise HTTPException(
            status_code=500,
            detail=f"Narrative generation failed: {str(e)}"
        )
