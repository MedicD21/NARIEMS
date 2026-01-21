//
//  RunWorkflowView.swift
//  EMSNarrativeBuilder
//
//  Main workflow: Voice → Transcript → Fields → Narrative
//

import SwiftUI

struct RunWorkflowView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var run: EMSRun

    @EnvironmentObject var audioRecorder: AudioRecorderService
    @EnvironmentObject var transcriptionService: TranscriptionService
    @EnvironmentObject var fieldExtractionService: FieldExtractionService
    @EnvironmentObject var narrativeGenerationService: NarrativeGenerationService
    @EnvironmentObject var qualityCheckService: QualityCheckService
    @EnvironmentObject var syncService: SyncService

    @State private var currentStep: WorkflowStep = .voiceRecording
    @State private var showingSettings = false
    @State private var showingQualityPanel = false

    enum WorkflowStep: String, CaseIterable {
        case voiceRecording = "Voice"
        case transcript = "Transcript"
        case structuredFields = "Fields"
        case narrative = "Narrative"
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Step Indicator
                StepIndicator(currentStep: currentStep)
                    .padding()

                // Content
                TabView(selection: $currentStep) {
                    VoiceRecordingView(run: run)
                        .tag(WorkflowStep.voiceRecording)

                    TranscriptView(run: run)
                        .tag(WorkflowStep.transcript)

                    StructuredFieldsView(run: run)
                        .tag(WorkflowStep.structuredFields)

                    NarrativeView(run: run)
                        .tag(WorkflowStep.narrative)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                // Bottom Bar
                HStack {
                    // Previous Button
                    Button(action: previousStep) {
                        Label("Previous", systemImage: "chevron.left")
                    }
                    .disabled(currentStep == .voiceRecording)

                    Spacer()

                    // Sync Status
                    if run.needsSync {
                        Label("Pending Sync", systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }

                    Spacer()

                    // Next Button
                    Button(action: nextStep) {
                        Label("Next", systemImage: "chevron.right")
                            .labelStyle(.trailing IconOnlyLabelStyle())
                    }
                    .disabled(currentStep == .narrative)
                }
                .padding()
                .background(Color(.systemBackground))
                .shadow(radius: 2)
            }
            .navigationTitle("Run #\(run.incidentNumber ?? run.id.uuidString.prefix(8))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingQualityPanel.toggle() }) {
                        Image(systemName: "checkmark.shield.fill")
                            .foregroundColor(qualityCheckService.warnings.isEmpty ? .green : .orange)
                    }
                    .badge(qualityCheckService.warnings.count)
                }
            }
            .sheet(isPresented: $showingQualityPanel) {
                QualityCheckPanel(run: run)
            }
        }
    }

    private func previousStep() {
        guard let currentIndex = WorkflowStep.allCases.firstIndex(of: currentStep),
              currentIndex > 0 else { return }
        currentStep = WorkflowStep.allCases[currentIndex - 1]
    }

    private func nextStep() {
        guard let currentIndex = WorkflowStep.allCases.firstIndex(of: currentStep),
              currentIndex < WorkflowStep.allCases.count - 1 else { return }
        currentStep = WorkflowStep.allCases[currentIndex + 1]
    }
}

// MARK: - Step Indicator
struct StepIndicator: View {
    let currentStep: RunWorkflowView.WorkflowStep

    var body: some View {
        HStack(spacing: 8) {
            ForEach(RunWorkflowView.WorkflowStep.allCases, id: \.self) { step in
                VStack(spacing: 4) {
                    Circle()
                        .fill(currentStep == step ? Color.blue : Color.gray.opacity(0.3))
                        .frame(width: 30, height: 30)
                        .overlay(
                            Image(systemName: iconForStep(step))
                                .font(.caption)
                                .foregroundColor(currentStep == step ? .white : .gray)
                        )

                    Text(step.rawValue)
                        .font(.caption2)
                        .foregroundColor(currentStep == step ? .primary : .secondary)
                }

                if step != RunWorkflowView.WorkflowStep.allCases.last {
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 2)
                }
            }
        }
    }

    private func iconForStep(_ step: RunWorkflowView.WorkflowStep) -> String {
        switch step {
        case .voiceRecording: return "mic.fill"
        case .transcript: return "text.alignleft"
        case .structuredFields: return "list.bullet.clipboard"
        case .narrative: return "doc.text.fill"
        }
    }
}

// MARK: - Trailing Icon Label Style
struct TrailingIconOnlyLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.title
            configuration.icon
        }
    }
}

struct RunWorkflowView_Previews: PreviewProvider {
    static var previews: some View {
        let context = PersistenceController.preview.viewContext
        let run = EMSRun(context: context)
        run.id = UUID()
        run.createdAt = Date()
        run.updatedAt = Date()
        run.complaintType = "Chest Pain"
        run.status = "draft"

        return RunWorkflowView(run: run)
            .environment(\.managedObjectContext, context)
            .environmentObject(AudioRecorderService())
            .environmentObject(TranscriptionService(apiClient: APIClient(baseURL: "http://localhost:8000", tokenManager: TokenManager())))
            .environmentObject(FieldExtractionService(apiClient: APIClient(baseURL: "http://localhost:8000", tokenManager: TokenManager())))
            .environmentObject(NarrativeGenerationService(apiClient: APIClient(baseURL: "http://localhost:8000", tokenManager: TokenManager())))
            .environmentObject(QualityCheckService(apiClient: APIClient(baseURL: "http://localhost:8000", tokenManager: TokenManager())))
            .environmentObject(SyncService(apiClient: APIClient(baseURL: "http://localhost:8000", tokenManager: TokenManager()), persistenceController: PersistenceController.preview))
    }
}
