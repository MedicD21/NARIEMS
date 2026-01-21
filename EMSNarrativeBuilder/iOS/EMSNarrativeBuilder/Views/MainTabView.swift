//
//  MainTabView.swift
//  EMSNarrativeBuilder
//
//  Main navigation tab view
//

import SwiftUI

struct MainTabView: View {
    @State private var selectedTab: Tab = .newRun
    @EnvironmentObject var syncService: SyncService

    enum Tab {
        case newRun
        case history
        case templates
        case settings
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            // New Run
            NewRunView()
                .tabItem {
                    Label("New Run", systemImage: "plus.circle.fill")
                }
                .tag(Tab.newRun)

            // History
            HistoryView()
                .tabItem {
                    Label("History", systemImage: "clock.fill")
                }
                .badge(syncService.pendingSyncCount > 0 ? syncService.pendingSyncCount : nil)
                .tag(Tab.history)

            // Templates
            TemplatesView()
                .tabItem {
                    Label("Templates", systemImage: "doc.text.fill")
                }
                .tag(Tab.templates)

            // Settings
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gear")
                }
                .tag(Tab.settings)
        }
    }
}

struct MainTabView_Previews: PreviewProvider {
    static var previews: some View {
        MainTabView()
            .environmentObject(SyncService(
                apiClient: APIClient(baseURL: "http://localhost:8000", tokenManager: TokenManager()),
                persistenceController: PersistenceController.preview
            ))
    }
}
