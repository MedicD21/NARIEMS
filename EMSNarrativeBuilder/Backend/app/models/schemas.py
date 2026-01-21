"""
Pydantic models for request/response validation
"""

from pydantic import BaseModel, Field
from typing import Optional, List
from datetime import datetime
from enum import Enum

# MARK: - Enums
class TranscriptionMode(str, Enum):
    on_device = "on_device"
    server = "server"
    hybrid = "hybrid"

class NarrativeStyle(str, Enum):
    SOAP = "SOAP"
    CHART = "CHART"
    DCHART = "DCHART"
    Prose = "Prose"

class NarrativeLength(str, Enum):
    short = "short"
    standard = "standard"
    detailed = "detailed"

class QualityWarningSeverity(str, Enum):
    critical = "critical"
    warning = "warning"
    info = "info"

# MARK: - Transcription Models
class TranscriptionSegment(BaseModel):
    text: str
    confidence: float
    timestamp: float

class TranscriptionResult(BaseModel):
    text: str
    confidence: float
    mode: TranscriptionMode
    timestamp: str = Field(default_factory=lambda: datetime.utcnow().isoformat())
    segments: Optional[List[TranscriptionSegment]] = None
    language: Optional[str] = "en"

# MARK: - Field Extraction Models
class VitalSetData(BaseModel):
    timestamp: Optional[str] = None
    systolic: Optional[int] = None
    diastolic: Optional[int] = None
    heartRate: Optional[int] = Field(None, alias="heartRate")
    respiratoryRate: Optional[int] = Field(None, alias="respiratoryRate")
    oxygenSaturation: Optional[int] = Field(None, alias="oxygenSaturation")
    temperature: Optional[float] = None
    bloodGlucose: Optional[int] = Field(None, alias="bloodGlucose")
    painScore: Optional[int] = Field(None, alias="painScore")
    gcs: Optional[int] = None
    wasProvided: bool = False

    class Config:
        populate_by_name = True

class InterventionData(BaseModel):
    timestamp: Optional[str] = None
    type: str
    description: str
    details: Optional[str] = None
    medicationName: Optional[str] = Field(None, alias="medicationName")
    dose: Optional[str] = None
    route: Optional[str] = None
    response: Optional[str] = None
    wasProvided: bool = True

    class Config:
        populate_by_name = True

class RefusalData(BaseModel):
    capacityAssessment: Optional[str] = Field(None, alias="capacityAssessment")
    risksExplained: Optional[str] = Field(None, alias="risksExplained")
    advisedToCall911: bool = False

    class Config:
        populate_by_name = True

class ExtractedFields(BaseModel):
    # Dispatch & Scene
    dispatchComplaint: Optional[str] = Field(None, alias="dispatchComplaint")
    sceneDescription: Optional[str] = Field(None, alias="sceneDescription")
    patientFoundPosition: Optional[str] = Field(None, alias="patientFoundPosition")

    # Chief Complaint
    chiefComplaint: Optional[str] = Field(None, alias="chiefComplaint")

    # HPI (OPQRST)
    onset: Optional[str] = None
    provocation: Optional[str] = None
    quality: Optional[str] = None
    radiation: Optional[str] = None
    severity: Optional[str] = None
    time: Optional[str] = None

    # SAMPLE History
    symptoms: Optional[str] = None
    allergies: Optional[str] = None
    medications: Optional[str] = None
    pastMedicalHistory: Optional[str] = Field(None, alias="pastMedicalHistory")
    lastOralIntake: Optional[str] = Field(None, alias="lastOralIntake")
    events: Optional[str] = None

    # Assessment
    primaryAssessment: Optional[str] = Field(None, alias="primaryAssessment")
    secondaryAssessment: Optional[str] = Field(None, alias="secondaryAssessment")
    pertinentNegatives: Optional[str] = Field(None, alias="pertinentNegatives")

    # Vitals
    vitals: Optional[List[VitalSetData]] = None

    # Interventions
    interventions: Optional[List[InterventionData]] = None

    # Transport
    transportMode: Optional[str] = Field(None, alias="transportMode")
    transportDestination: Optional[str] = Field(None, alias="transportDestination")
    transportReason: Optional[str] = Field(None, alias="transportReason")

    # Refusal
    isRefusal: Optional[bool] = Field(None, alias="isRefusal")
    refusalDetails: Optional[RefusalData] = Field(None, alias="refusalDetails")

    class Config:
        populate_by_name = True

class FieldExtractionRequest(BaseModel):
    transcript: str

class FieldExtractionResponse(BaseModel):
    fields: ExtractedFields
    extractedAt: str = Field(default_factory=lambda: datetime.utcnow().isoformat())

# MARK: - Narrative Generation Models
class NarrativeGenerationRequest(BaseModel):
    structuredData: ExtractedFields = Field(..., alias="structuredData")
    transcript: Optional[str] = None
    style: str  # SOAP, CHART, DCHART, Prose
    length: str  # short, standard, detailed
    includeTranscriptQuotes: bool = Field(True, alias="includeTranscriptQuotes")

    class Config:
        populate_by_name = True

class NarrativeGenerationResponse(BaseModel):
    narrative: str
    style: str
    length: str
    generatedAt: str = Field(default_factory=lambda: datetime.utcnow().isoformat())
    warnings: Optional[List[str]] = None

# MARK: - Quality Check Models
class QualityWarningData(BaseModel):
    type: str
    message: str
    severity: str
    field: Optional[str] = None

class QualityCheckRequest(BaseModel):
    structuredData: ExtractedFields = Field(..., alias="structuredData")
    narrative: Optional[str] = None
    complaintType: str = Field(..., alias="complaintType")

    class Config:
        populate_by_name = True

class QualityCheckResponse(BaseModel):
    warnings: List[QualityWarningData]
    score: Optional[float] = None
    checkedAt: str = Field(default_factory=lambda: datetime.utcnow().isoformat())

# MARK: - Error Response
class ErrorResponse(BaseModel):
    detail: str
    timestamp: str = Field(default_factory=lambda: datetime.utcnow().isoformat())
