"""
Quality checker service
Validates EMS documentation completeness and quality
"""

import logging
from typing import List

from app.models.schemas import (
    QualityCheckRequest,
    QualityCheckResponse,
    QualityWarningData
)

logger = logging.getLogger(__name__)

class QualityCheckerService:
    """Check EMS documentation quality"""

    async def check(self, request: QualityCheckRequest) -> QualityCheckResponse:
        """
        Perform comprehensive quality check

        Checks for:
        - Missing vital signs
        - Missing intervention responses
        - Incomplete HPI/SAMPLE
        - Missing transfer of care
        - Refusal documentation issues
        - Placeholder text in narrative

        Args:
            request: Structured data and narrative

        Returns:
            List of quality warnings with severity
        """
        warnings: List[QualityWarningData] = []

        data = request.structuredData

        # Check vitals
        if not data.vitals or len(data.vitals) == 0:
            warnings.append(QualityWarningData(
                type="missing_vitals",
                message="No vital signs documented",
                severity="critical",
                field="vitals"
            ))
        elif len(data.vitals) == 1 and not data.isRefusal:
            warnings.append(QualityWarningData(
                type="missing_second_vitals",
                message="Only one set of vitals documented. Second set recommended for transported patients.",
                severity="warning",
                field="vitals"
            ))

        # Check interventions
        if data.interventions:
            for intervention in data.interventions:
                # Check for response documentation
                if not intervention.response:
                    warnings.append(QualityWarningData(
                        type="no_intervention_response",
                        message=f"Intervention '{intervention.description}' has no documented response",
                        severity="warning",
                        field="interventions"
                    ))

                # Check medication dose
                if intervention.medicationName and not intervention.dose:
                    warnings.append(QualityWarningData(
                        type="missing_dose",
                        message=f"Medication '{intervention.medicationName}' missing dose",
                        severity="critical",
                        field="interventions"
                    ))

            # Check for pain reassessment after analgesia
            analgesics = ["fentanyl", "morphine", "ketorolac", "toradol"]
            has_analgesia = any(
                intervention.medicationName and
                any(analgesic in intervention.medicationName.lower() for analgesic in analgesics)
                for intervention in data.interventions
            )

            if has_analgesia and len(data.vitals or []) < 2:
                warnings.append(QualityWarningData(
                    type="no_pain_reassessment",
                    message="Analgesia administered but no reassessment of pain documented",
                    severity="warning",
                    field="vitals"
                ))

        # Check HPI completeness (OPQRST)
        hpi_fields = [data.onset, data.provocation, data.quality, data.severity, data.time]
        documented_hpi = sum(1 for field in hpi_fields if field)
        if documented_hpi < 3:
            warnings.append(QualityWarningData(
                type="missing_hpi",
                message=f"Incomplete HPI (OPQRST). Only {documented_hpi}/6 elements documented.",
                severity="info",
                field="hpi"
            ))

        # Check SAMPLE completeness
        sample_fields = [data.allergies, data.medications, data.pastMedicalHistory]
        documented_sample = sum(1 for field in sample_fields if field)
        if documented_sample < 2:
            warnings.append(QualityWarningData(
                type="missing_sample",
                message=f"Incomplete SAMPLE history. Only {documented_sample}/3 core elements documented.",
                severity="info",
                field="sample"
            ))

        # Check transfer of care (if transported)
        if data.transportMode and not data.isRefusal:
            if request.narrative:
                transfer_keywords = ["transfer of care", "report given", "transferred care", "handoff"]
                has_transfer = any(keyword in request.narrative.lower() for keyword in transfer_keywords)

                if not has_transfer:
                    warnings.append(QualityWarningData(
                        type="no_transfer_of_care",
                        message="No transfer of care statement documented",
                        severity="warning",
                        field="transport"
                    ))

        # Check refusal documentation
        if data.isRefusal:
            refusal_issues = []

            if not data.refusalDetails or not data.refusalDetails.capacityAssessment:
                refusal_issues.append("capacity assessment")

            if not data.refusalDetails or not data.refusalDetails.risksExplained:
                refusal_issues.append("risks explained")

            if not data.refusalDetails or not data.refusalDetails.advisedToCall911:
                refusal_issues.append("advised to call 911")

            if refusal_issues:
                warnings.append(QualityWarningData(
                    type="incomplete_refusal",
                    message=f"Refusal documentation incomplete. Missing: {', '.join(refusal_issues)}",
                    severity="critical",
                    field="refusal"
                ))

        # Check for placeholder text in narrative
        if request.narrative:
            placeholders = [
                "[NOT PROVIDED]",
                "[NOT DOCUMENTED]",
                "[UNCLEAR",
                "[DOSE NOT",
                "[TIME NOT",
                "[VITALS NOT"
            ]

            for placeholder in placeholders:
                if placeholder in request.narrative:
                    warnings.append(QualityWarningData(
                        type="unclear_phrase",
                        message=f"Narrative contains placeholder: {placeholder}. Review and complete.",
                        severity="warning",
                        field=None
                    ))
                    break  # Only warn once

        # Calculate quality score (0-100)
        total_checks = 10
        passed_checks = total_checks - len([w for w in warnings if w.severity in ["critical", "warning"]])
        score = (passed_checks / total_checks) * 100

        return QualityCheckResponse(
            warnings=warnings,
            score=score
        )
