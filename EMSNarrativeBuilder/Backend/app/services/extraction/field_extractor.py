"""
Field extraction service
Extracts structured EMS data from transcripts using AI
WITH STRICT GUARDRAILS - never invents clinical facts
"""

import openai
import json
import logging
from typing import Optional

from app.core.config import settings
from app.models.schemas import ExtractedFields

logger = logging.getLogger(__name__)

class FieldExtractorService:
    """Extract structured fields from transcript with NO hallucination"""

    def __init__(self):
        if settings.ANTHROPIC_API_KEY:
            # Prefer Claude for better instruction following
            self.use_claude = True
            from anthropic import Anthropic
            self.client = Anthropic(api_key=settings.ANTHROPIC_API_KEY)
        elif settings.OPENAI_API_KEY:
            self.use_claude = False
            openai.api_key = settings.OPENAI_API_KEY
        else:
            logger.warning("No AI API key configured")

    async def extract(self, transcript: str) -> ExtractedFields:
        """
        Extract structured fields from transcript

        CRITICAL: Only extracts explicitly stated information.
        Never invents vitals, meds, times, or findings.

        Args:
            transcript: Voice transcript text

        Returns:
            ExtractedFields with only explicitly mentioned data
        """
        try:
            if self.use_claude:
                return await self._extract_with_claude(transcript)
            else:
                return await self._extract_with_openai(transcript)

        except Exception as e:
            logger.error(f"Extraction error: {e}", exc_info=True)
            # Return empty fields on error
            return ExtractedFields()

    async def _extract_with_claude(self, transcript: str) -> ExtractedFields:
        """Extract using Claude API (better instruction following)"""

        system_prompt = """You are an EMS documentation assistant. Extract structured data from voice transcripts.

CRITICAL RULES - NEVER BREAK THESE:
1. ONLY extract information explicitly stated in the transcript
2. NEVER invent or infer clinical data (vitals, meds, procedures, times)
3. If a field is not mentioned, leave it null/empty
4. Preserve exact patient quotes when present
5. Use placeholders like "[NOT MENTIONED]" if critical info is missing
6. Do not make medical interpretations

Return ONLY valid JSON matching the ExtractedFields schema."""

        user_prompt = f"""Extract EMS fields from this transcript:

{transcript}

Return JSON with these fields (only if explicitly mentioned):
- dispatchComplaint, sceneDescription, patientFoundPosition
- chiefComplaint
- onset, provocation, quality, radiation, severity, time (OPQRST)
- symptoms, allergies, medications, pastMedicalHistory, lastOralIntake, events (SAMPLE)
- primaryAssessment, secondaryAssessment
- vitals (array with: timestamp, systolic, diastolic, heartRate, respiratoryRate, oxygenSaturation, bloodGlucose, painScore, gcs)
- interventions (array with: type, description, medicationName, dose, route, response)
- transportMode, transportDestination
- isRefusal, refusalDetails

Remember: Only include data that was actually mentioned. Leave missing fields as null."""

        try:
            message = self.client.messages.create(
                model=settings.ANTHROPIC_MODEL,
                max_tokens=4096,
                system=system_prompt,
                messages=[
                    {"role": "user", "content": user_prompt}
                ]
            )

            # Extract JSON from response
            response_text = message.content[0].text

            # Parse JSON
            json_start = response_text.find('{')
            json_end = response_text.rfind('}') + 1
            if json_start >= 0 and json_end > json_start:
                json_str = response_text[json_start:json_end]
                data = json.loads(json_str)
                return ExtractedFields(**data)
            else:
                logger.error("No JSON found in Claude response")
                return ExtractedFields()

        except Exception as e:
            logger.error(f"Claude extraction error: {e}", exc_info=True)
            return ExtractedFields()

    async def _extract_with_openai(self, transcript: str) -> ExtractedFields:
        """Extract using OpenAI API"""

        system_prompt = """You are an EMS documentation assistant. Extract structured data from voice transcripts.

CRITICAL RULES - NEVER BREAK THESE:
1. ONLY extract information explicitly stated in the transcript
2. NEVER invent or infer clinical data (vitals, meds, procedures, times)
3. If a field is not mentioned, set it to null
4. Preserve exact patient quotes when present
5. Do not make medical interpretations

You must respond with valid JSON only."""

        user_prompt = f"""Extract EMS fields from this transcript and return as JSON:

{transcript}

Include only these fields if explicitly mentioned:
- dispatchComplaint, sceneDescription, patientFoundPosition
- chiefComplaint
- onset, provocation, quality, radiation, severity, time (OPQRST)
- symptoms, allergies, medications, pastMedicalHistory, lastOralIntake, events
- primaryAssessment, secondaryAssessment
- vitals (array), interventions (array)
- transportMode, transportDestination
- isRefusal, refusalDetails

Return ONLY valid JSON. Leave unmentioned fields as null."""

        try:
            response = openai.chat.completions.create(
                model=settings.OPENAI_MODEL,
                messages=[
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_prompt}
                ],
                temperature=0.1,  # Low temperature for consistent extraction
                response_format={"type": "json_object"}
            )

            # Parse response
            json_str = response.choices[0].message.content
            data = json.loads(json_str)

            return ExtractedFields(**data)

        except Exception as e:
            logger.error(f"OpenAI extraction error: {e}", exc_info=True)
            return ExtractedFields()
