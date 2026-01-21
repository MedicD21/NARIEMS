//
//  AudioRecorderService.swift
//  EMSNarrativeBuilder
//
//  High-quality audio recording with AVFoundation
//  Handles interruptions, Bluetooth routing, background audio
//

import Foundation
import AVFoundation
import Combine

class AudioRecorderService: NSObject, ObservableObject {
    // MARK: - Published Properties
    @Published var recordingState: RecordingState = .idle
    @Published var recordingDuration: TimeInterval = 0
    @Published var audioLevels: Float = 0 // for waveform visualization
    @Published var currentRecordingURL: URL?
    @Published var error: AudioRecorderError?
    @Published var availableInputs: [AVAudioSessionPortDescription] = []
    @Published var selectedInput: AVAudioSessionPortDescription?

    // MARK: - Private Properties
    private var audioRecorder: AVAudioRecorder?
    private var audioSession: AVAudioSession = .sharedInstance()
    private var levelTimer: Timer?
    private var durationTimer: Timer?
    private let settings: AudioSettings

    // MARK: - Audio Settings
    struct AudioSettings {
        let sampleRate: Double = 24000 // 24kHz for good speech quality
        let numberOfChannels: Int = 1 // Mono
        let bitRate: Int = 64000 // 64kbps
        let format: AudioFormatID = kAudioFormatMPEG4AAC
        let quality: AVAudioQuality = .high
        let fileExtension: String = "m4a"

        var asDictionary: [String: Any] {
            return [
                AVFormatIDKey: format,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: numberOfChannels,
                AVEncoderBitRateKey: bitRate,
                AVEncoderAudioQualityKey: quality.rawValue
            ]
        }
    }

    // MARK: - Errors
    enum AudioRecorderError: LocalizedError {
        case permissionDenied
        case sessionSetupFailed
        case recordingFailed(String)
        case fileNotFound
        case interrupted

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return "Microphone permission denied. Enable in Settings."
            case .sessionSetupFailed:
                return "Failed to configure audio session."
            case .recordingFailed(let reason):
                return "Recording failed: \(reason)"
            case .fileNotFound:
                return "Audio file not found."
            case .interrupted:
                return "Recording was interrupted."
            }
        }
    }

    // MARK: - Initialization
    override init() {
        self.settings = AudioSettings()
        super.init()
        setupNotifications()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        stopMonitoringLevels()
    }

    // MARK: - Notifications
    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption),
            name: AVAudioSession.interruptionNotification,
            object: audioSession
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange),
            name: AVAudioSession.routeChangeNotification,
            object: audioSession
        )
    }

    // MARK: - Permission
    func requestPermission(completion: @escaping (Bool) -> Void) {
        audioSession.requestRecordPermission { granted in
            DispatchQueue.main.async {
                if !granted {
                    self.error = .permissionDenied
                }
                completion(granted)
            }
        }
    }

    func checkPermission() -> Bool {
        return audioSession.recordPermission == .granted
    }

    // MARK: - Session Setup
    func setupAudioSession() throws {
        do {
            try audioSession.setCategory(.record, mode: .default, options: [.allowBluetooth])
            try audioSession.setActive(true, options: [])
            updateAvailableInputs()
        } catch {
            self.error = .sessionSetupFailed
            throw AudioRecorderError.sessionSetupFailed
        }
    }

    // MARK: - Input Selection (Bluetooth support)
    private func updateAvailableInputs() {
        availableInputs = audioSession.availableInputs ?? []
        selectedInput = audioSession.currentRoute.inputs.first
    }

    func selectInput(_ input: AVAudioSessionPortDescription) {
        do {
            try audioSession.setPreferredInput(input)
            selectedInput = input
        } catch {
            print("Failed to set preferred input: \(error)")
        }
    }

    // MARK: - Recording Control
    func startRecording(runId: UUID) throws -> URL {
        guard checkPermission() else {
            error = .permissionDenied
            throw AudioRecorderError.permissionDenied
        }

        // Setup session
        try setupAudioSession()

        // Create unique file URL
        let fileURL = createAudioFileURL(runId: runId)

        do {
            // Create recorder
            audioRecorder = try AVAudioRecorder(
                url: fileURL,
                settings: settings.asDictionary
            )

            audioRecorder?.delegate = self
            audioRecorder?.isMeteringEnabled = true

            // Start recording
            guard audioRecorder?.record() == true else {
                throw AudioRecorderError.recordingFailed("Failed to start recording")
            }

            // Update state
            recordingState = .recording
            currentRecordingURL = fileURL
            recordingDuration = 0

            // Start monitoring
            startMonitoringLevels()
            startDurationTimer()

            return fileURL

        } catch {
            self.error = .recordingFailed(error.localizedDescription)
            throw AudioRecorderError.recordingFailed(error.localizedDescription)
        }
    }

    func pauseRecording() {
        guard recordingState == .recording else { return }
        audioRecorder?.pause()
        recordingState = .paused
        stopMonitoringLevels()
    }

    func resumeRecording() {
        guard recordingState == .paused else { return }
        audioRecorder?.record()
        recordingState = .recording
        startMonitoringLevels()
    }

    func stopRecording() -> URL? {
        guard audioRecorder != nil else { return nil }

        audioRecorder?.stop()
        stopMonitoringLevels()
        stopDurationTimer()

        recordingState = .stopped

        let url = currentRecordingURL
        currentRecordingURL = nil
        recordingDuration = 0

        // Deactivate session
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)

        return url
    }

    func cancelRecording() {
        guard audioRecorder != nil else { return }

        audioRecorder?.stop()
        audioRecorder?.deleteRecording()

        stopMonitoringLevels()
        stopDurationTimer()

        recordingState = .idle
        currentRecordingURL = nil
        recordingDuration = 0

        try? audioSession.setActive(false)
    }

    // MARK: - Level Monitoring (for waveform)
    private func startMonitoringLevels() {
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.updateAudioLevels()
        }
    }

    private func stopMonitoringLevels() {
        levelTimer?.invalidate()
        levelTimer = nil
        audioLevels = 0
    }

    private func updateAudioLevels() {
        audioRecorder?.updateMeters()
        let averagePower = audioRecorder?.averagePower(forChannel: 0) ?? -160
        // Convert to 0-1 range (dB to linear)
        let normalized = pow(10, averagePower / 20)
        audioLevels = normalized
    }

    // MARK: - Duration Timer
    private func startDurationTimer() {
        durationTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self, let recorder = self.audioRecorder else { return }
            self.recordingDuration = recorder.currentTime
        }
    }

    private func stopDurationTimer() {
        durationTimer?.invalidate()
        durationTimer = nil
    }

    // MARK: - File Management
    private func createAudioFileURL(runId: UUID) -> URL {
        let documentsPath = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0]

        let audioDir = documentsPath.appendingPathComponent("Audio", isDirectory: true)

        // Create directory if needed
        try? FileManager.default.createDirectory(
            at: audioDir,
            withIntermediateDirectories: true
        )

        let filename = "\(runId.uuidString).\(settings.fileExtension)"
        return audioDir.appendingPathComponent(filename)
    }

    func deleteAudioFile(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Interruption Handling
    @objc private func handleInterruption(notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }

        switch type {
        case .began:
            // Interruption began (e.g., phone call)
            if recordingState == .recording {
                pauseRecording()
                error = .interrupted
            }

        case .ended:
            // Interruption ended
            guard let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt else {
                return
            }
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)

            if options.contains(.shouldResume) {
                // Can resume - let user decide
                // Don't auto-resume, show UI option
            }

        @unknown default:
            break
        }
    }

    // MARK: - Route Change Handling (Bluetooth connect/disconnect)
    @objc private func handleRouteChange(notification: Notification) {
        guard let userInfo = notification.userInfo,
              let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
            return
        }

        switch reason {
        case .newDeviceAvailable:
            // New device connected (e.g., Bluetooth headset)
            updateAvailableInputs()

        case .oldDeviceUnavailable:
            // Device disconnected
            updateAvailableInputs()
            // If recording, might want to pause or continue with built-in mic
            // For safety, pause:
            if recordingState == .recording {
                pauseRecording()
            }

        default:
            updateAvailableInputs()
        }
    }
}

// MARK: - AVAudioRecorderDelegate
extension AudioRecorderService: AVAudioRecorderDelegate {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if !flag {
            error = .recordingFailed("Recording did not complete successfully")
        }
        recordingState = .stopped
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        if let error = error {
            self.error = .recordingFailed(error.localizedDescription)
        }
        recordingState = .idle
    }
}
