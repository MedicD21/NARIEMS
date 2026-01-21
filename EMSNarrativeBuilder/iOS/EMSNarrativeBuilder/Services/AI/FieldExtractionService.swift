//
//  FieldExtractionService.swift
//  EMSNarrativeBuilder
//
//  Extracts structured fields from transcript WITHOUT inventing facts
//

import Foundation
import Combine

class FieldExtractionService: ObservableObject {
    // MARK: - Properties
    private let apiClient: APIClient
    @Published var isExtracting: Bool = false
    @Published var extractionError: String?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Initialization
    init(apiClient: APIClient) {
        self.apiClient = apiClient
    }

    // MARK: - Extract Fields
    func extractFields(
        from transcript: String,
        completion: @escaping (Result<ExtractedFields, Error>) -> Void
    ) {
        guard !transcript.isEmpty else {
            completion(.success(ExtractedFields.empty()))
            return
        }

        isExtracting = true

        apiClient.extractFields(from: transcript)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] result in
                self?.isExtracting = false

                switch result {
                case .failure(let error):
                    self?.extractionError = error.localizedDescription
                    completion(.failure(error))
                case .finished:
                    break
                }
            } receiveValue: { fields in
                completion(.success(fields))
            }
            .store(in: &cancellables)
    }

    // MARK: - Local Extraction (Fallback)
    /// Basic pattern matching for offline scenarios
    /// CRITICAL: Only extracts explicitly stated information, never invents
    func extractFieldsLocally(from transcript: String) -> ExtractedFields {
        let lowercased = transcript.lowercased()

        // This is a simplified version - production would use more sophisticated NLP
        // but still with strict rules to never hallucinate

        var fields = ExtractedFields.empty()

        // Extract chief complaint (look for common patterns)
        fields = fields.with(chiefComplaint: extractChiefComplaint(from: lowercased))

        // Extract vitals (only if explicitly mentioned with numbers)
        fields = fields.with(vitals: extractVitals(from: transcript))

        // Extract patient position
        if let position = extractPosition(from: lowercased) {
            fields = fields.with(patientFoundPosition: position)
        }

        // Extract age/sex if mentioned
        // ... additional pattern matching ...

        return fields
    }

    // MARK: - Pattern Extraction Helpers
    private func extractChiefComplaint(from text: String) -> String? {
        let patterns = [
            "chief complaint",
            "complaining of",
            "c/c",
            "presenting with"
        ]

        for pattern in patterns {
            if let range = text.range(of: pattern) {
                let afterPattern = String(text[range.upperBound...])
                let sentence = afterPattern.components(separatedBy: ".").first?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let sentence = sentence, !sentence.isEmpty {
                    return sentence
                }
            }
        }

        return nil
    }

    private func extractVitals(from text: String) -> [VitalSetData]? {
        // Look for patterns like "BP 120/80" or "heart rate 85"
        // Only extract if clearly stated, otherwise return nil

        var vitals: [VitalSetData] = []

        // Blood pressure pattern
        let bpPattern = #"(?:bp|blood pressure)[\s:]+(\d{2,3})/(\d{2,3})"#
        if let regex = try? NSRegularExpression(pattern: bpPattern, options: .caseInsensitive) {
            let nsString = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsString.length))

            for match in matches {
                if match.numberOfRanges >= 3 {
                    let systolic = Int(nsString.substring(with: match.range(at: 1)))
                    let diastolic = Int(nsString.substring(with: match.range(at: 2)))

                    var vital = VitalSetData.empty()
                    vital = vital.with(systolic: systolic, diastolic: diastolic)
                    vitals.append(vital)
                }
            }
        }

        // Heart rate pattern
        let hrPattern = #"(?:hr|heart rate|pulse)[\s:]+(\d{2,3})"#
        if let regex = try? NSRegularExpression(pattern: hrPattern, options: .caseInsensitive) {
            let nsString = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsString.length))

            if let match = matches.first, match.numberOfRanges >= 2 {
                let hr = Int(nsString.substring(with: match.range(at: 1)))
                if vitals.isEmpty {
                    var vital = VitalSetData.empty()
                    vital = vital.with(heartRate: hr)
                    vitals.append(vital)
                } else {
                    vitals[0] = vitals[0].with(heartRate: hr)
                }
            }
        }

        return vitals.isEmpty ? nil : vitals
    }

    private func extractPosition(from text: String) -> String? {
        let positions = [
            "supine", "prone", "sitting", "standing", "lying down",
            "seated", "on the ground", "on the floor", "in bed"
        ]

        for position in positions {
            if text.contains(position) {
                return position
            }
        }

        return nil
    }
}

// MARK: - ExtractedFields Extensions
extension ExtractedFields {
    static func empty() -> ExtractedFields {
        return ExtractedFields(
            dispatchComplaint: nil,
            sceneDescription: nil,
            patientFoundPosition: nil,
            chiefComplaint: nil,
            onset: nil,
            provocation: nil,
            quality: nil,
            radiation: nil,
            severity: nil,
            time: nil,
            symptoms: nil,
            allergies: nil,
            medications: nil,
            pastMedicalHistory: nil,
            lastOralIntake: nil,
            events: nil,
            primaryAssessment: nil,
            secondaryAssessment: nil,
            pertinentNegatives: nil,
            vitals: nil,
            interventions: nil,
            transportMode: nil,
            transportDestination: nil,
            transportReason: nil,
            isRefusal: nil,
            refusalDetails: nil
        )
    }

    func with(chiefComplaint: String?) -> ExtractedFields {
        return ExtractedFields(
            dispatchComplaint: self.dispatchComplaint,
            sceneDescription: self.sceneDescription,
            patientFoundPosition: self.patientFoundPosition,
            chiefComplaint: chiefComplaint,
            onset: self.onset,
            provocation: self.provocation,
            quality: self.quality,
            radiation: self.radiation,
            severity: self.severity,
            time: self.time,
            symptoms: self.symptoms,
            allergies: self.allergies,
            medications: self.medications,
            pastMedicalHistory: self.pastMedicalHistory,
            lastOralIntake: self.lastOralIntake,
            events: self.events,
            primaryAssessment: self.primaryAssessment,
            secondaryAssessment: self.secondaryAssessment,
            pertinentNegatives: self.pertinentNegatives,
            vitals: self.vitals,
            interventions: self.interventions,
            transportMode: self.transportMode,
            transportDestination: self.transportDestination,
            transportReason: self.transportReason,
            isRefusal: self.isRefusal,
            refusalDetails: self.refusalDetails
        )
    }

    func with(vitals: [VitalSetData]?) -> ExtractedFields {
        return ExtractedFields(
            dispatchComplaint: self.dispatchComplaint,
            sceneDescription: self.sceneDescription,
            patientFoundPosition: self.patientFoundPosition,
            chiefComplaint: self.chiefComplaint,
            onset: self.onset,
            provocation: self.provocation,
            quality: self.quality,
            radiation: self.radiation,
            severity: self.severity,
            time: self.time,
            symptoms: self.symptoms,
            allergies: self.allergies,
            medications: self.medications,
            pastMedicalHistory: self.pastMedicalHistory,
            lastOralIntake: self.lastOralIntake,
            events: self.events,
            primaryAssessment: self.primaryAssessment,
            secondaryAssessment: self.secondaryAssessment,
            pertinentNegatives: self.pertinentNegatives,
            vitals: vitals,
            interventions: self.interventions,
            transportMode: self.transportMode,
            transportDestination: self.transportDestination,
            transportReason: self.transportReason,
            isRefusal: self.isRefusal,
            refusalDetails: self.refusalDetails
        )
    }

    func with(patientFoundPosition: String?) -> ExtractedFields {
        return ExtractedFields(
            dispatchComplaint: self.dispatchComplaint,
            sceneDescription: self.sceneDescription,
            patientFoundPosition: patientFoundPosition,
            chiefComplaint: self.chiefComplaint,
            onset: self.onset,
            provocation: self.provocation,
            quality: self.quality,
            radiation: self.radiation,
            severity: self.severity,
            time: self.time,
            symptoms: self.symptoms,
            allergies: self.allergies,
            medications: self.medications,
            pastMedicalHistory: self.pastMedicalHistory,
            lastOralIntake: self.lastOralIntake,
            events: self.events,
            primaryAssessment: self.primaryAssessment,
            secondaryAssessment: self.secondaryAssessment,
            pertinentNegatives: self.pertinentNegatives,
            vitals: self.vitals,
            interventions: self.interventions,
            transportMode: self.transportMode,
            transportDestination: self.transportDestination,
            transportReason: self.transportReason,
            isRefusal: self.isRefusal,
            refusalDetails: self.refusalDetails
        )
    }
}

extension VitalSetData {
    static func empty() -> VitalSetData {
        return VitalSetData(
            timestamp: nil,
            systolic: nil,
            diastolic: nil,
            heartRate: nil,
            respiratoryRate: nil,
            oxygenSaturation: nil,
            temperature: nil,
            bloodGlucose: nil,
            painScore: nil,
            gcs: nil,
            wasProvided: false
        )
    }

    func with(systolic: Int?, diastolic: Int?) -> VitalSetData {
        return VitalSetData(
            timestamp: self.timestamp,
            systolic: systolic,
            diastolic: diastolic,
            heartRate: self.heartRate,
            respiratoryRate: self.respiratoryRate,
            oxygenSaturation: self.oxygenSaturation,
            temperature: self.temperature,
            bloodGlucose: self.bloodGlucose,
            painScore: self.painScore,
            gcs: self.gcs,
            wasProvided: true
        )
    }

    func with(heartRate: Int?) -> VitalSetData {
        return VitalSetData(
            timestamp: self.timestamp,
            systolic: self.systolic,
            diastolic: self.diastolic,
            heartRate: heartRate,
            respiratoryRate: self.respiratoryRate,
            oxygenSaturation: self.oxygenSaturation,
            temperature: self.temperature,
            bloodGlucose: self.bloodGlucose,
            painScore: self.painScore,
            gcs: self.gcs,
            wasProvided: true
        )
    }
}
