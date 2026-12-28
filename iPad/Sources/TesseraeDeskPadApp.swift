import SwiftUI

@main
struct TesseraeDeskPadApp: App {
    @State private var appState = PadAppState()

    var body: some Scene {
        WindowGroup {
            PadRootView()
                .environment(appState)
                .preferredColorScheme(appState.preferredColorScheme)
                .task {
                    #if DEBUG
                    if CommandLine.arguments.contains("--demo") {
                        appState.enterDemoMode()
                        return
                    }
                    #endif
                    await appState.bootstrap()
                }
        }
    }
}
