"""
Transcription API endpoint
Uses OpenAI Whisper for server-based transcription
"""

from fastapi import APIRouter, File, UploadFile, HTTPException, Depends
from sqlalchemy.orm import Session
import os
import tempfile
import logging

from app.core.database import get_db
from app.core.config import settings
from app.models.schemas import TranscriptionResult, TranscriptionMode
from app.services.transcription.whisper_service import WhisperTranscriptionService

logger = logging.getLogger(__name__)
router = APIRouter()

# Initialize transcription service
transcription_service = WhisperTranscriptionService()

@router.post("/transcribe", response_model=TranscriptionResult)
async def transcribe_audio(
    audio: UploadFile = File(...),
    db: Session = Depends(get_db)
):
    """
    Transcribe audio file using Whisper

    Args:
        audio: Audio file (m4a, mp3, wav, etc.)

    Returns:
        TranscriptionResult with text and confidence
    """
    # Validate file size
    max_size = settings.MAX_AUDIO_SIZE_MB * 1024 * 1024
    contents = await audio.read()

    if len(contents) > max_size:
        raise HTTPException(
            status_code=413,
            detail=f"Audio file too large. Maximum size: {settings.MAX_AUDIO_SIZE_MB}MB"
        )

    # Save to temporary file
    try:
        with tempfile.NamedTemporaryFile(
            delete=False,
            suffix=os.path.splitext(audio.filename or "audio.m4a")[1]
        ) as tmp_file:
            tmp_file.write(contents)
            tmp_path = tmp_file.name

        logger.info(f"Transcribing audio file: {audio.filename} ({len(contents)} bytes)")

        # Transcribe
        result = await transcription_service.transcribe(tmp_path)

        # Clean up
        if settings.DELETE_AUDIO_AFTER_TRANSCRIPTION:
            try:
                os.unlink(tmp_path)
            except Exception as e:
                logger.warning(f"Failed to delete temp file {tmp_path}: {e}")

        logger.info(f"Transcription completed. Confidence: {result.confidence}")
        return result

    except Exception as e:
        logger.error(f"Transcription error: {e}", exc_info=True)

        # Clean up on error
        try:
            if 'tmp_path' in locals():
                os.unlink(tmp_path)
        except:
            pass

        raise HTTPException(
            status_code=500,
            detail=f"Transcription failed: {str(e)}"
        )
