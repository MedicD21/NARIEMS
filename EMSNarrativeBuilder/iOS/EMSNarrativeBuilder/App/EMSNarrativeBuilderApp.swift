//
//  EMSNarrativeBuilderApp.swift
//  EMSNarrativeBuilder
//
//  Main app entry point
//

import SwiftUI

@main
struct EMSNarrativeBuilderApp: App {
    // MARK: - State
    @StateObject private var persistenceController = PersistenceController.shared
    @StateObject private var biometricAuth = BiometricAuthService()
    @StateObject private var tokenManager = TokenManager()
    @StateObject private var apiClient: APIClient
    @StateObject private var audioRecorder = AudioRecorderService()
    @StateObject private var transcriptionService: TranscriptionService
    @StateObject private var fieldExtractionService: FieldExtractionService
    @StateObject private var narrativeGenerationService: NarrativeGenerationService
    @StateObject private var qualityCheckService: QualityCheckService
    @StateObject private var syncService: SyncService

    // MARK: - Initialization
    init() {
        // Initialize API client
        let baseURL = UserDefaults.standard.string(forKey: "apiBaseURL") ?? "http://localhost:8000"
        let tokenMgr = TokenManager()
        let api = APIClient(baseURL: baseURL, tokenManager: tokenMgr)

        _tokenManager = StateObject(wrappedValue: tokenMgr)
        _apiClient = StateObject(wrappedValue: api)

        // Initialize services
        _transcriptionService = StateObject(wrappedValue: TranscriptionService(apiClient: api))
        _fieldExtractionService = StateObject(wrappedValue: FieldExtractionService(apiClient: api))
        _narrativeGenerationService = StateObject(wrappedValue: NarrativeGenerationService(apiClient: api))
        _qualityCheckService = StateObject(wrappedValue: QualityCheckService(apiClient: api))
        _syncService = StateObject(wrappedValue: SyncService(
            apiClient: api,
            persistenceController: PersistenceController.shared
        ))
    }

    // MARK: - Body
    var body: some Scene {
        WindowGroup {
            if biometricAuth.isAuthenticated || !isAuthRequired() {
                MainTabView()
                    .environment(\.managedObjectContext, persistenceController.viewContext)
                    .environmentObject(apiClient)
                    .environmentObject(audioRecorder)
                    .environmentObject(transcriptionService)
                    .environmentObject(fieldExtractionService)
                    .environmentObject(narrativeGenerationService)
                    .environmentObject(qualityCheckService)
                    .environmentObject(syncService)
                    .environmentObject(biometricAuth)
                    .onAppear {
                        // Schedule periodic cleanup
                        scheduleCleanup()
                    }
            } else {
                AuthenticationView()
                    .environmentObject(biometricAuth)
            }
        }
    }

    // MARK: - Helper Methods
    private func isAuthRequired() -> Bool {
        return UserDefaults.standard.bool(forKey: "requireBiometricAuth")
    }

    private func scheduleCleanup() {
        // Delete expired runs and old audio files daily
        Timer.scheduledTimer(withTimeInterval: 86400, repeats: true) { _ in
            persistenceController.deleteExpiredRuns()
            persistenceController.deleteOldAudioFiles()
        }
    }
}
