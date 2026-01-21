//
//  QualityCheckService.swift
//  EMSNarrativeBuilder
//
//  Performs quality checks on EMS documentation
//

import Foundation
import Combine

class QualityCheckService: ObservableObject {
    // MARK: - Properties
    private let apiClient: APIClient
    @Published var warnings: [QualityWarning] = []
    @Published var isChecking: Bool = false
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Initialization
    init(apiClient: APIClient) {
        self.apiClient = apiClient
    }

    // MARK: - Perform Quality Check
    func performQualityCheck(
        structuredData: ExtractedFields,
        narrative: String?,
        complaintType: ComplaintType,
        useServer: Bool = true
    ) {
        if useServer {
            performServerQualityCheck(
                structuredData: structuredData,
                narrative: narrative,
                complaintType: complaintType
            )
        } else {
            performLocalQualityCheck(
                structuredData: structuredData,
                narrative: narrative,
                complaintType: complaintType
            )
        }
    }

    // MARK: - Server-Based Quality Check
    private func performServerQualityCheck(
        structuredData: ExtractedFields,
        narrative: String?,
        complaintType: ComplaintType
    ) {
        isChecking = true

        let request = QualityCheckRequest(
            structuredData: structuredData,
            narrative: narrative,
            complaintType: complaintType.rawValue
        )

        apiClient.performQualityCheck(runData: request)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                self?.isChecking = false

                switch completion {
                case .failure:
                    // Fallback to local check
                    self?.performLocalQualityCheck(
                        structuredData: structuredData,
                        narrative: narrative,
                        complaintType: complaintType
                    )
                case .finished:
                    break
                }
            } receiveValue: { [weak self] response in
                self?.warnings = response.warnings.map { warningData in
                    QualityWarning(
                        type: QualityWarningType(rawValue: warningData.type) ?? .unclearPhrase,
                        message: warningData.message,
                        severity: QualityWarning.Severity(rawValue: warningData.severity) ?? .warning,
                        field: warningData.field
                    )
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Local Quality Check
    func performLocalQualityCheck(
        structuredData: ExtractedFields,
        narrative: String?,
        complaintType: ComplaintType
    ) {
        isChecking = true
        var newWarnings: [QualityWarning] = []

        // Check for missing vitals
        if structuredData.vitals == nil || structuredData.vitals?.isEmpty == true {
            newWarnings.append(QualityWarning(
                type: .missingVitals,
                message: "No vital signs documented",
                severity: .critical,
                field: "vitals"
            ))
        } else if let vitals = structuredData.vitals, vitals.count == 1 {
            // Check for second set of vitals (required if transported)
            if structuredData.transportMode != nil && structuredData.isRefusal != true {
                newWarnings.append(QualityWarning(
                    type: .missingSecondVitals,
                    message: "Only one set of vitals documented. Second set recommended for transported patients.",
                    severity: .warning,
                    field: "vitals"
                ))
            }
        }

        // Check for intervention responses
        if let interventions = structuredData.interventions {
            for intervention in interventions {
                if intervention.response == nil || intervention.response?.isEmpty == true {
                    newWarnings.append(QualityWarning(
                        type: .noInterventionResponse,
                        message: "Intervention '\(intervention.description)' has no documented response",
                        severity: .warning,
                        field: "interventions"
                    ))
                }

                // Check medication dose
                if intervention.medicationName != nil {
                    if intervention.dose == nil || intervention.dose?.isEmpty == true {
                        newWarnings.append(QualityWarning(
                            type: .missingDose,
                            message: "Medication '\(intervention.medicationName ?? "")' missing dose",
                            severity: .critical,
                            field: "interventions"
                        ))
                    }
                }
            }

            // Check for pain reassessment after analgesia
            let hasAnalgesia = interventions.contains { intervention in
                let analgesics = ["fentanyl", "morphine", "ketorolac", "toradol"]
                return analgesics.contains { intervention.medicationName?.lowercased().contains($0) ?? false }
            }

            if hasAnalgesia && (structuredData.vitals?.count ?? 0) < 2 {
                newWarnings.append(QualityWarning(
                    type: .noPainReassessment,
                    message: "Analgesia administered but no reassessment of pain documented",
                    severity: .warning,
                    field: "vitals"
                ))
            }
        }

        // Check HPI completeness
        let hpiComplete = checkHPICompleteness(structuredData)
        if !hpiComplete {
            newWarnings.append(QualityWarning(
                type: .missingHPI,
                message: "Incomplete HPI (OPQRST). Consider documenting all relevant elements.",
                severity: .info,
                field: "hpi"
            ))
        }

        // Check SAMPLE history
        let sampleComplete = checkSAMPLECompleteness(structuredData)
        if !sampleComplete {
            newWarnings.append(QualityWarning(
                type: .missingSAMPLE,
                message: "Incomplete SAMPLE history. Consider documenting all elements.",
                severity: .info,
                field: "sample"
            ))
        }

        // Check transfer of care (if transported)
        if structuredData.transportMode != nil && structuredData.isRefusal != true {
            if narrative != nil {
                let hasTransferStatement = narrative!.lowercased().contains("transfer of care") ||
                    narrative!.lowercased().contains("report given") ||
                    narrative!.lowercased().contains("transferred care")

                if !hasTransferStatement {
                    newWarnings.append(QualityWarning(
                        type: .noTransferOfCare,
                        message: "No transfer of care statement documented",
                        severity: .warning,
                        field: "transport"
                    ))
                }
            }
        }

        // Check refusal documentation
        if structuredData.isRefusal == true {
            var refusalIssues: [String] = []

            if structuredData.refusalDetails?.capacityAssessment == nil {
                refusalIssues.append("capacity assessment")
            }
            if structuredData.refusalDetails?.risksExplained == nil {
                refusalIssues.append("risks explained")
            }
            if structuredData.refusalDetails?.advisedToCall911 != true {
                refusalIssues.append("advised to call 911")
            }

            if !refusalIssues.isEmpty {
                newWarnings.append(QualityWarning(
                    type: .incompleteRefusal,
                    message: "Refusal documentation incomplete. Missing: \(refusalIssues.joined(separator: ", "))",
                    severity: .critical,
                    field: "refusal"
                ))
            }
        }

        // Check for placeholder text in narrative
        if let narrative = narrative {
            let placeholders = [
                "[NOT PROVIDED]",
                "[NOT DOCUMENTED]",
                "[UNCLEAR",
                "[DOSE NOT",
                "[TIME NOT",
                "[VITALS NOT"
            ]

            for placeholder in placeholders {
                if narrative.contains(placeholder) {
                    newWarnings.append(QualityWarning(
                        type: .unclearPhrase,
                        message: "Narrative contains placeholder: \(placeholder). Review and complete.",
                        severity: .warning,
                        field: nil
                    ))
                    break // Only warn once
                }
            }
        }

        warnings = newWarnings
        isChecking = false
    }

    // MARK: - Completeness Checks
    private func checkHPICompleteness(_ data: ExtractedFields) -> Bool {
        let elements = [
            data.onset,
            data.provocation,
            data.quality,
            data.severity,
            data.time
        ]

        let documentedCount = elements.compactMap { $0 }.count
        return documentedCount >= 3 // At least 3 elements of OPQRST
    }

    private func checkSAMPLECompleteness(_ data: ExtractedFields) -> Bool {
        let elements = [
            data.allergies,
            data.medications,
            data.pastMedicalHistory
        ]

        let documentedCount = elements.compactMap { $0 }.count
        return documentedCount >= 2 // At least 2 elements of SAMPLE
    }

    // MARK: - Clear Warnings
    func clearWarnings() {
        warnings.removeAll()
    }

    // MARK: - Get Warnings by Severity
    func criticalWarnings() -> [QualityWarning] {
        return warnings.filter { $0.severity == .critical }
    }

    func warningLevelWarnings() -> [QualityWarning] {
        return warnings.filter { $0.severity == .warning }
    }

    func infoWarnings() -> [QualityWarning] {
        return warnings.filter { $0.severity == .info }
    }
}
