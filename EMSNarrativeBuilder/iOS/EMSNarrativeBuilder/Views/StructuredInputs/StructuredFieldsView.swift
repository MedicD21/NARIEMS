//
//  StructuredFieldsView.swift
//  EMSNarrativeBuilder
//
//  Edit structured data fields
//

import SwiftUI

struct StructuredFieldsView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @ObservedObject var run: EMSRun
    @EnvironmentObject var fieldExtractionService: FieldExtractionService

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                Text("Structured Fields")
                    .font(.title2)
                    .fontWeight(.bold)

                if let structuredData = run.structuredData {
                    // Dispatch & Scene
                    Section(header: SectionHeader(title: "Dispatch & Scene")) {
                        TextField("Dispatch Complaint", text: Binding(
                            get: { structuredData.dispatchComplaint ?? "" },
                            set: { structuredData.dispatchComplaint = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)

                        TextField("Scene Description", text: Binding(
                            get: { structuredData.sceneDescription ?? "" },
                            set: { structuredData.sceneDescription = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)

                        TextField("Patient Found Position", text: Binding(
                            get: { structuredData.patientFoundPosition ?? "" },
                            set: { structuredData.patientFoundPosition = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }

                    // Chief Complaint
                    Section(header: SectionHeader(title: "Chief Complaint")) {
                        TextField("Chief Complaint", text: Binding(
                            get: { structuredData.chiefComplaint ?? "" },
                            set: { structuredData.chiefComplaint = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }

                    // HPI (OPQRST)
                    Section(header: SectionHeader(title: "HPI (OPQRST)")) {
                        ForEach(["Onset", "Provocation", "Quality", "Radiation", "Severity", "Time"], id: \.self) { field in
                            TextField(field, text: hpiBinding(for: field, data: structuredData))
                                .textFieldStyle(.roundedBorder)
                        }
                    }

                    // SAMPLE History
                    Section(header: SectionHeader(title: "SAMPLE History")) {
                        TextField("Symptoms", text: Binding(
                            get: { structuredData.symptoms ?? "" },
                            set: { structuredData.symptoms = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)

                        TextField("Allergies", text: Binding(
                            get: { structuredData.allergies ?? "" },
                            set: { structuredData.allergies = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)

                        TextField("Medications", text: Binding(
                            get: { structuredData.medications ?? "" },
                            set: { structuredData.medications = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)

                        TextField("Past Medical History", text: Binding(
                            get: { structuredData.pastMedicalHistory ?? "" },
                            set: { structuredData.pastMedicalHistory = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)

                        TextField("Last Oral Intake", text: Binding(
                            get: { structuredData.lastOralIntake ?? "" },
                            set: { structuredData.lastOralIntake = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)

                        TextField("Events", text: Binding(
                            get: { structuredData.events ?? "" },
                            set: { structuredData.events = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }

                    // Assessment
                    Section(header: SectionHeader(title: "Assessment")) {
                        TextEditor(text: Binding(
                            get: { structuredData.primaryAssessment ?? "" },
                            set: { structuredData.primaryAssessment = $0; try? viewContext.save() }
                        ))
                        .frame(minHeight: 100)
                        .padding(4)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                    }

                    // Transport
                    Section(header: SectionHeader(title: "Transport")) {
                        TextField("Mode", text: Binding(
                            get: { structuredData.transportMode ?? "" },
                            set: { structuredData.transportMode = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)

                        TextField("Destination", text: Binding(
                            get: { structuredData.transportDestination ?? "" },
                            set: { structuredData.transportDestination = $0; try? viewContext.save() }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }
                } else {
                    Text("No structured data available")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(40)
                }
            }
            .padding()
        }
    }

    private func hpiBinding(for field: String, data: StructuredData) -> Binding<String> {
        switch field {
        case "Onset":
            return Binding(
                get: { data.onset ?? "" },
                set: { data.onset = $0; try? viewContext.save() }
            )
        case "Provocation":
            return Binding(
                get: { data.provocation ?? "" },
                set: { data.provocation = $0; try? viewContext.save() }
            )
        case "Quality":
            return Binding(
                get: { data.quality ?? "" },
                set: { data.quality = $0; try? viewContext.save() }
            )
        case "Radiation":
            return Binding(
                get: { data.radiation ?? "" },
                set: { data.radiation = $0; try? viewContext.save() }
            )
        case "Severity":
            return Binding(
                get: { data.severity ?? "" },
                set: { data.severity = $0; try? viewContext.save() }
            )
        case "Time":
            return Binding(
                get: { data.time ?? "" },
                set: { data.time = $0; try? viewContext.save() }
            )
        default:
            return .constant("")
        }
    }
}

struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .padding(.top, 8)
    }
}
