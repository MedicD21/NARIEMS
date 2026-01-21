//
//  EMSRun.swift
//  EMSNarrativeBuilder
//
//  Core data model for an EMS run/incident
//

import Foundation
import CoreData

// MARK: - EMS Run Entity
@objc(EMSRun)
public class EMSRun: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID
    @NSManaged public var incidentNumber: String?
    @NSManaged public var createdAt: Date
    @NSManaged public var updatedAt: Date
    @NSManaged public var complaintType: String
    @NSManaged public var templateId: String?

    // Status
    @NSManaged public var status: String // draft, pending_transcription, pending_generation, completed
    @NSManaged public var isOfflineCreated: Bool
    @NSManaged public var needsSync: Bool

    // Audio
    @NSManaged public var audioFileURL: String?
    @NSManaged public var audioRecordedAt: Date?
    @NSManaged public var audioDuration: Double
    @NSManaged public var audioDeleteAt: Date?

    // Transcription
    @NSManaged public var transcriptText: String?
    @NSManaged public var transcriptionMode: String? // on_device, server
    @NSManaged public var transcriptionConfidence: Double
    @NSManaged public var transcribedAt: Date?

    // Structured Fields (relationships)
    @NSManaged public var structuredData: StructuredData?

    // Narrative
    @NSManaged public var narrativeText: String?
    @NSManaged public var narrativeStyle: String? // SOAP, CHART, DCHART, Prose
    @NSManaged public var narrativeLength: String? // short, standard, detailed
    @NSManaged public var narrativeGeneratedAt: Date?
    @NSManaged public var narrativeVersion: Int32

    // Quality
    @NSManaged public var qualityWarnings: Data? // JSON encoded array
    @NSManaged public var lastQualityCheck: Date?

    // Audit
    @NSManaged public var auditLogs: NSSet?
    @NSManaged public var createdBy: String?
    @NSManaged public var lastEditedBy: String?

    // Retention
    @NSManaged public var autoDeleteAt: Date?
    @NSManaged public var isArchived: Bool
}

// MARK: - Structured Data Entity
@objc(StructuredData)
public class StructuredData: NSManagedObject {
    @NSManaged public var id: UUID
    @NSManaged public var run: EMSRun

    // Dispatch & Scene
    @NSManaged public var dispatchComplaint: String?
    @NSManaged public var sceneDescription: String?
    @NSManaged public var patientFoundPosition: String?
    @NSManaged public var sceneAddress: String?

    // Patient Demographics
    @NSManaged public var patientAge: String?
    @NSManaged public var patientSex: String?
    @NSManaged public var patientName: String? // PHI - optional
    @NSManaged public var patientDOB: Date? // PHI - optional

    // HPI (OPQRST)
    @NSManaged public var onset: String?
    @NSManaged public var provocation: String?
    @NSManaged public var quality: String?
    @NSManaged public var radiation: String?
    @NSManaged public var severity: String?
    @NSManaged public var time: String?

    // SAMPLE History
    @NSManaged public var symptoms: String?
    @NSManaged public var allergies: String?
    @NSManaged public var medications: String?
    @NSManaged public var pastMedicalHistory: String?
    @NSManaged public var lastOralIntake: String?
    @NSManaged public var events: String?

    // Assessments
    @NSManaged public var chiefComplaint: String?
    @NSManaged public var primaryAssessment: String?
    @NSManaged public var secondaryAssessment: String?
    @NSManaged public var pertinentNegatives: String?

    // Vitals (relationships)
    @NSManaged public var vitalSets: NSSet?

    // Interventions (relationships)
    @NSManaged public var interventions: NSSet?

    // Transport
    @NSManaged public var transportMode: String?
    @NSManaged public var transportDestination: String?
    @NSManaged public var transportReason: String?
    @NSManaged public var transferOfCare: String?

    // Refusal/AMA
    @NSManaged public var isRefusal: Bool
    @NSManaged public var refusalCapacityAssessment: String?
    @NSManaged public var refusalRisksExplained: String?
    @NSManaged public var refusalAdvisedToCall911: Bool
    @NSManaged public var refusalSignature: String?
    @NSManaged public var refusalWitness: String?
}

// MARK: - Vital Signs Set
@objc(VitalSet)
public class VitalSet: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID
    @NSManaged public var structuredData: StructuredData
    @NSManaged public var timestamp: Date?
    @NSManaged public var timeRecorded: String? // e.g., "14:23"

    @NSManaged public var systolicBP: Int16
    @NSManaged public var diastolicBP: Int16
    @NSManaged public var heartRate: Int16
    @NSManaged public var respiratoryRate: Int16
    @NSManaged public var oxygenSaturation: Int16
    @NSManaged public var temperature: Double
    @NSManaged public var temperatureUnit: String? // F or C
    @NSManaged public var bloodGlucose: Int16
    @NSManaged public var painScore: Int16
    @NSManaged public var gcs: Int16
    @NSManaged public var pupils: String?

    @NSManaged public var notes: String?
    @NSManaged public var wasProvided: Bool // false if not documented
}

// MARK: - Intervention
@objc(Intervention)
public class Intervention: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID
    @NSManaged public var structuredData: StructuredData
    @NSManaged public var timestamp: Date?
    @NSManaged public var timePerformed: String?

    @NSManaged public var type: String // O2, IV, Medication, CPR, Splint, etc.
    @NSManaged public var description: String
    @NSManaged public var details: String? // e.g., "2L NC", "18g L AC"

    // For medications
    @NSManaged public var medicationName: String?
    @NSManaged public var dose: String?
    @NSManaged public var route: String?
    @NSManaged public var wasProvided: Bool

    // Response
    @NSManaged public var response: String?
    @NSManaged public var responseTimestamp: Date?
}

// MARK: - Audit Log
@objc(AuditLog)
public class AuditLog: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID
    @NSManaged public var run: EMSRun
    @NSManaged public var timestamp: Date
    @NSManaged public var action: String // created, edited, generated, copied, exported, deleted
    @NSManaged public var userId: String?
    @NSManaged public var details: String?
    @NSManaged public var ipAddress: String?
}

// MARK: - Sync Queue Item
@objc(SyncQueueItem)
public class SyncQueueItem: NSManagedObject, Identifiable {
    @NSManaged public var id: UUID
    @NSManaged public var runId: UUID
    @NSManaged public var operation: String // transcribe, generateNarrative, extractFields, qualityCheck
    @NSManaged public var payload: Data // JSON encoded
    @NSManaged public var createdAt: Date
    @NSManaged public var attempts: Int16
    @NSManaged public var lastAttemptAt: Date?
    @NSManaged public var error: String?
    @NSManaged public var status: String // pending, processing, completed, failed
}
