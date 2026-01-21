//
//  ImageTrendAdapter.swift
//  EMSNarrativeBuilder
//
//  Optional integration adapter for ImageTrend ePCR
//  Modular design - app works without this integration
//

import Foundation
import Combine

/// ImageTrend API configuration
struct ImageTrendConfig {
    let baseURL: String
    let agencyId: String
    let apiKey: String
    let username: String?
    let password: String?
}

/// ImageTrend integration adapter
class ImageTrendAdapter: ObservableObject {
    // MARK: - Properties
    @Published var isConnected: Bool = false
    @Published var lastSyncError: String?

    private let config: ImageTrendConfig?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Initialization
    init(config: ImageTrendConfig? = nil) {
        self.config = config
        if config != nil {
            testConnection()
        }
    }

    // MARK: - Connection Test
    func testConnection() {
        guard let config = config else {
            isConnected = false
            return
        }

        // In production, implement actual ImageTrend API connection test
        // This is a placeholder implementation

        // Example:
        // POST https://api.imagetrend.com/auth/login
        // with credentials, receive session token

        isConnected = false
        lastSyncError = "ImageTrend integration requires agency-specific API credentials"
    }

    // MARK: - Export Narrative
    func exportNarrative(run: EMSRun, completion: @escaping (Result<String, Error>) -> Void) {
        guard let config = config, isConnected else {
            completion(.failure(ImageTrendError.notConnected))
            return
        }

        guard let narrative = run.narrativeText else {
            completion(.failure(ImageTrendError.noNarrative))
            return
        }

        // In production, map EMS run to ImageTrend PCR format
        // This requires agency-specific field mapping

        /*
        Example ImageTrend API call:

        POST /api/v2/pcr
        Headers:
          Authorization: Bearer {token}
          Content-Type: application/json

        Body:
        {
          "agencyId": "{agencyId}",
          "incidentNumber": "{incidentNumber}",
          "narrative": "{narrative}",
          "vitals": [...],
          "medications": [...],
          // ... more fields
        }
        */

        // Placeholder response
        completion(.failure(ImageTrendError.notImplemented))
    }

    // MARK: - Field Mapping
    /// Map EMS Run to ImageTrend PCR format
    private func mapToImageTrendFormat(run: EMSRun) -> [String: Any] {
        var pcr: [String: Any] = [:]

        // Basic info
        pcr["incidentNumber"] = run.incidentNumber ?? run.id.uuidString
        pcr["complaintType"] = run.complaintType
        pcr["narrative"] = run.narrativeText ?? ""

        // Structured data
        if let structuredData = run.structuredData {
            pcr["chiefComplaint"] = structuredData.chiefComplaint

            // Map vitals
            if let vitalSets = structuredData.vitalSets?.allObjects as? [VitalSet] {
                pcr["vitals"] = vitalSets.map { vital in
                    return [
                        "timestamp": vital.timeRecorded ?? "",
                        "systolic": vital.systolicBP,
                        "diastolic": vital.diastolicBP,
                        "heartRate": vital.heartRate,
                        "respiratoryRate": vital.respiratoryRate,
                        "oxygenSaturation": vital.oxygenSaturation,
                        "bloodGlucose": vital.bloodGlucose,
                        "painScore": vital.painScore
                    ]
                }
            }

            // Map interventions
            if let interventions = structuredData.interventions?.allObjects as? [Intervention] {
                pcr["medications"] = interventions.filter { $0.medicationName != nil }.map { intervention in
                    return [
                        "name": intervention.medicationName ?? "",
                        "dose": intervention.dose ?? "[NOT PROVIDED]",
                        "route": intervention.route ?? "",
                        "time": intervention.timePerformed ?? ""
                    ]
                }
            }

            // Transport
            pcr["transportMode"] = structuredData.transportMode
            pcr["destination"] = structuredData.transportDestination
        }

        return pcr
    }

    // MARK: - Copy for Manual Entry
    /// Generate formatted text for copy/paste into ImageTrend
    func generateCopyPasteFormat(run: EMSRun) -> String {
        var output = ""

        // Narrative (clean, no markdown)
        if let narrative = run.narrativeText {
            output += narrative.replacingOccurrences(of: "**", with: "")
            output += "\n\n"
        }

        // Structured data summary
        if let structuredData = run.structuredData {
            output += "--- STRUCTURED DATA ---\n"
            output += "Chief Complaint: \(structuredData.chiefComplaint ?? "[NOT PROVIDED]")\n"

            if let allergies = structuredData.allergies {
                output += "Allergies: \(allergies)\n"
            }

            if let medications = structuredData.medications {
                output += "Medications: \(medications)\n"
            }

            output += "\n"
        }

        return output
    }

    // MARK: - Export Options
    func exportAsJSON(run: EMSRun) -> String? {
        let pcr = mapToImageTrendFormat(run)
        guard let jsonData = try? JSONSerialization.data(withJSONObject: pcr, options: .prettyPrinted),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return nil
        }
        return jsonString
    }

    func exportAsPDF(run: EMSRun) -> Data? {
        // In production, generate PDF using PDFKit
        // This would create a formatted PDF of the narrative
        return nil
    }
}

// MARK: - Errors
enum ImageTrendError: LocalizedError {
    case notConnected
    case noNarrative
    case notImplemented
    case authenticationFailed
    case networkError(String)

    var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Not connected to ImageTrend. Check API configuration."
        case .noNarrative:
            return "No narrative available to export."
        case .notImplemented:
            return "ImageTrend integration requires agency-specific configuration. Contact your administrator."
        case .authenticationFailed:
            return "ImageTrend authentication failed. Check credentials."
        case .networkError(let message):
            return "Network error: \(message)"
        }
    }
}
