//
//  HistoryView.swift
//  EMSNarrativeBuilder
//
//  View past runs with search and filters
//

import SwiftUI
import CoreData

struct HistoryView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \EMSRun.createdAt, ascending: false)],
        animation: .default)
    private var runs: FetchedResults<EMSRun>

    @State private var searchText = ""
    @State private var selectedRun: EMSRun?

    var body: some View {
        NavigationView {
            List {
                ForEach(filteredRuns) { run in
                    Button(action: { selectedRun = run }) {
                        RunListRow(run: run)
                    }
                }
                .onDelete(perform: deleteRuns)
            }
            .navigationTitle("History")
            .searchable(text: $searchText, prompt: "Search runs")
            .fullScreenCover(item: $selectedRun) { run in
                RunWorkflowView(run: run)
                    .environment(\.managedObjectContext, viewContext)
            }
        }
    }

    private var filteredRuns: [EMSRun] {
        if searchText.isEmpty {
            return Array(runs)
        } else {
            return runs.filter { run in
                (run.complaintType.localizedCaseInsensitiveContains(searchText)) ||
                (run.narrativeText?.localizedCaseInsensitiveContains(searchText) ?? false) ||
                (run.incidentNumber?.localizedCaseInsensitiveContains(searchText) ?? false)
            }
        }
    }

    private func deleteRuns(offsets: IndexSet) {
        withAnimation {
            offsets.map { runs[$0] }.forEach { run in
                PersistenceController.shared.deleteRun(run, deletedBy: "user")
            }
        }
    }
}

struct RunListRow: View {
    @ObservedObject var run: EMSRun

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(run.complaintType)
                    .font(.headline)

                Text(run.createdAt, style: .date)
                    .font(.caption)
                    .foregroundColor(.secondary)

                if let incidentNumber = run.incidentNumber {
                    Text("Incident #\(incidentNumber)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing) {
                StatusBadge(status: RunStatus(rawValue: run.status) ?? .draft)

                if run.needsSync {
                    Label("Sync", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption2)
                        .foregroundColor(.orange)
                }
            }
        }
    }
}

struct StatusBadge: View {
    let status: RunStatus

    var body: some View {
        Text(status.rawValue.capitalized)
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(colorForStatus())
            .foregroundColor(.white)
            .cornerRadius(8)
    }

    private func colorForStatus() -> Color {
        switch status {
        case .completed:
            return .green
        case .draft:
            return .gray
        case .recording, .transcribing:
            return .blue
        case .pendingGeneration:
            return .orange
        case .archived:
            return .secondary
        }
    }
}
