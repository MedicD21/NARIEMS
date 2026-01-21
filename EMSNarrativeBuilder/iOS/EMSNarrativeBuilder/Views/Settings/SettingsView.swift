//
//  SettingsView.swift
//  EMSNarrativeBuilder
//
//  App settings and configuration
//

import SwiftUI

struct SettingsView: View {
    @AppStorage("apiBaseURL") private var apiBaseURL = "http://localhost:8000"
    @AppStorage("requireBiometricAuth") private var requireBiometricAuth = true
    @AppStorage("audioDeleteHours") private var audioDeleteHours = 24
    @AppStorage("autoDeleteDays") private var autoDeleteDays = 30
    @AppStorage("defaultTranscriptionMode") private var defaultTranscriptionMode = "on_device"

    var body: some View {
        NavigationView {
            Form {
                // Server Settings
                Section(header: Text("Server Configuration")) {
                    TextField("API Base URL", text: $apiBaseURL)
                        .autocapitalization(.none)
                        .keyboardType(.URL)

                    Button("Test Connection") {
                        // Test API connection
                    }
                }

                // Security
                Section(header: Text("Security")) {
                    Toggle("Require Biometric Auth", isOn: $requireBiometricAuth)

                    NavigationLink("Audit Logs") {
                        Text("Audit logs view")
                    }
                }

                // Transcription
                Section(header: Text("Transcription")) {
                    Picker("Default Mode", selection: $defaultTranscriptionMode) {
                        Text("On-Device").tag("on_device")
                        Text("Server").tag("server")
                        Text("Hybrid").tag("hybrid")
                    }
                }

                // Data Retention
                Section(header: Text("Data Retention")) {
                    Stepper("Delete audio after \(audioDeleteHours) hours", value: $audioDeleteHours, in: 1...168)

                    Stepper("Auto-delete runs after \(autoDeleteDays) days", value: $autoDeleteDays, in: 7...365)

                    Button("Delete All Expired Data Now", role: .destructive) {
                        PersistenceController.shared.deleteExpiredRuns()
                        PersistenceController.shared.deleteOldAudioFiles()
                    }
                }

                // Sync
                Section(header: Text("Sync")) {
                    Button("Sync Now") {
                        // Trigger sync
                    }

                    Button("Retry Failed Syncs") {
                        // Retry failed
                    }
                }

                // About
                Section(header: Text("About")) {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.secondary)
                    }

                    HStack {
                        Text("Build")
                        Spacer()
                        Text("100")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
        }
    }
}
