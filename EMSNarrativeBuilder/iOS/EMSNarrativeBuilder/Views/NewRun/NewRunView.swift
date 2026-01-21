//
//  NewRunView.swift
//  EMSNarrativeBuilder
//
//  Create new EMS run
//

import SwiftUI

struct NewRunView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @State private var selectedComplaintType: ComplaintType = .chestPain
    @State private var showingRunWorkflow = false
    @State private var createdRun: EMSRun?

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // Header
                VStack(spacing: 8) {
                    Image(systemName: "cross.case.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.blue)

                    Text("Start New Run")
                        .font(.title)
                        .fontWeight(.bold)

                    Text("Select complaint type to begin")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 40)

                // Complaint Type Picker
                VStack(alignment: .leading, spacing: 12) {
                    Text("Complaint Type")
                        .font(.headline)
                        .padding(.horizontal)

                    ScrollView {
                        LazyVGrid(columns: [
                            GridItem(.flexible()),
                            GridItem(.flexible())
                        ], spacing: 12) {
                            ForEach(ComplaintType.allCases, id: \.self) { type in
                                ComplaintTypeButton(
                                    type: type,
                                    isSelected: selectedComplaintType == type
                                ) {
                                    selectedComplaintType = type
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                Spacer()

                // Start Button
                Button(action: createRun) {
                    HStack {
                        Image(systemName: "play.fill")
                        Text("Start Run")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(12)
                }
                .padding(.horizontal)
                .padding(.bottom)
            }
            .navigationTitle("New Run")
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(item: $createdRun) { run in
                RunWorkflowView(run: run)
                    .environment(\.managedObjectContext, viewContext)
            }
        }
    }

    private func createRun() {
        let run = PersistenceController.shared.createRun(
            complaintType: selectedComplaintType,
            createdBy: UserDefaults.standard.string(forKey: "currentUserId")
        )

        createdRun = run
    }
}

// MARK: - Complaint Type Button
struct ComplaintTypeButton: View {
    let type: ComplaintType
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: iconForType(type))
                    .font(.title2)

                Text(type.rawValue)
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(isSelected ? Color.blue.opacity(0.2) : Color.gray.opacity(0.1))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 2)
            )
        }
        .foregroundColor(.primary)
    }

    private func iconForType(_ type: ComplaintType) -> String {
        switch type {
        case .chestPain: return "heart.fill"
        case .respiratory: return "lungs.fill"
        case .altered: return "brain.head.profile"
        case .trauma: return "bandage.fill"
        case .cardiac: return "waveform.path.ecg"
        case .stroke: return "brain"
        case .seizure: return "bolt.fill"
        case .diabetic: return "drop.fill"
        case .overdose: return "pills.fill"
        case .bleeding: return "drop.triangle.fill"
        case .obstetric: return "figure.stand"
        case .psychiatric: return "person.fill.questionmark"
        case .environmental: return "thermometer"
        case .allergic: return "allergens"
        case .abdominal: return "figure.arms.open"
        case .fall: return "figure.fall"
        case .assault: return "exclamationmark.triangle.fill"
        case .mvc: return "car.fill"
        case .refusal: return "hand.raised.fill"
        case .other: return "ellipsis.circle.fill"
        }
    }
}

struct NewRunView_Previews: PreviewProvider {
    static var previews: some View {
        NewRunView()
            .environment(\.managedObjectContext, PersistenceController.preview.viewContext)
    }
}
