//
//  NarrativeGenerationService.swift
//  EMSNarrativeBuilder
//
//  Generates EMS narratives with strict guardrails against hallucination
//

import Foundation
import Combine

class NarrativeGenerationService: ObservableObject {
    // MARK: - Properties
    private let apiClient: APIClient
    @Published var isGenerating: Bool = false
    @Published var generatedNarrative: String?
    @Published var generationError: String?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Initialization
    init(apiClient: APIClient) {
        self.apiClient = apiClient
    }

    // MARK: - Generate Narrative
    func generateNarrative(
        structuredData: ExtractedFields,
        transcript: String?,
        style: NarrativeStyle,
        length: NarrativeLength,
        includeQuotes: Bool = true,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        isGenerating = true

        let request = NarrativeGenerationRequest(
            structuredData: structuredData,
            transcript: transcript,
            style: style.rawValue,
            length: length.rawValue,
            includeTranscriptQuotes: includeQuotes
        )

        apiClient.generateNarrative(request: request)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] result in
                self?.isGenerating = false

                switch result {
                case .failure(let error):
                    self?.generationError = error.localizedDescription
                    completion(.failure(error))
                case .finished:
                    break
                }
            } receiveValue: { [weak self] response in
                self?.generatedNarrative = response.narrative
                completion(.success(response.narrative))
            }
            .store(in: &cancellables)
    }

    // MARK: - Offline Fallback: Template-Based Generation
    /// Basic template-based narrative for offline scenarios
    /// Uses strict templates to avoid inventing clinical facts
    func generateNarrativeOffline(
        structuredData: ExtractedFields,
        transcript: String?,
        style: NarrativeStyle,
        length: NarrativeLength
    ) -> String {
        switch style {
        case .soap:
            return generateSOAPNarrative(data: structuredData, transcript: transcript, length: length)
        case .chart:
            return generateCHARTNarrative(data: structuredData, transcript: transcript, length: length)
        case .dchart:
            return generateDCHARTNarrative(data: structuredData, transcript: transcript, length: length)
        case .prose:
            return generateProseNarrative(data: structuredData, transcript: transcript, length: length)
        }
    }

    // MARK: - SOAP Format
    private func generateSOAPNarrative(
        data: ExtractedFields,
        transcript: String?,
        length: NarrativeLength
    ) -> String {
        var narrative = ""

        // Subjective
        narrative += "SUBJECTIVE:\n"
        if let cc = data.chiefComplaint {
            narrative += "Chief Complaint: \(cc)\n"
        } else {
            narrative += "[CHIEF COMPLAINT NOT PROVIDED]\n"
        }

        if let hpi = buildHPI(from: data) {
            narrative += "HPI: \(hpi)\n"
        }

        if let sample = buildSAMPLE(from: data) {
            narrative += "\(sample)\n"
        }

        narrative += "\n"

        // Objective
        narrative += "OBJECTIVE:\n"
        if let vitals = formatVitals(data.vitals) {
            narrative += "Vitals: \(vitals)\n"
        } else {
            narrative += "[VITALS NOT PROVIDED]\n"
        }

        if let assessment = data.primaryAssessment {
            narrative += "Exam: \(assessment)\n"
        }

        narrative += "\n"

        // Assessment
        narrative += "ASSESSMENT:\n"
        narrative += buildAssessment(from: data)
        narrative += "\n"

        // Plan
        narrative += "PLAN:\n"
        narrative += buildPlan(from: data)

        return narrative
    }

    // MARK: - CHART Format
    private func generateCHARTNarrative(
        data: ExtractedFields,
        transcript: String?,
        length: NarrativeLength
    ) -> String {
        var narrative = ""

        // Chief Complaint
        narrative += "Chief Complaint: "
        narrative += data.chiefComplaint ?? "[NOT PROVIDED]"
        narrative += "\n\n"

        // History
        narrative += "History:\n"
        if let hpi = buildHPI(from: data) {
            narrative += hpi + "\n"
        }
        if let sample = buildSAMPLE(from: data) {
            narrative += sample + "\n"
        }
        narrative += "\n"

        // Assessment
        narrative += "Assessment:\n"
        if let vitals = formatVitals(data.vitals) {
            narrative += "Vitals: \(vitals)\n"
        } else {
            narrative += "[VITALS NOT PROVIDED]\n"
        }
        if let exam = data.primaryAssessment {
            narrative += "Physical Exam: \(exam)\n"
        }
        narrative += "\n"

        // Rx/Treatment
        narrative += "Treatment:\n"
        narrative += buildTreatment(from: data)

        return narrative
    }

    // MARK: - DCHART Format
    private func generateDCHARTNarrative(
        data: ExtractedFields,
        transcript: String?,
        length: NarrativeLength
    ) -> String {
        var narrative = ""

        // Dispatch
        narrative += "DISPATCH: "
        narrative += data.dispatchComplaint ?? "[NOT PROVIDED]"
        narrative += "\n\n"

        // Chief Complaint
        narrative += "CHIEF COMPLAINT: "
        narrative += data.chiefComplaint ?? "[NOT PROVIDED]"
        narrative += "\n\n"

        // History
        narrative += "HISTORY:\n"
        if let hpi = buildHPI(from: data) {
            narrative += hpi + "\n"
        }
        if let sample = buildSAMPLE(from: data) {
            narrative += sample + "\n"
        }
        narrative += "\n"

        // Assessment
        narrative += "ASSESSMENT:\n"
        if let vitals = formatVitals(data.vitals) {
            narrative += "Vitals: \(vitals)\n"
        }
        if let exam = data.primaryAssessment {
            narrative += "Exam: \(exam)\n"
        }
        narrative += "\n"

        // Rx
        narrative += "RX/TREATMENT:\n"
        narrative += buildTreatment(from: data)
        narrative += "\n"

        // Transport
        narrative += "TRANSPORT:\n"
        narrative += buildTransport(from: data)

        return narrative
    }

    // MARK: - Prose Format
    private func generateProseNarrative(
        data: ExtractedFields,
        transcript: String?,
        length: NarrativeLength
    ) -> String {
        var narrative = ""

        // Opening
        if let dispatch = data.dispatchComplaint {
            narrative += "EMS dispatched for \(dispatch). "
        }

        if let scene = data.sceneDescription {
            narrative += "Upon arrival, \(scene). "
        }

        if let position = data.patientFoundPosition {
            narrative += "Patient found \(position). "
        }

        // Chief complaint
        if let cc = data.chiefComplaint {
            narrative += "Patient complaining of \(cc). "
        }

        // HPI
        if let hpi = buildHPI(from: data) {
            narrative += hpi + " "
        }

        // Vitals
        if let vitals = formatVitals(data.vitals) {
            narrative += "Initial vital signs: \(vitals). "
        } else {
            narrative += "[VITALS NOT DOCUMENTED] "
        }

        // Assessment
        if let assessment = data.primaryAssessment {
            narrative += "Physical examination revealed \(assessment). "
        }

        // Treatment
        let treatment = buildTreatment(from: data)
        if !treatment.isEmpty && !treatment.contains("[NO INTERVENTIONS DOCUMENTED]") {
            narrative += treatment + " "
        }

        // Transport
        let transport = buildTransport(from: data)
        narrative += transport

        return narrative
    }

    // MARK: - Helper Methods
    private func buildHPI(from data: ExtractedFields) -> String? {
        var components: [String] = []

        if let onset = data.onset {
            components.append("Onset: \(onset)")
        }
        if let provocation = data.provocation {
            components.append("Provocation: \(provocation)")
        }
        if let quality = data.quality {
            components.append("Quality: \(quality)")
        }
        if let radiation = data.radiation {
            components.append("Radiation: \(radiation)")
        }
        if let severity = data.severity {
            components.append("Severity: \(severity)")
        }
        if let time = data.time {
            components.append("Time: \(time)")
        }

        return components.isEmpty ? nil : components.joined(separator: "; ")
    }

    private func buildSAMPLE(from data: ExtractedFields) -> String? {
        var components: [String] = []

        if let allergies = data.allergies {
            components.append("Allergies: \(allergies)")
        } else {
            components.append("Allergies: [NOT DOCUMENTED]")
        }

        if let meds = data.medications {
            components.append("Medications: \(meds)")
        } else {
            components.append("Medications: [NOT DOCUMENTED]")
        }

        if let pmh = data.pastMedicalHistory {
            components.append("PMH: \(pmh)")
        } else {
            components.append("PMH: [NOT DOCUMENTED]")
        }

        return components.isEmpty ? nil : components.joined(separator: "; ")
    }

    private func formatVitals(_ vitals: [VitalSetData]?) -> String? {
        guard let vitalSets = vitals, !vitalSets.isEmpty else {
            return nil
        }

        return vitalSets.enumerated().map { index, vital in
            var parts: [String] = []

            if let time = vital.timestamp {
                parts.append("[\(time)]")
            }

            if let sys = vital.systolic, let dia = vital.diastolic {
                parts.append("BP \(sys)/\(dia)")
            }
            if let hr = vital.heartRate {
                parts.append("HR \(hr)")
            }
            if let rr = vital.respiratoryRate {
                parts.append("RR \(rr)")
            }
            if let spo2 = vital.oxygenSaturation {
                parts.append("SpO2 \(spo2)%")
            }
            if let bg = vital.bloodGlucose {
                parts.append("BGL \(bg)")
            }
            if let pain = vital.painScore {
                parts.append("Pain \(pain)/10")
            }

            return parts.joined(separator: ", ")
        }.joined(separator: "; ")
    }

    private func buildAssessment(from data: ExtractedFields) -> String {
        var assessment = ""

        if let primary = data.primaryAssessment {
            assessment += primary
        } else {
            assessment += "[ASSESSMENT NOT DOCUMENTED]"
        }

        return assessment
    }

    private func buildTreatment(from data: ExtractedFields) -> String {
        guard let interventions = data.interventions, !interventions.isEmpty else {
            return "[NO INTERVENTIONS DOCUMENTED]"
        }

        return interventions.map { intervention in
            var desc = intervention.description

            if let details = intervention.details {
                desc += " (\(details))"
            }

            if let med = intervention.medicationName {
                desc += ": \(med)"
                if let dose = intervention.dose {
                    desc += " \(dose)"
                } else {
                    desc += " [DOSE NOT PROVIDED]"
                }
                if let route = intervention.route {
                    desc += " \(route)"
                }
            }

            if let response = intervention.response {
                desc += ". Response: \(response)"
            } else {
                desc += ". [RESPONSE NOT DOCUMENTED]"
            }

            return desc
        }.joined(separator: "; ")
    }

    private func buildTransport(from data: ExtractedFields) -> String {
        var transport = ""

        if data.isRefusal == true {
            transport += "Patient refused further treatment/transport. "

            if let capacity = data.refusalDetails?.capacityAssessment {
                transport += "Capacity: \(capacity). "
            } else {
                transport += "[CAPACITY ASSESSMENT NOT DOCUMENTED] "
            }

            if let risks = data.refusalDetails?.risksExplained {
                transport += "Risks explained: \(risks). "
            } else {
                transport += "[RISKS NOT DOCUMENTED] "
            }

            if data.refusalDetails?.advisedToCall911 == true {
                transport += "Advised to call 911 if symptoms worsen. "
            }
        } else {
            if let mode = data.transportMode {
                transport += "Transported via \(mode) "
            } else {
                transport += "Transported "
            }

            if let destination = data.transportDestination {
                transport += "to \(destination)"
            }

            if let reason = data.transportReason {
                transport += " for \(reason)"
            }

            transport += ". "
        }

        return transport
    }
}
