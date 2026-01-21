"""
Narrative generation service
Generates EMS narratives with strict guardrails against hallucination
"""

import openai
import logging
from datetime import datetime

from app.core.config import settings
from app.models.schemas import (
    NarrativeGenerationRequest,
    NarrativeGenerationResponse,
    ExtractedFields
)

logger = logging.getLogger(__name__)

class NarrativeGeneratorService:
    """Generate EMS narratives with NO clinical fact hallucination"""

    def __init__(self):
        if settings.ANTHROPIC_API_KEY:
            self.use_claude = True
            from anthropic import Anthropic
            self.client = Anthropic(api_key=settings.ANTHROPIC_API_KEY)
        elif settings.OPENAI_API_KEY:
            self.use_claude = False
            openai.api_key = settings.OPENAI_API_KEY
        else:
            logger.warning("No AI API key configured")

    async def generate(self, request: NarrativeGenerationRequest) -> NarrativeGenerationResponse:
        """
        Generate narrative from structured data

        CRITICAL GUARDRAILS:
        - Never fabricates vitals, meds, procedures, times, findings
        - Inserts [PLACEHOLDER] for missing critical data
        - No diagnosis beyond EMS scope
        - Preserves patient quotes when available

        Args:
            request: Structured data and preferences

        Returns:
            Generated narrative text
        """
        try:
            if self.use_claude:
                narrative = await self._generate_with_claude(request)
            else:
                narrative = await self._generate_with_openai(request)

            # Check for warnings
            warnings = self._check_narrative_warnings(narrative)

            return NarrativeGenerationResponse(
                narrative=narrative,
                style=request.style,
                length=request.length,
                generatedAt=datetime.utcnow().isoformat(),
                warnings=warnings if warnings else None
            )

        except Exception as e:
            logger.error(f"Narrative generation error: {e}", exc_info=True)
            raise Exception(f"Narrative generation failed: {str(e)}")

    async def _generate_with_claude(self, request: NarrativeGenerationRequest) -> str:
        """Generate using Claude (better for instruction adherence)"""

        system_prompt = f"""You are an expert EMS documentation specialist. Generate accurate, defensible ePCR narratives.

CRITICAL GUARDRAILS - NEVER VIOLATE:
1. NEVER invent clinical facts: vitals, medications, procedures, times, ECG findings, exam findings
2. If data is missing, use placeholders: [VITALS NOT PROVIDED], [DOSE NOT DOCUMENTED], etc.
3. Do NOT diagnose beyond EMS scope - document observations only
4. Preserve patient quotes EXACTLY when available
5. Document pertinent negatives when explicitly stated
6. Use professional EMS terminology
7. Format: {request.style}
8. Length: {request.length}

Write in past tense, third person. Be concise but complete."""

        # Build structured data summary
        data_summary = self._build_data_summary(request.structuredData)

        user_prompt = f"""Generate an EMS narrative using ONLY this documented information:

{data_summary}

Format: {request.style}
Length: {request.length}

CRITICAL: Only use information provided above. Insert placeholders for missing critical data.
"""

        if request.transcript and request.includeTranscriptQuotes:
            user_prompt += f"\n\nOriginal transcript for context (preserve patient quotes):\n{request.transcript}\n"

        try:
            message = self.client.messages.create(
                model=settings.ANTHROPIC_MODEL,
                max_tokens=4096,
                system=system_prompt,
                messages=[
                    {"role": "user", "content": user_prompt}
                ],
                temperature=0.3  # Low temperature for consistency
            )

            narrative = message.content[0].text.strip()
            return narrative

        except Exception as e:
            logger.error(f"Claude generation error: {e}", exc_info=True)
            raise

    async def _generate_with_openai(self, request: NarrativeGenerationRequest) -> str:
        """Generate using OpenAI"""

        system_prompt = f"""You are an EMS documentation specialist. Generate accurate ePCR narratives in {request.style} format.

CRITICAL RULES:
1. NEVER invent clinical data (vitals, meds, procedures, times, findings)
2. Use placeholders for missing data: [NOT DOCUMENTED]
3. No diagnosis beyond EMS scope
4. Document observations only
5. Format: {request.style}, Length: {request.length}"""

        data_summary = self._build_data_summary(request.structuredData)

        user_prompt = f"""Generate narrative using ONLY this data:

{data_summary}

Insert placeholders for missing critical information."""

        try:
            response = openai.chat.completions.create(
                model=settings.OPENAI_MODEL,
                messages=[
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_prompt}
                ],
                temperature=0.3
            )

            narrative = response.choices[0].message.content.strip()
            return narrative

        except Exception as e:
            logger.error(f"OpenAI generation error: {e}", exc_info=True)
            raise

    def _build_data_summary(self, data: ExtractedFields) -> str:
        """Build structured summary of available data"""

        summary_parts = []

        # Dispatch & Scene
        if data.dispatchComplaint:
            summary_parts.append(f"Dispatch: {data.dispatchComplaint}")
        if data.sceneDescription:
            summary_parts.append(f"Scene: {data.sceneDescription}")
        if data.patientFoundPosition:
            summary_parts.append(f"Patient found: {data.patientFoundPosition}")

        # Chief Complaint
        if data.chiefComplaint:
            summary_parts.append(f"Chief Complaint: {data.chiefComplaint}")
        else:
            summary_parts.append("Chief Complaint: [NOT DOCUMENTED]")

        # HPI
        hpi_parts = []
        if data.onset:
            hpi_parts.append(f"Onset: {data.onset}")
        if data.provocation:
            hpi_parts.append(f"Provocation: {data.provocation}")
        if data.quality:
            hpi_parts.append(f"Quality: {data.quality}")
        if data.severity:
            hpi_parts.append(f"Severity: {data.severity}")

        if hpi_parts:
            summary_parts.append("HPI: " + "; ".join(hpi_parts))

        # SAMPLE
        sample_parts = []
        if data.allergies:
            sample_parts.append(f"Allergies: {data.allergies}")
        else:
            sample_parts.append("Allergies: [NOT DOCUMENTED]")

        if data.medications:
            sample_parts.append(f"Medications: {data.medications}")
        else:
            sample_parts.append("Medications: [NOT DOCUMENTED]")

        if data.pastMedicalHistory:
            sample_parts.append(f"PMH: {data.pastMedicalHistory}")

        if sample_parts:
            summary_parts.append("SAMPLE: " + "; ".join(sample_parts))

        # Vitals
        if data.vitals:
            for idx, vital in enumerate(data.vitals):
                vital_str = f"Vitals #{idx+1}"
                if vital.timestamp:
                    vital_str += f" [{vital.timestamp}]"
                vital_str += ": "

                vital_parts = []
                if vital.systolic and vital.diastolic:
                    vital_parts.append(f"BP {vital.systolic}/{vital.diastolic}")
                if vital.heartRate:
                    vital_parts.append(f"HR {vital.heartRate}")
                if vital.respiratoryRate:
                    vital_parts.append(f"RR {vital.respiratoryRate}")
                if vital.oxygenSaturation:
                    vital_parts.append(f"SpO2 {vital.oxygenSaturation}%")
                if vital.bloodGlucose:
                    vital_parts.append(f"BGL {vital.bloodGlucose}")
                if vital.painScore is not None:
                    vital_parts.append(f"Pain {vital.painScore}/10")

                if vital_parts:
                    vital_str += ", ".join(vital_parts)
                else:
                    vital_str += "[NO VITALS DOCUMENTED]"

                summary_parts.append(vital_str)
        else:
            summary_parts.append("Vitals: [NOT PROVIDED]")

        # Assessment
        if data.primaryAssessment:
            summary_parts.append(f"Assessment: {data.primaryAssessment}")

        # Interventions
        if data.interventions:
            for intervention in data.interventions:
                interv_str = f"Intervention: {intervention.description}"
                if intervention.medicationName:
                    interv_str += f" - {intervention.medicationName}"
                    if intervention.dose:
                        interv_str += f" {intervention.dose}"
                    else:
                        interv_str += " [DOSE NOT PROVIDED]"
                    if intervention.route:
                        interv_str += f" {intervention.route}"

                if intervention.response:
                    interv_str += f". Response: {intervention.response}"
                else:
                    interv_str += ". [RESPONSE NOT DOCUMENTED]"

                summary_parts.append(interv_str)

        # Transport
        if data.isRefusal:
            summary_parts.append("Patient refused transport/treatment")
            if data.refusalDetails:
                if data.refusalDetails.capacityAssessment:
                    summary_parts.append(f"Capacity: {data.refusalDetails.capacityAssessment}")
                if data.refusalDetails.risksExplained:
                    summary_parts.append(f"Risks: {data.refusalDetails.risksExplained}")
        else:
            if data.transportMode:
                transport_str = f"Transport: {data.transportMode}"
                if data.transportDestination:
                    transport_str += f" to {data.transportDestination}"
                if data.transportReason:
                    transport_str += f" for {data.transportReason}"
                summary_parts.append(transport_str)

        return "\n".join(summary_parts)

    def _check_narrative_warnings(self, narrative: str) -> list:
        """Check narrative for common issues"""
        warnings = []

        placeholders = [
            "[NOT PROVIDED]",
            "[NOT DOCUMENTED]",
            "[DOSE NOT",
            "[VITALS NOT",
            "[TIME NOT"
        ]

        for placeholder in placeholders:
            if placeholder in narrative:
                warnings.append(f"Narrative contains placeholder: {placeholder}")

        return warnings
