//
//  TranscriptionService.swift
//  EMSNarrativeBuilder
//
//  Handles both on-device (Speech framework) and server-based transcription
//

import Foundation
import Speech
import Combine

class TranscriptionService: ObservableObject {
    // MARK: - Published Properties
    @Published var transcriptionText: String = ""
    @Published var isTranscribing: Bool = false
    @Published var transcriptionError: TranscriptionError?
    @Published var confidence: Double = 0
    @Published var mode: TranscriptionMode = .onDevice

    // MARK: - Private Properties
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let apiClient: APIClient
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Configuration
    private let maxAudioFileSizeMB: Double = 50 // Max size for server upload
    private let autoDeleteAudioAfterTranscription: Bool

    // MARK: - Errors
    enum TranscriptionError: LocalizedError {
        case permissionDenied
        case recognizerNotAvailable
        case audioFileNotFound
        case audioFileTooLarge
        case serverError(String)
        case networkError
        case transcriptionFailed(String)

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return "Speech recognition permission denied"
            case .recognizerNotAvailable:
                return "Speech recognizer not available for this locale"
            case .audioFileNotFound:
                return "Audio file not found"
            case .audioFileTooLarge:
                return "Audio file too large for upload"
            case .serverError(let message):
                return "Server error: \(message)"
            case .networkError:
                return "Network error. Will retry when online."
            case .transcriptionFailed(let reason):
                return "Transcription failed: \(reason)"
            }
        }
    }

    // MARK: - Initialization
    init(apiClient: APIClient, autoDeleteAudio: Bool = false) {
        self.apiClient = apiClient
        self.autoDeleteAudioAfterTranscription = autoDeleteAudio
    }

    // MARK: - Permission
    func requestPermission(completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                switch status {
                case .authorized:
                    completion(true)
                case .denied, .restricted, .notDetermined:
                    self.transcriptionError = .permissionDenied
                    completion(false)
                @unknown default:
                    completion(false)
                }
            }
        }
    }

    func checkPermission() -> Bool {
        return SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    // MARK: - Main Transcription Interface
    func transcribe(
        audioURL: URL,
        mode: TranscriptionMode,
        completion: @escaping (Result<TranscriptionResult, TranscriptionError>) -> Void
    ) {
        self.mode = mode

        switch mode {
        case .onDevice:
            transcribeOnDevice(audioURL: audioURL, completion: completion)
        case .server:
            transcribeOnServer(audioURL: audioURL, completion: completion)
        case .hybrid:
            // Try on-device first, fallback to server if confidence is low
            transcribeOnDevice(audioURL: audioURL) { [weak self] result in
                switch result {
                case .success(let transcription):
                    if transcription.confidence > 0.7 {
                        completion(.success(transcription))
                    } else {
                        // Low confidence, try server
                        self?.transcribeOnServer(audioURL: audioURL, completion: completion)
                    }
                case .failure:
                    // On-device failed, try server
                    self?.transcribeOnServer(audioURL: audioURL, completion: completion)
                }
            }
        }
    }

    // MARK: - On-Device Transcription
    private func transcribeOnDevice(
        audioURL: URL,
        completion: @escaping (Result<TranscriptionResult, TranscriptionError>) -> Void
    ) {
        guard checkPermission() else {
            completion(.failure(.permissionDenied))
            return
        }

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            completion(.failure(.recognizerNotAvailable))
            return
        }

        guard FileManager.default.fileExists(atPath: audioURL.path) else {
            completion(.failure(.audioFileNotFound))
            return
        }

        isTranscribing = true

        let request = SFSpeechURLRecognitionRequest(url: audioURL)
        request.shouldReportPartialResults = false
        request.taskHint = .dictation

        // iOS 13+: add context for medical terminology
        if #available(iOS 13, *) {
            request.contextualStrings = getMedicalContextStrings()
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self = self else { return }

            if let error = error {
                self.isTranscribing = false
                completion(.failure(.transcriptionFailed(error.localizedDescription)))
                return
            }

            if let result = result {
                if result.isFinal {
                    let transcription = TranscriptionResult(
                        text: result.bestTranscription.formattedString,
                        confidence: self.calculateConfidence(from: result),
                        mode: .onDevice,
                        timestamp: Date(),
                        segments: result.bestTranscription.segments.map { segment in
                            TranscriptionSegment(
                                text: segment.substring,
                                confidence: segment.confidence,
                                timestamp: segment.timestamp
                            )
                        }
                    )

                    self.transcriptionText = transcription.text
                    self.confidence = transcription.confidence
                    self.isTranscribing = false

                    completion(.success(transcription))
                }
            }
        }
    }

    // MARK: - Server-Based Transcription
    private func transcribeOnServer(
        audioURL: URL,
        completion: @escaping (Result<TranscriptionResult, TranscriptionError>) -> Void
    ) {
        guard FileManager.default.fileExists(atPath: audioURL.path) else {
            completion(.failure(.audioFileNotFound))
            return
        }

        // Check file size
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: audioURL.path)
            let fileSize = (attributes[.size] as? NSNumber)?.doubleValue ?? 0
            let fileSizeMB = fileSize / (1024 * 1024)

            if fileSizeMB > maxAudioFileSizeMB {
                completion(.failure(.audioFileTooLarge))
                return
            }
        } catch {
            completion(.failure(.audioFileNotFound))
            return
        }

        isTranscribing = true

        // Upload and transcribe
        apiClient.transcribeAudio(audioURL: audioURL)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completionResult in
                self?.isTranscribing = false

                switch completionResult {
                case .failure(let error):
                    if case APIError.networkError = error {
                        completion(.failure(.networkError))
                    } else {
                        completion(.failure(.serverError(error.localizedDescription)))
                    }
                case .finished:
                    break
                }
            } receiveValue: { [weak self] result in
                self?.transcriptionText = result.text
                self?.confidence = result.confidence

                completion(.success(result))
            }
            .store(in: &cancellables)
    }

    // MARK: - Medical Context Strings
    private func getMedicalContextStrings() -> [String] {
        // Common EMS/medical terms to improve recognition accuracy
        return [
            // Vital signs
            "systolic", "diastolic", "blood pressure", "heart rate", "respiratory rate",
            "oxygen saturation", "SpO2", "pulse oximetry", "capnography", "ETCO2",
            "blood glucose", "BGL", "GCS", "Glasgow Coma Scale",

            // Medications
            "epinephrine", "nitroglycerin", "aspirin", "morphine", "fentanyl",
            "naloxone", "Narcan", "albuterol", "atropine", "amiodarone",
            "adenosine", "D50", "dextrose", "normal saline", "lactated ringers",

            // Procedures
            "intravenous", "IV", "IO", "intraosseous", "intubation", "supraglottic",
            "i-gel", "King airway", "BVM", "bag valve mask", "CPR", "defibrillation",
            "cardioversion", "12-lead ECG", "EKG",

            // Assessment
            "OPQRST", "SAMPLE", "chief complaint", "HPI", "history of present illness",
            "HEENT", "JVD", "jugular venous distention", "crackles", "rales", "wheezing",
            "tachycardia", "bradycardia", "tachypnea", "dyspnea",

            // Findings
            "agonal respirations", "cyanosis", "diaphoretic", "altered mental status",
            "AMS", "GCS", "PEARL", "pupils equal and reactive to light",
            "A&Ox3", "alert and oriented times three",

            // Protocols
            "AMA", "against medical advice", "refusal", "DNR", "do not resuscitate",
            "ROSC", "return of spontaneous circulation", "ALS", "BLS"
        ]
    }

    // MARK: - Helper Methods
    private func calculateConfidence(from result: SFSpeechRecognitionResult) -> Double {
        let segments = result.bestTranscription.segments
        guard !segments.isEmpty else { return 0 }

        let totalConfidence = segments.reduce(0.0) { $0 + Double($1.confidence) }
        return totalConfidence / Double(segments.count)
    }
}

// MARK: - Transcription Result
struct TranscriptionResult: Codable {
    let text: String
    let confidence: Double
    let mode: TranscriptionMode
    let timestamp: Date
    let segments: [TranscriptionSegment]?
    let language: String?

    init(
        text: String,
        confidence: Double,
        mode: TranscriptionMode,
        timestamp: Date,
        segments: [TranscriptionSegment]? = nil,
        language: String? = "en"
    ) {
        self.text = text
        self.confidence = confidence
        self.mode = mode
        self.timestamp = timestamp
        self.segments = segments
        self.language = language
    }
}

struct TranscriptionSegment: Codable {
    let text: String
    let confidence: Float
    let timestamp: TimeInterval
}
