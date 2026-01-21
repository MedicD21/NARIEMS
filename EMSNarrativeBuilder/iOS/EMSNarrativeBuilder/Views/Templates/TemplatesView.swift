//
//  TemplatesView.swift
//  EMSNarrativeBuilder
//
//  Manage narrative templates (role-gated)
//

import SwiftUI

struct TemplatesView: View {
    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Common Templates")) {
                    TemplateRow(name: "Chest Pain - STEMI", icon: "heart.fill")
                    TemplateRow(name: "Respiratory Distress", icon: "lungs.fill")
                    TemplateRow(name: "Trauma - MVC", icon: "car.fill")
                    TemplateRow(name: "Altered Mental Status", icon: "brain")
                    TemplateRow(name: "Diabetic Emergency", icon: "drop.fill")
                    TemplateRow(name: "Refusal/AMA", icon: "hand.raised.fill")
                }

                Section(header: Text("Custom Templates")) {
                    Button(action: {}) {
                        Label("Create New Template", systemImage: "plus.circle.fill")
                    }
                }
            }
            .navigationTitle("Templates")
        }
    }
}

struct TemplateRow: View {
    let name: String
    let icon: String

    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.blue)
            Text(name)
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundColor(.secondary)
        }
    }
}
