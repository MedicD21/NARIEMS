//
//  TranscriptView.swift
//  EMSNarrativeBuilder
//
//  View and edit transcript
//

import SwiftUI

struct TranscriptView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @ObservedObject var run: EMSRun
    @State private var editedTranscript: String = ""
    @State private var isEditing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack {
                    VStack(alignment: .leading) {
                        Text("Transcript")
                            .font(.title2)
                            .fontWeight(.bold)

                        if let mode = run.transcriptionMode {
                            Text("Mode: \(mode)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        if run.transcriptionConfidence > 0 {
                            Text("Confidence: \(Int(run.transcriptionConfidence * 100))%")
                                .font(.caption)
                                .foregroundColor(confidenceColor())
                        }
                    }

                    Spacer()

                    Button(isEditing ? "Done" : "Edit") {
                        if isEditing {
                            saveTranscript()
                        }
                        isEditing.toggle()
                    }
                }

                // Transcript Text
                if let transcript = run.transcriptText {
                    if isEditing {
                        TextEditor(text: $editedTranscript)
                            .frame(minHeight: 300)
                            .padding(8)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    } else {
                        Text(transcript)
                            .textSelection(.enabled)
                            .padding()
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)

                        Text("No transcript available")
                            .font(.headline)
                            .foregroundColor(.secondary)

                        Text("Record audio on the Voice tab to generate a transcript")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(40)
                }
            }
            .padding()
        }
        .onAppear {
            editedTranscript = run.transcriptText ?? ""
        }
    }

    private func saveTranscript() {
        run.transcriptText = editedTranscript
        run.updatedAt = Date()
        try? viewContext.save()
    }

    private func confidenceColor() -> Color {
        if run.transcriptionConfidence >= 0.8 {
            return .green
        } else if run.transcriptionConfidence >= 0.6 {
            return .orange
        } else {
            return .red
        }
    }
}
