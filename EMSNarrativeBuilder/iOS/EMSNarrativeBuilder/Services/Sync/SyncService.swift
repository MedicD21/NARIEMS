//
//  SyncService.swift
//  EMSNarrativeBuilder
//
//  Handles offline-first sync queue and conflict resolution
//

import Foundation
import Combine
import CoreData

class SyncService: ObservableObject {
    // MARK: - Properties
    private let apiClient: APIClient
    private let persistenceController: PersistenceController
    @Published var isSyncing: Bool = false
    @Published var pendingSyncCount: Int = 0
    @Published var lastSyncDate: Date?
    private var cancellables = Set<AnyCancellable>()
    private var syncTimer: Timer?

    // MARK: - Initialization
    init(apiClient: APIClient, persistenceController: PersistenceController) {
        self.apiClient = apiClient
        self.persistenceController = persistenceController
        self.updatePendingSyncCount()

        // Observe network status
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(networkStatusChanged),
            name: NSNotification.Name("NetworkStatusChanged"),
            object: nil
        )

        // Start periodic sync timer
        startPeriodicSync()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        syncTimer?.invalidate()
    }

    // MARK: - Periodic Sync
    private func startPeriodicSync() {
        // Sync every 5 minutes when online
        syncTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            self?.syncAll()
        }
    }

    @objc private func networkStatusChanged() {
        if apiClient.isOnline {
            syncAll()
        }
    }

    // MARK: - Queue Operations
    func queueTranscription(run: EMSRun, audioURL: URL) {
        guard let audioData = try? Data(contentsOf: audioURL) else { return }

        let payload: [String: Any] = [
            "runId": run.id.uuidString,
            "audioURL": audioURL.absoluteString
        ]

        guard let payloadData = try? JSONSerialization.data(withJSONObject: payload) else { return }

        let item = SyncQueueItem(context: persistenceController.viewContext)
        item.id = UUID()
        item.runId = run.id
        item.operation = "transcribe"
        item.payload = payloadData
        item.createdAt = Date()
        item.attempts = 0
        item.status = "pending"

        run.needsSync = true
        persistenceController.save()
        updatePendingSyncCount()

        // Try immediate sync if online
        if apiClient.isOnline {
            syncTranscription(item: item)
        }
    }

    func queueFieldExtraction(run: EMSRun, transcript: String) {
        let payload: [String: Any] = [
            "runId": run.id.uuidString,
            "transcript": transcript
        ]

        guard let payloadData = try? JSONSerialization.data(withJSONObject: payload) else { return }

        let item = SyncQueueItem(context: persistenceController.viewContext)
        item.id = UUID()
        item.runId = run.id
        item.operation = "extractFields"
        item.payload = payloadData
        item.createdAt = Date()
        item.attempts = 0
        item.status = "pending"

        run.needsSync = true
        persistenceController.save()
        updatePendingSyncCount()

        // Try immediate sync if online
        if apiClient.isOnline {
            syncFieldExtraction(item: item)
        }
    }

    func queueNarrativeGeneration(run: EMSRun, request: NarrativeGenerationRequest) {
        guard let payloadData = try? JSONEncoder().encode(request) else { return }

        let item = SyncQueueItem(context: persistenceController.viewContext)
        item.id = UUID()
        item.runId = run.id
        item.operation = "generateNarrative"
        item.payload = payloadData
        item.createdAt = Date()
        item.attempts = 0
        item.status = "pending"

        run.needsSync = true
        persistenceController.save()
        updatePendingSyncCount()

        // Try immediate sync if online
        if apiClient.isOnline {
            syncNarrativeGeneration(item: item)
        }
    }

    func queueQualityCheck(run: EMSRun, request: QualityCheckRequest) {
        guard let payloadData = try? JSONEncoder().encode(request) else { return }

        let item = SyncQueueItem(context: persistenceController.viewContext)
        item.id = UUID()
        item.runId = run.id
        item.operation = "qualityCheck"
        item.payload = payloadData
        item.createdAt = Date()
        item.attempts = 0
        item.status = "pending"

        persistenceController.save()
        updatePendingSyncCount()

        // Try immediate sync if online
        if apiClient.isOnline {
            syncQualityCheck(item: item)
        }
    }

    // MARK: - Sync All
    func syncAll() {
        guard apiClient.isOnline, !isSyncing else { return }

        isSyncing = true
        let pendingItems = persistenceController.fetchPendingSyncItems()

        guard !pendingItems.isEmpty else {
            isSyncing = false
            return
        }

        for item in pendingItems {
            // Skip if too many attempts
            if item.attempts >= 5 {
                item.status = "failed"
                continue
            }

            item.status = "processing"
            item.attempts += 1
            item.lastAttemptAt = Date()

            switch item.operation {
            case "transcribe":
                syncTranscription(item: item)
            case "extractFields":
                syncFieldExtraction(item: item)
            case "generateNarrative":
                syncNarrativeGeneration(item: item)
            case "qualityCheck":
                syncQualityCheck(item: item)
            default:
                item.status = "failed"
                item.error = "Unknown operation"
            }
        }

        persistenceController.save()
        updatePendingSyncCount()
        lastSyncDate = Date()
        isSyncing = false
    }

    // MARK: - Sync Individual Operations
    private func syncTranscription(item: SyncQueueItem) {
        guard let payload = try? JSONSerialization.jsonObject(with: item.payload) as? [String: Any],
              let audioURLString = payload["audioURL"] as? String,
              let audioURL = URL(string: audioURLString) else {
            item.status = "failed"
            item.error = "Invalid payload"
            return
        }

        apiClient.transcribeAudio(audioURL: audioURL)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                switch completion {
                case .failure(let error):
                    item.status = "failed"
                    item.error = error.localizedDescription
                case .finished:
                    item.status = "completed"

                    // Update run
                    if let run = self?.fetchRun(id: item.runId) {
                        run.needsSync = false
                        run.status = RunStatus.transcribing.rawValue
                    }
                }

                self?.persistenceController.save()
                self?.updatePendingSyncCount()
            } receiveValue: { [weak self] result in
                // Update run with transcription
                if let run = self?.fetchRun(id: item.runId) {
                    run.transcriptText = result.text
                    run.transcriptionConfidence = result.confidence
                    run.transcribedAt = Date()
                    run.transcriptionMode = result.mode.rawValue
                    self?.persistenceController.save()
                }
            }
            .store(in: &cancellables)
    }

    private func syncFieldExtraction(item: SyncQueueItem) {
        guard let payload = try? JSONSerialization.jsonObject(with: item.payload) as? [String: Any],
              let transcript = payload["transcript"] as? String else {
            item.status = "failed"
            item.error = "Invalid payload"
            return
        }

        apiClient.extractFields(from: transcript)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                switch completion {
                case .failure(let error):
                    item.status = "failed"
                    item.error = error.localizedDescription
                case .finished:
                    item.status = "completed"
                }

                self?.persistenceController.save()
                self?.updatePendingSyncCount()
            } receiveValue: { [weak self] fields in
                // Update run structured data
                if let run = self?.fetchRun(id: item.runId),
                   let structuredData = run.structuredData {
                    self?.updateStructuredData(structuredData, with: fields)
                    run.needsSync = false
                    self?.persistenceController.save()
                }
            }
            .store(in: &cancellables)
    }

    private func syncNarrativeGeneration(item: SyncQueueItem) {
        guard let request = try? JSONDecoder().decode(NarrativeGenerationRequest.self, from: item.payload) else {
            item.status = "failed"
            item.error = "Invalid payload"
            return
        }

        apiClient.generateNarrative(request: request)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                switch completion {
                case .failure(let error):
                    item.status = "failed"
                    item.error = error.localizedDescription
                case .finished:
                    item.status = "completed"
                }

                self?.persistenceController.save()
                self?.updatePendingSyncCount()
            } receiveValue: { [weak self] response in
                // Update run with narrative
                if let run = self?.fetchRun(id: item.runId) {
                    run.narrativeText = response.narrative
                    run.narrativeGeneratedAt = Date()
                    run.status = RunStatus.completed.rawValue
                    run.needsSync = false
                    self?.persistenceController.save()
                }
            }
            .store(in: &cancellables)
    }

    private func syncQualityCheck(item: SyncQueueItem) {
        guard let request = try? JSONDecoder().decode(QualityCheckRequest.self, from: item.payload) else {
            item.status = "failed"
            item.error = "Invalid payload"
            return
        }

        apiClient.performQualityCheck(runData: request)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                switch completion {
                case .failure(let error):
                    item.status = "failed"
                    item.error = error.localizedDescription
                case .finished:
                    item.status = "completed"
                }

                self?.persistenceController.save()
                self?.updatePendingSyncCount()
            } receiveValue: { [weak self] response in
                // Update run with quality warnings
                if let run = self?.fetchRun(id: item.runId) {
                    let warnings = response.warnings.map { warningData in
                        QualityWarning(
                            type: QualityWarningType(rawValue: warningData.type) ?? .unclearPhrase,
                            message: warningData.message,
                            severity: QualityWarning.Severity(rawValue: warningData.severity) ?? .warning,
                            field: warningData.field
                        )
                    }

                    if let warningsData = try? JSONEncoder().encode(warnings) {
                        run.qualityWarnings = warningsData
                        run.lastQualityCheck = Date()
                        self?.persistenceController.save()
                    }
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Helper Methods
    private func fetchRun(id: UUID) -> EMSRun? {
        let request = NSFetchRequest<EMSRun>(entityName: "EMSRun")
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1

        return try? persistenceController.viewContext.fetch(request).first
    }

    private func updateStructuredData(_ structuredData: StructuredData, with fields: ExtractedFields) {
        structuredData.dispatchComplaint = fields.dispatchComplaint
        structuredData.sceneDescription = fields.sceneDescription
        structuredData.patientFoundPosition = fields.patientFoundPosition
        structuredData.chiefComplaint = fields.chiefComplaint

        structuredData.onset = fields.onset
        structuredData.provocation = fields.provocation
        structuredData.quality = fields.quality
        structuredData.radiation = fields.radiation
        structuredData.severity = fields.severity
        structuredData.time = fields.time

        structuredData.symptoms = fields.symptoms
        structuredData.allergies = fields.allergies
        structuredData.medications = fields.medications
        structuredData.pastMedicalHistory = fields.pastMedicalHistory
        structuredData.lastOralIntake = fields.lastOralIntake
        structuredData.events = fields.events

        structuredData.primaryAssessment = fields.primaryAssessment
        structuredData.secondaryAssessment = fields.secondaryAssessment
        structuredData.pertinentNegatives = fields.pertinentNegatives

        structuredData.transportMode = fields.transportMode
        structuredData.transportDestination = fields.transportDestination
        structuredData.transportReason = fields.transportReason

        structuredData.isRefusal = fields.isRefusal ?? false

        // Vitals and interventions would be added separately
    }

    private func updatePendingSyncCount() {
        pendingSyncCount = persistenceController.fetchPendingSyncItems().count
    }

    // MARK: - Clear Completed Items
    func clearCompletedSyncItems() {
        let request = NSFetchRequest<SyncQueueItem>(entityName: "SyncQueueItem")
        request.predicate = NSPredicate(format: "status == %@", "completed")

        if let items = try? persistenceController.viewContext.fetch(request) {
            for item in items {
                persistenceController.viewContext.delete(item)
            }
            persistenceController.save()
            updatePendingSyncCount()
        }
    }

    // MARK: - Retry Failed Items
    func retryFailedItems() {
        let request = NSFetchRequest<SyncQueueItem>(entityName: "SyncQueueItem")
        request.predicate = NSPredicate(format: "status == %@", "failed")

        if let items = try? persistenceController.viewContext.fetch(request) {
            for item in items {
                item.status = "pending"
                item.attempts = 0
                item.error = nil
            }
            persistenceController.save()
            updatePendingSyncCount()
            syncAll()
        }
    }
}
