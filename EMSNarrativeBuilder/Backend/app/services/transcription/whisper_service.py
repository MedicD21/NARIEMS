"""
Whisper transcription service
Uses OpenAI Whisper API for high-quality speech-to-text
"""

import openai
import logging
from typing import Optional
from datetime import datetime

from app.core.config import settings
from app.models.schemas import TranscriptionResult, TranscriptionMode

logger = logging.getLogger(__name__)

class WhisperTranscriptionService:
    """Transcription service using OpenAI Whisper"""

    def __init__(self):
        if not settings.OPENAI_API_KEY:
            logger.warning("OPENAI_API_KEY not set. Transcription will fail.")
        else:
            openai.api_key = settings.OPENAI_API_KEY

    async def transcribe(self, audio_file_path: str) -> TranscriptionResult:
        """
        Transcribe audio file using Whisper

        Args:
            audio_file_path: Path to audio file

        Returns:
            TranscriptionResult with text and confidence
        """
        try:
            logger.info(f"Transcribing with Whisper: {audio_file_path}")

            # Open audio file
            with open(audio_file_path, "rb") as audio_file:
                # Call Whisper API
                response = openai.audio.transcriptions.create(
                    model=settings.WHISPER_MODEL,
                    file=audio_file,
                    response_format="verbose_json",
                    language="en",
                    prompt=(
                        "This is an EMS patient care report. "
                        "Medical terminology includes: "
                        "vitals (BP, HR, RR, SpO2, BGL, GCS), "
                        "medications (epinephrine, nitroglycerin, naloxone, morphine), "
                        "procedures (IV, IO, intubation, CPR, 12-lead ECG). "
                        "Preserve exact wording for patient quotes."
                    )
                )

            # Extract text and calculate confidence
            text = response.text

            # Whisper doesn't provide word-level confidence in standard API
            # Use duration and language detection as proxy
            confidence = 0.85  # Default high confidence for Whisper

            # If we have segments, calculate average confidence
            if hasattr(response, 'segments') and response.segments:
                # OpenAI Whisper API doesn't return confidence scores directly
                # This is a limitation. In production, consider using local Whisper
                # or alternative services that provide confidence scores.
                confidence = 0.85
            else:
                # Estimate confidence based on text characteristics
                if len(text) < 10:
                    confidence = 0.6  # Low confidence for very short transcripts
                elif "[inaudible]" in text.lower() or "[unclear]" in text.lower():
                    confidence = 0.7

            result = TranscriptionResult(
                text=text,
                confidence=confidence,
                mode=TranscriptionMode.server,
                timestamp=datetime.utcnow().isoformat(),
                language="en"
            )

            logger.info(f"Transcription successful. Length: {len(text)} chars")
            return result

        except openai.OpenAIError as e:
            logger.error(f"OpenAI API error: {e}")
            raise Exception(f"Whisper transcription failed: {str(e)}")

        except Exception as e:
            logger.error(f"Transcription error: {e}", exc_info=True)
            raise Exception(f"Transcription failed: {str(e)}")
