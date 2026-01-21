//
//  VoiceRecordingView.swift
//  EMSNarrativeBuilder
//
//  Voice recording interface with waveform and controls
//

import SwiftUI

struct VoiceRecordingView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @ObservedObject var run: EMSRun
    @EnvironmentObject var audioRecorder: AudioRecorderService
    @EnvironmentObject var transcriptionService: TranscriptionService
    @EnvironmentObject var syncService: SyncService

    @State private var transcriptionMode: TranscriptionMode = .onDevice
    @State private var showingTranscription = false
    @State private var showingMicSelection = false
    @State private var transcriptionError: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 30) {
                // Instructions
                if audioRecorder.recordingState == .idle {
                    VStack(spacing: 12) {
                        Image(systemName: "mic.circle.fill")
                            .font(.system(size: 80))
                            .foregroundColor(.blue)

                        Text("Tap to Start Recording")
                            .font(.title2)
                            .fontWeight(.semibold)

                        Text("Dictate your patient encounter. Speak clearly and include all relevant details.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    .padding(.top, 40)
                }

                // Recording UI
                if audioRecorder.recordingState != .idle {
                    VStack(spacing: 20) {
                        // Waveform
                        WaveformView(level: audioRecorder.audioLevels)
                            .frame(height: 100)
                            .padding(.horizontal)

                        // Timer
                        Text(formatDuration(audioRecorder.recordingDuration))
                            .font(.system(size: 48, weight: .light, design: .monospaced))
                            .foregroundColor(.blue)

                        Text(stateText())
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 20)
                }

                Spacer()

                // Controls
                VStack(spacing: 20) {
                    // Main Record Button
                    Button(action: toggleRecording) {
                        ZStack {
                            Circle()
                                .fill(recordButtonColor())
                                .frame(width: 80, height: 80)
                                .shadow(radius: 4)

                            Image(systemName: recordButtonIcon())
                                .font(.system(size: 40))
                                .foregroundColor(.white)
                        }
                    }

                    // Secondary Controls
                    if audioRecorder.recordingState != .idle {
                        HStack(spacing: 40) {
                            // Cancel
                            Button(action: cancelRecording) {
                                VStack {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.title)
                                    Text("Cancel")
                                        .font(.caption)
                                }
                            }
                            .foregroundColor(.red)

                            // Pause/Resume
                            Button(action: togglePause) {
                                VStack {
                                    Image(systemName: pauseButtonIcon())
                                        .font(.title)
                                    Text(pauseButtonText())
                                        .font(.caption)
                                }
                            }
                            .foregroundColor(.orange)

                            // Done
                            if audioRecorder.recordingState == .recording || audioRecorder.recordingState == .paused {
                                Button(action: stopAndTranscribe) {
                                    VStack {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title)
                                        Text("Done")
                                            .font(.caption)
                                    }
                                }
                                .foregroundColor(.green)
                            }
                        }
                    }

                    // Input Selection
                    if !audioRecorder.availableInputs.isEmpty && audioRecorder.recordingState == .idle {
                        Button(action: { showingMicSelection.toggle() }) {
                            HStack {
                                Image(systemName: "mic.fill")
                                Text(audioRecorder.selectedInput?.portName ?? "Built-in Microphone")
                                Image(systemName: "chevron.down")
                            }
                            .font(.caption)
                            .foregroundColor(.secondary)
                        }
                    }

                    // Transcription Mode
                    if audioRecorder.recordingState == .idle {
                        VStack(spacing: 8) {
                            Text("Transcription Mode")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Picker("Transcription Mode", selection: $transcriptionMode) {
                                Text("On-Device").tag(TranscriptionMode.onDevice)
                                Text("Server").tag(TranscriptionMode.server)
                                Text("Hybrid").tag(TranscriptionMode.hybrid)
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal)
                        }
                    }

                    // Error Display
                    if let error = audioRecorder.error ?? transcriptionError {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                            .padding()
                            .background(Color.red.opacity(0.1))
                            .cornerRadius(8)
                    }
                }
                .padding()

                // Transcription Status
                if transcriptionService.isTranscribing {
                    VStack {
                        ProgressView()
                        Text("Transcribing...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                }

                // Existing Recording
                if let audioURL = run.audioFileURL, audioRecorder.recordingState == .idle {
                    VStack(spacing: 12) {
                        Divider()

                        HStack {
                            VStack(alignment: .leading) {
                                Text("Recording Available")
                                    .font(.subheadline)
                                    .fontWeight(.semibold)

                                Text("Duration: \(formatDuration(run.audioDuration))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)

                                if let recordedAt = run.audioRecordedAt {
                                    Text("Recorded: \(recordedAt, style: .relative) ago")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }

                            Spacer()

                            Button(action: reRecording) {
                                Text("Re-record")
                                    .font(.caption)
                                    .foregroundColor(.blue)
                            }
                        }
                        .padding()
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
            }
            .padding()
        }
        .sheet(isPresented: $showingMicSelection) {
            MicrophoneSelectionView(
                inputs: audioRecorder.availableInputs,
                selectedInput: audioRecorder.selectedInput
            ) { input in
                audioRecorder.selectInput(input)
                showingMicSelection = false
            }
        }
    }

    // MARK: - Actions
    private func toggleRecording() {
        if audioRecorder.recordingState == .idle {
            startRecording()
        } else if audioRecorder.recordingState == .stopped {
            startRecording()
        }
    }

    private func startRecording() {
        do {
            let url = try audioRecorder.startRecording(runId: run.id)
            run.audioFileURL = url.absoluteString
            run.audioRecordedAt = Date()
            run.status = RunStatus.recording.rawValue
            try? viewContext.save()
        } catch {
            transcriptionError = error.localizedDescription
        }
    }

    private func togglePause() {
        if audioRecorder.recordingState == .recording {
            audioRecorder.pauseRecording()
        } else if audioRecorder.recordingState == .paused {
            audioRecorder.resumeRecording()
        }
    }

    private func cancelRecording() {
        audioRecorder.cancelRecording()
        run.audioFileURL = nil
        run.status = RunStatus.draft.rawValue
        try? viewContext.save()
    }

    private func stopAndTranscribe() {
        guard let url = audioRecorder.stopRecording() else { return }

        run.audioDuration = audioRecorder.recordingDuration
        run.audioFileURL = url.absoluteString
        run.status = RunStatus.transcribing.rawValue

        // Set auto-delete for audio (24 hours default)
        let deleteHours = UserDefaults.standard.integer(forKey: "audioDeleteHours")
        if deleteHours > 0 {
            run.audioDeleteAt = Calendar.current.date(byAdding: .hour, value: deleteHours, to: Date())
        }

        try? viewContext.save()

        // Start transcription
        transcribe(audioURL: url)
    }

    private func transcribe(audioURL: URL) {
        transcriptionService.transcribe(audioURL: audioURL, mode: transcriptionMode) { result in
            switch result {
            case .success(let transcription):
                run.transcriptText = transcription.text
                run.transcriptionConfidence = transcription.confidence
                run.transcribedAt = Date()
                run.transcriptionMode = transcription.mode.rawValue
                run.status = RunStatus.completed.rawValue

                // Queue field extraction
                if let transcript = run.transcriptText {
                    syncService.queueFieldExtraction(run: run, transcript: transcript)
                }

                try? viewContext.save()

            case .failure(let error):
                transcriptionError = error.localizedDescription

                // If offline, queue for later
                if case TranscriptionService.TranscriptionError.networkError = error {
                    syncService.queueTranscription(run: run, audioURL: audioURL)
                    run.status = RunStatus.pendingGeneration.rawValue
                    try? viewContext.save()
                }
            }
        }
    }

    private func reRecording() {
        if let audioURL = run.audioFileURL, let url = URL(string: audioURL) {
            audioRecorder.deleteAudioFile(at: url)
        }
        run.audioFileURL = nil
        run.transcriptText = nil
        run.audioDuration = 0
        run.status = RunStatus.draft.rawValue
        try? viewContext.save()
    }

    // MARK: - Helper Methods
    private func recordButtonColor() -> Color {
        switch audioRecorder.recordingState {
        case .idle, .stopped:
            return .blue
        case .recording:
            return .red
        case .paused:
            return .orange
        }
    }

    private func recordButtonIcon() -> String {
        switch audioRecorder.recordingState {
        case .idle, .stopped:
            return "mic.fill"
        case .recording:
            return "stop.fill"
        case .paused:
            return "pause.fill"
        }
    }

    private func pauseButtonIcon() -> String {
        audioRecorder.recordingState == .paused ? "play.fill" : "pause.fill"
    }

    private func pauseButtonText() -> String {
        audioRecorder.recordingState == .paused ? "Resume" : "Pause"
    }

    private func stateText() -> String {
        switch audioRecorder.recordingState {
        case .recording:
            return "Recording..."
        case .paused:
            return "Paused"
        default:
            return ""
        }
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

// MARK: - Waveform View
struct WaveformView: View {
    let level: Float
    private let barCount = 40

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<barCount, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.blue)
                    .frame(width: 3, height: barHeight(for: index))
                    .animation(.easeInOut(duration: 0.1), value: level)
            }
        }
    }

    private func barHeight(for index: Int) -> CGFloat {
        let normalizedLevel = CGFloat(level)
        let randomFactor = CGFloat.random(in: 0.5...1.0)
        let baseHeight: CGFloat = 10
        let maxHeight: CGFloat = 100

        return baseHeight + (maxHeight - baseHeight) * normalizedLevel * randomFactor
    }
}

// MARK: - Microphone Selection View
struct MicrophoneSelectionView: View {
    let inputs: [AVAudioSessionPortDescription]
    let selectedInput: AVAudioSessionPortDescription?
    let onSelect: (AVAudioSessionPortDescription) -> Void

    var body: some View {
        NavigationView {
            List(inputs, id: \.uid) { input in
                Button(action: { onSelect(input) }) {
                    HStack {
                        Image(systemName: iconForPort(input.portType))
                        Text(input.portName)
                        Spacer()
                        if input.uid == selectedInput?.uid {
                            Image(systemName: "checkmark")
                                .foregroundColor(.blue)
                        }
                    }
                }
            }
            .navigationTitle("Select Microphone")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func iconForPort(_ portType: AVAudioSession.Port) -> String {
        switch portType {
        case .bluetoothHFP, .bluetoothA2DP, .bluetoothLE:
            return "airpodsmax"
        case .headphones:
            return "headphones"
        default:
            return "mic.fill"
        }
    }
}

struct VoiceRecordingView_Previews: PreviewProvider {
    static var previews: some View {
        let context = PersistenceController.preview.viewContext
        let run = EMSRun(context: context)
        run.id = UUID()
        run.createdAt = Date()
        run.complaintType = "Chest Pain"

        return VoiceRecordingView(run: run)
            .environment(\.managedObjectContext, context)
            .environmentObject(AudioRecorderService())
            .environmentObject(TranscriptionService(apiClient: APIClient(baseURL: "http://localhost:8000", tokenManager: TokenManager())))
            .environmentObject(SyncService(apiClient: APIClient(baseURL: "http://localhost:8000", tokenManager: TokenManager()), persistenceController: PersistenceController.preview))
    }
}
