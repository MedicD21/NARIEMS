//
//  EnumTypes.swift
//  EMSNarrativeBuilder
//
//  Enums and type definitions
//

import Foundation

// MARK: - Run Status
enum RunStatus: String, CaseIterable, Codable {
    case draft
    case recording
    case transcribing
    case pendingGeneration = "pending_generation"
    case completed
    case archived
}

// MARK: - Transcription Mode
enum TranscriptionMode: String, CaseIterable, Codable {
    case onDevice = "on_device"
    case server
    case hybrid
}

// MARK: - Narrative Style
enum NarrativeStyle: String, CaseIterable, Codable {
    case soap = "SOAP"
    case chart = "CHART"
    case dchart = "DCHART"
    case prose = "Prose"

    var displayName: String {
        return self.rawValue
    }

    var description: String {
        switch self {
        case .soap:
            return "Subjective, Objective, Assessment, Plan"
        case .chart:
            return "Chief Complaint, History, Assessment, Rx/Treatment"
        case .dchart:
            return "Dispatch, Chief Complaint, History, Assessment, Rx, Transport"
        case .prose:
            return "Narrative paragraph format"
        }
    }
}

// MARK: - Narrative Length
enum NarrativeLength: String, CaseIterable, Codable {
    case short
    case standard
    case detailed

    var description: String {
        switch self {
        case .short:
            return "Concise, essential facts only"
        case .standard:
            return "Standard ePCR documentation"
        case .detailed:
            return "Comprehensive with all details"
        }
    }
}

// MARK: - Complaint Types
enum ComplaintType: String, CaseIterable, Codable {
    case chestPain = "Chest Pain"
    case respiratory = "Respiratory Distress"
    case altered = "Altered Mental Status"
    case trauma = "Trauma"
    case cardiac = "Cardiac Arrest"
    case stroke = "Stroke/CVA"
    case seizure = "Seizure"
    case diabetic = "Diabetic Emergency"
    case overdose = "Overdose/Poisoning"
    case bleeding = "Bleeding/Hemorrhage"
    case obstetric = "Obstetric Emergency"
    case psychiatric = "Psychiatric/Behavioral"
    case environmental = "Environmental Emergency"
    case allergic = "Allergic Reaction"
    case abdominal = "Abdominal Pain"
    case fall = "Fall"
    case assault = "Assault"
    case mvc = "MVC/Trauma"
    case refusal = "Refusal/AMA"
    case other = "Other"
}

// MARK: - Intervention Types
enum InterventionType: String, CaseIterable, Codable {
    case oxygen = "Oxygen Therapy"
    case iv = "IV Access"
    case medication = "Medication"
    case cpr = "CPR"
    case defibrillation = "Defibrillation"
    case airway = "Airway Management"
    case splinting = "Splinting"
    case hemorrhageControl = "Hemorrhage Control"
    case spinalImmobilization = "Spinal Immobilization"
    case positioning = "Patient Positioning"
    case monitoring = "Monitoring"
    case other = "Other"
}

// MARK: - User Role
enum UserRole: String, CaseIterable, Codable {
    case clinician = "Clinician"
    case supervisorQI = "Supervisor/QI"
    case admin = "Admin"

    var permissions: [Permission] {
        switch self {
        case .clinician:
            return [.createRun, .editRun, .viewRun, .copyNarrative]
        case .supervisorQI:
            return [.createRun, .editRun, .viewRun, .copyNarrative, .viewAuditLog, .editTemplates, .viewAllRuns]
        case .admin:
            return Permission.allCases
        }
    }
}

enum Permission: String, CaseIterable, Codable {
    case createRun
    case editRun
    case viewRun
    case deleteRun
    case copyNarrative
    case exportRun
    case viewAuditLog
    case editTemplates
    case viewAllRuns
    case manageUsers
    case manageSettings
}

// MARK: - Quality Warning Types
enum QualityWarningType: String, Codable {
    case missingVitals = "Missing vital signs"
    case missingSecondVitals = "Missing 2nd set of vitals"
    case noInterventionResponse = "No response to intervention documented"
    case noPainReassessment = "No pain reassessment after analgesia"
    case noTransferOfCare = "No transfer-of-care statement"
    case incompleteRefusal = "Incomplete refusal documentation"
    case missingTime = "Missing time documentation"
    case missingDose = "Medication dose not provided"
    case unclearPhrase = "Unclear phrase in transcript"
    case noECGInterpretation = "ECG obtained but not interpreted"
    case missingHPI = "Incomplete HPI (OPQRST)"
    case missingSAMPLE = "Incomplete SAMPLE history"
}

struct QualityWarning: Codable, Identifiable {
    let id: UUID
    let type: QualityWarningType
    let message: String
    let severity: Severity
    let field: String? // field to navigate to
    let timestamp: Date

    enum Severity: String, Codable {
        case critical
        case warning
        case info
    }

    init(type: QualityWarningType, message: String, severity: Severity = .warning, field: String? = nil) {
        self.id = UUID()
        self.type = type
        self.message = message
        self.severity = severity
        self.field = field
        self.timestamp = Date()
    }
}

// MARK: - Audio Recording State
enum RecordingState: String {
    case idle
    case recording
    case paused
    case stopped
}

// MARK: - Sync Status
enum SyncStatus: String, Codable {
    case synced
    case pending
    case syncing
    case error
}
