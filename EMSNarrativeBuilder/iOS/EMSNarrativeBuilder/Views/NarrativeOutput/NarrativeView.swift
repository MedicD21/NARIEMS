//
//  NarrativeView.swift
//  EMSNarrativeBuilder
//
//  Generate and display narrative with copy options
//

import SwiftUI

struct NarrativeView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @ObservedObject var run: EMSRun
    @EnvironmentObject var narrativeGenerationService: NarrativeGenerationService

    @State private var selectedStyle: NarrativeStyle = .soap
    @State private var selectedLength: NarrativeLength = .standard
    @State private var includeQuotes = true
    @State private var showingCopyConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                Text("Narrative")
                    .font(.title2)
                    .fontWeight(.bold)

                // Generation Controls
                if run.narrativeText == nil || narrativeGenerationService.isGenerating {
                    VStack(spacing: 16) {
                        // Style Picker
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Style")
                                .font(.headline)

                            Picker("Style", selection: $selectedStyle) {
                                ForEach(NarrativeStyle.allCases, id: \.self) { style in
                                    Text(style.displayName).tag(style)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        // Length Picker
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Length")
                                .font(.headline)

                            Picker("Length", selection: $selectedLength) {
                                ForEach(NarrativeLength.allCases, id: \.self) { length in
                                    Text(length.rawValue.capitalized).tag(length)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        // Include Quotes Toggle
                        Toggle("Include Patient Quotes", isOn: $includeQuotes)

                        // Generate Button
                        Button(action: generateNarrative) {
                            HStack {
                                if narrativeGenerationService.isGenerating {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                } else {
                                    Image(systemName: "doc.text.fill")
                                }
                                Text(narrativeGenerationService.isGenerating ? "Generating..." : "Generate Narrative")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                        .disabled(narrativeGenerationService.isGenerating)
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                }

                // Narrative Display
                if let narrative = run.narrativeText {
                    VStack(alignment: .leading, spacing: 12) {
                        // Metadata
                        HStack {
                            if let style = run.narrativeStyle {
                                Text("Style: \(style)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            if let generatedAt = run.narrativeGeneratedAt {
                                Text("Generated: \(generatedAt, style: .relative) ago")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            Button("Regenerate") {
                                generateNarrative()
                            }
                            .font(.caption)
                        }

                        // Narrative Text
                        Text(narrative)
                            .textSelection(.enabled)
                            .padding()
                            .background(Color(.systemGray6))
                            .cornerRadius(8)

                        // Copy Buttons
                        VStack(spacing: 12) {
                            Button(action: { copyToClipboard(narrative) }) {
                                HStack {
                                    Image(systemName: "doc.on.clipboard.fill")
                                    Text("Copy Full Narrative")
                                        .fontWeight(.semibold)
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.green)
                                .foregroundColor(.white)
                                .cornerRadius(12)
                            }

                            HStack(spacing: 12) {
                                Button(action: { copyToClipboard(extractSection(narrative, "SUBJECTIVE")) }) {
                                    VStack {
                                        Image(systemName: "doc.on.doc")
                                        Text("Copy Section")
                                            .font(.caption)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.blue.opacity(0.2))
                                    .cornerRadius(8)
                                }

                                Button(action: shareNarrative) {
                                    VStack {
                                        Image(systemName: "square.and.arrow.up")
                                        Text("Share")
                                            .font(.caption)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.blue.opacity(0.2))
                                    .cornerRadius(8)
                                }
                            }
                        }
                    }
                } else if narrativeGenerationService.generationError != nil {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.orange)

                        Text("Generation Failed")
                            .font(.headline)

                        Text(narrativeGenerationService.generationError ?? "Unknown error")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)

                        Button("Retry") {
                            generateNarrative()
                        }
                        .padding()
                    }
                }

                // Copy Confirmation
                if showingCopyConfirmation {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("Copied to clipboard")
                            .font(.caption)
                    }
                    .padding()
                    .background(Color.green.opacity(0.2))
                    .cornerRadius(8)
                    .transition(.opacity)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            withAnimation {
                                showingCopyConfirmation = false
                            }
                        }
                    }
                }
            }
            .padding()
        }
    }

    private func generateNarrative() {
        // Build request from structured data
        guard let structuredData = run.structuredData else { return }

        let fields = extractFieldsFromStructuredData(structuredData)

        narrativeGenerationService.generateNarrative(
            structuredData: fields,
            transcript: run.transcriptText,
            style: selectedStyle,
            length: selectedLength,
            includeQuotes: includeQuotes
        ) { result in
            switch result {
            case .success(let narrative):
                run.narrativeText = narrative
                run.narrativeStyle = selectedStyle.rawValue
                run.narrativeLength = selectedLength.rawValue
                run.narrativeGeneratedAt = Date()
                run.status = RunStatus.completed.rawValue
                try? viewContext.save()

            case .failure(let error):
                print("Narrative generation error: \(error)")
            }
        }
    }

    private func copyToClipboard(_ text: String) {
        UIPasteboard.general.string = text
        withAnimation {
            showingCopyConfirmation = true
        }
    }

    private func extractSection(_ text: String, _ section: String) -> String {
        // Simple section extraction
        let lines = text.components(separatedBy: "\n")
        var sectionLines: [String] = []
        var inSection = false

        for line in lines {
            if line.uppercased().contains(section) {
                inSection = true
            } else if inSection && line.isEmpty {
                break
            }

            if inSection {
                sectionLines.append(line)
            }
        }

        return sectionLines.joined(separator: "\n")
    }

    private func shareNarrative() {
        guard let narrative = run.narrativeText else { return }
        let activityVC = UIActivityViewController(
            activityItems: [narrative],
            applicationActivities: nil
        )

        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootVC = windowScene.windows.first?.rootViewController {
            rootVC.present(activityVC, animated: true)
        }
    }

    private func extractFieldsFromStructuredData(_ data: StructuredData) -> ExtractedFields {
        return ExtractedFields(
            dispatchComplaint: data.dispatchComplaint,
            sceneDescription: data.sceneDescription,
            patientFoundPosition: data.patientFoundPosition,
            chiefComplaint: data.chiefComplaint,
            onset: data.onset,
            provocation: data.provocation,
            quality: data.quality,
            radiation: data.radiation,
            severity: data.severity,
            time: data.time,
            symptoms: data.symptoms,
            allergies: data.allergies,
            medications: data.medications,
            pastMedicalHistory: data.pastMedicalHistory,
            lastOralIntake: data.lastOralIntake,
            events: data.events,
            primaryAssessment: data.primaryAssessment,
            secondaryAssessment: data.secondaryAssessment,
            pertinentNegatives: data.pertinentNegatives,
            vitals: nil,
            interventions: nil,
            transportMode: data.transportMode,
            transportDestination: data.transportDestination,
            transportReason: data.transportReason,
            isRefusal: data.isRefusal,
            refusalDetails: nil
        )
    }
}
