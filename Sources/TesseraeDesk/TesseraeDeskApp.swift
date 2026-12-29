import SwiftUI
import AppKit

@main
struct TesseraeDeskApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup("Tesserae Desk") {
            RootView()
                .environment(appState)
                .preferredColorScheme(appState.preferredColorScheme)
                .frame(minWidth: 1060, minHeight: 680)
                .task {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    await appState.bootstrap()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task { await appState.handleAppDidBecomeActive() }
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1320, height: 840)
        .commands {
            CommandGroup(after: .appInfo) {
                if AppUpdater.shared.isAvailable {
                    Button("Check for Updates…") { AppUpdater.shared.checkForUpdates() }
                }
            }
            CommandGroup(replacing: .newItem) {
                Button("New Lineup…") {
                    appState.newLineupDefaultDisplayId = {
                        if case .display(let id) = appState.selection { return id }
                        return nil
                    }()
                    appState.showNewLineupSheet = true
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            CommandMenu("Lineups") {
                Button("Refresh Live Status") {
                    Task { await appState.refreshAll(keepLocalChanges: true) }
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Review & Deploy Changes…") {
                    appState.showDeploySheet = true
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(!appState.staging.hasPendingChanges)

                Divider()

                Button("Fleet Overview") { appState.selection = .overview }
                    .keyboardShortcut("1", modifiers: .command)
                Button("All Lineups") { appState.selection = .lineups }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Dashboards") { appState.selection = .dashboards }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Rules & Conditions") { appState.selection = .conditions }
                    .keyboardShortcut("4", modifiers: .command)
                Button("Activity Log") { appState.selection = .activity }
                    .keyboardShortcut("5", modifiers: .command)
                Button("Presets") { appState.selection = .presets }
                    .keyboardShortcut("6", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environment(appState)
                .preferredColorScheme(appState.preferredColorScheme)
                .frame(width: 600, height: 480)
        }
    }
}
