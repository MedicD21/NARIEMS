"""
Quality check API endpoint
Validates EMS documentation completeness
"""

from fastapi import APIRouter, HTTPException, Depends
from sqlalchemy.orm import Session
import logging

from app.core.database import get_db
from app.models.schemas import QualityCheckRequest, QualityCheckResponse
from app.services.quality.quality_checker import QualityCheckerService

logger = logging.getLogger(__name__)
router = APIRouter()

# Initialize quality check service
quality_service = QualityCheckerService()

@router.post("/quality-check", response_model=QualityCheckResponse)
async def quality_check(
    request: QualityCheckRequest,
    db: Session = Depends(get_db)
):
    """
    Perform quality check on EMS documentation

    Checks for:
    - Missing vital signs
    - Missing intervention responses
    - Incomplete refusal documentation
    - Missing transfer of care
    - And more...

    Args:
        request: Structured data and narrative

    Returns:
        List of quality warnings with severity
    """
    try:
        logger.info(f"Performing quality check for {request.complaintType}")

        # Perform check
        response = await quality_service.check(request)

        logger.info(f"Quality check completed. Found {len(response.warnings)} warnings")
        return response

    except Exception as e:
        logger.error(f"Quality check error: {e}", exc_info=True)
        raise HTTPException(
            status_code=500,
            detail=f"Quality check failed: {str(e)}"
        )
