//
//  APIClient.swift
//  EMSNarrativeBuilder
//
//  Network client for backend API communication
//

import Foundation
import Combine

enum APIError: LocalizedError {
    case invalidURL
    case networkError(Error)
    case invalidResponse
    case decodingError(Error)
    case serverError(Int, String)
    case unauthorized
    case offline

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid API URL"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .invalidResponse:
            return "Invalid server response"
        case .decodingError(let error):
            return "Failed to decode response: \(error.localizedDescription)"
        case .serverError(let code, let message):
            return "Server error (\(code)): \(message)"
        case .unauthorized:
            return "Unauthorized. Please log in again."
        case .offline:
            return "No network connection. Changes will sync when online."
        }
    }
}

class APIClient: ObservableObject {
    // MARK: - Properties
    private let baseURL: URL
    private let session: URLSession
    private let tokenManager: TokenManager
    @Published var isOnline: Bool = true

    // MARK: - Initialization
    init(baseURL: String, tokenManager: TokenManager) {
        guard let url = URL(string: baseURL) else {
            fatalError("Invalid base URL")
        }
        self.baseURL = url
        self.tokenManager = tokenManager

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 300
        self.session = URLSession(configuration: configuration)

        // Monitor network status
        startNetworkMonitoring()
    }

    // MARK: - Network Monitoring
    private func startNetworkMonitoring() {
        // Simple reachability check (in production, use NWPathMonitor)
        Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.checkNetworkStatus()
        }
    }

    private func checkNetworkStatus() {
        var request = URLRequest(url: baseURL.appendingPathComponent("/health"))
        request.timeoutInterval = 2

        session.dataTask(with: request) { [weak self] _, response, _ in
            DispatchQueue.main.async {
                self?.isOnline = (response as? HTTPURLResponse)?.statusCode == 200
            }
        }.resume()
    }

    // MARK: - Base Request
    private func request<T: Decodable>(
        endpoint: String,
        method: String = "GET",
        body: Data? = nil,
        authenticated: Bool = true
    ) -> AnyPublisher<T, APIError> {
        guard isOnline else {
            return Fail(error: APIError.offline).eraseToAnyPublisher()
        }

        guard let url = URL(string: endpoint, relativeTo: baseURL) else {
            return Fail(error: APIError.invalidURL).eraseToAnyPublisher()
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if authenticated, let token = tokenManager.getAccessToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        if let body = body {
            request.httpBody = body
        }

        return session.dataTaskPublisher(for: request)
            .tryMap { data, response -> Data in
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw APIError.invalidResponse
                }

                switch httpResponse.statusCode {
                case 200...299:
                    return data
                case 401:
                    throw APIError.unauthorized
                default:
                    let message = String(data: data, encoding: .utf8) ?? "Unknown error"
                    throw APIError.serverError(httpResponse.statusCode, message)
                }
            }
            .decode(type: T.self, decoder: JSONDecoder())
            .mapError { error in
                if let apiError = error as? APIError {
                    return apiError
                } else if let decodingError = error as? DecodingError {
                    return APIError.decodingError(decodingError)
                } else {
                    return APIError.networkError(error)
                }
            }
            .eraseToAnyPublisher()
    }

    // MARK: - Transcription
    func transcribeAudio(audioURL: URL) -> AnyPublisher<TranscriptionResult, APIError> {
        guard isOnline else {
            return Fail(error: APIError.offline).eraseToAnyPublisher()
        }

        guard let url = URL(string: "/api/transcribe", relativeTo: baseURL) else {
            return Fail(error: APIError.invalidURL).eraseToAnyPublisher()
        }

        // Create multipart form data
        let boundary = UUID().uuidString
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        if let token = tokenManager.getAccessToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        do {
            let audioData = try Data(contentsOf: audioURL)
            request.httpBody = createMultipartBody(
                boundary: boundary,
                data: audioData,
                filename: audioURL.lastPathComponent,
                mimeType: "audio/m4a"
            )
        } catch {
            return Fail(error: APIError.networkError(error)).eraseToAnyPublisher()
        }

        return session.dataTaskPublisher(for: request)
            .tryMap { data, response -> Data in
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw APIError.invalidResponse
                }

                if httpResponse.statusCode != 200 {
                    let message = String(data: data, encoding: .utf8) ?? "Unknown error"
                    throw APIError.serverError(httpResponse.statusCode, message)
                }

                return data
            }
            .decode(type: TranscriptionResult.self, decoder: JSONDecoder())
            .mapError { error in
                if let apiError = error as? APIError {
                    return apiError
                } else {
                    return APIError.networkError(error)
                }
            }
            .eraseToAnyPublisher()
    }

    // MARK: - Field Extraction
    func extractFields(from transcript: String) -> AnyPublisher<ExtractedFields, APIError> {
        struct Request: Encodable {
            let transcript: String
        }

        let requestBody = Request(transcript: transcript)
        guard let body = try? JSONEncoder().encode(requestBody) else {
            return Fail(error: APIError.networkError(NSError(domain: "", code: -1))).eraseToAnyPublisher()
        }

        return request(endpoint: "/api/extract-fields", method: "POST", body: body)
    }

    // MARK: - Narrative Generation
    func generateNarrative(request: NarrativeGenerationRequest) -> AnyPublisher<NarrativeGenerationResponse, APIError> {
        guard let body = try? JSONEncoder().encode(request) else {
            return Fail(error: APIError.networkError(NSError(domain: "", code: -1))).eraseToAnyPublisher()
        }

        return self.request(endpoint: "/api/generate-narrative", method: "POST", body: body)
    }

    // MARK: - Quality Check
    func performQualityCheck(runData: QualityCheckRequest) -> AnyPublisher<QualityCheckResponse, APIError> {
        guard let body = try? JSONEncoder().encode(runData) else {
            return Fail(error: APIError.networkError(NSError(domain: "", code: -1))).eraseToAnyPublisher()
        }

        return request(endpoint: "/api/quality-check", method: "POST", body: body)
    }

    // MARK: - Helper Methods
    private func createMultipartBody(
        boundary: String,
        data: Data,
        filename: String,
        mimeType: String
    ) -> Data {
        var body = Data()

        let boundaryPrefix = "--\(boundary)\r\n"
        body.append(boundaryPrefix.data(using: .utf8)!)

        body.append("Content-Disposition: form-data; name=\"audio\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n".data(using: .utf8)!)
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        return body
    }
}

// MARK: - Request/Response Models
struct ExtractedFields: Codable {
    let dispatchComplaint: String?
    let sceneDescription: String?
    let patientFoundPosition: String?
    let chiefComplaint: String?

    // HPI (OPQRST)
    let onset: String?
    let provocation: String?
    let quality: String?
    let radiation: String?
    let severity: String?
    let time: String?

    // SAMPLE
    let symptoms: String?
    let allergies: String?
    let medications: String?
    let pastMedicalHistory: String?
    let lastOralIntake: String?
    let events: String?

    // Assessments
    let primaryAssessment: String?
    let secondaryAssessment: String?
    let pertinentNegatives: String?

    // Vitals
    let vitals: [VitalSetData]?

    // Interventions
    let interventions: [InterventionData]?

    // Transport
    let transportMode: String?
    let transportDestination: String?
    let transportReason: String?

    // Refusal
    let isRefusal: Bool?
    let refusalDetails: RefusalData?
}

struct VitalSetData: Codable {
    let timestamp: String?
    let systolic: Int?
    let diastolic: Int?
    let heartRate: Int?
    let respiratoryRate: Int?
    let oxygenSaturation: Int?
    let temperature: Double?
    let bloodGlucose: Int?
    let painScore: Int?
    let gcs: Int?
    let wasProvided: Bool
}

struct InterventionData: Codable {
    let timestamp: String?
    let type: String
    let description: String
    let details: String?
    let medicationName: String?
    let dose: String?
    let route: String?
    let response: String?
    let wasProvided: Bool
}

struct RefusalData: Codable {
    let capacityAssessment: String?
    let risksExplained: String?
    let advisedToCall911: Bool
}

struct NarrativeGenerationRequest: Codable {
    let structuredData: ExtractedFields
    let transcript: String?
    let style: String // SOAP, CHART, DCHART, Prose
    let length: String // short, standard, detailed
    let includeTranscriptQuotes: Bool
}

struct NarrativeGenerationResponse: Codable {
    let narrative: String
    let style: String
    let length: String
    let generatedAt: String
    let warnings: [String]?
}

struct QualityCheckRequest: Codable {
    let structuredData: ExtractedFields
    let narrative: String?
    let complaintType: String
}

struct QualityCheckResponse: Codable {
    let warnings: [QualityWarningData]
    let score: Double?
    let checkedAt: String
}

struct QualityWarningData: Codable {
    let type: String
    let message: String
    let severity: String
    let field: String?
}

// MARK: - Token Manager
class TokenManager {
    private let keychainKey = "api_access_token"

    func getAccessToken() -> String? {
        return KeychainHelper.load(key: keychainKey)
    }

    func saveAccessToken(_ token: String) {
        KeychainHelper.save(key: keychainKey, value: token)
    }

    func clearAccessToken() {
        KeychainHelper.delete(key: keychainKey)
    }
}
