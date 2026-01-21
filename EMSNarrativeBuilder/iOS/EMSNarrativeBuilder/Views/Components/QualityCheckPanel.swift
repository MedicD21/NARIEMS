//
//  QualityCheckPanel.swift
//  EMSNarrativeBuilder
//
//  Real-time quality check warnings
//

import SwiftUI

struct QualityCheckPanel: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var run: EMSRun
    @EnvironmentObject var qualityCheckService: QualityCheckService

    var body: some View {
        NavigationView {
            List {
                // Critical Warnings
                if !qualityCheckService.criticalWarnings().isEmpty {
                    Section(header: Text("Critical Issues")) {
                        ForEach(qualityCheckService.criticalWarnings()) { warning in
                            WarningRow(warning: warning)
                        }
                    }
                }

                // Warnings
                if !qualityCheckService.warningLevelWarnings().isEmpty {
                    Section(header: Text("Warnings")) {
                        ForEach(qualityCheckService.warningLevelWarnings()) { warning in
                            WarningRow(warning: warning)
                        }
                    }
                }

                // Info
                if !qualityCheckService.infoWarnings().isEmpty {
                    Section(header: Text("Suggestions")) {
                        ForEach(qualityCheckService.infoWarnings()) { warning in
                            WarningRow(warning: warning)
                        }
                    }
                }

                // No Issues
                if qualityCheckService.warnings.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.green)

                        Text("No Quality Issues")
                            .font(.headline)

                        Text("Documentation meets quality standards")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(40)
                }
            }
            .navigationTitle("Quality Check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: runQualityCheck) {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                }
            }
            .onAppear {
                runQualityCheck()
            }
        }
    }

    private func runQualityCheck() {
        guard let structuredData = run.structuredData else { return }

        let fields = extractFieldsFromStructuredData(structuredData)

        qualityCheckService.performQualityCheck(
            structuredData: fields,
            narrative: run.narrativeText,
            complaintType: ComplaintType(rawValue: run.complaintType) ?? .other,
            useServer: false // Use local for immediate feedback
        )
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

struct WarningRow: View {
    let warning: QualityWarning

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: iconForSeverity())
                .foregroundColor(colorForSeverity())
                .font(.title3)

            VStack(alignment: .leading, spacing: 4) {
                Text(warning.message)
                    .font(.subheadline)

                if let field = warning.field {
                    Text("Field: \(field)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Text(warning.timestamp, style: .relative)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func iconForSeverity() -> String {
        switch warning.severity {
        case .critical:
            return "exclamationmark.octagon.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .info:
            return "info.circle.fill"
        }
    }

    private func colorForSeverity() -> Color {
        switch warning.severity {
        case .critical:
            return .red
        case .warning:
            return .orange
        case .info:
            return .blue
        }
    }
}
