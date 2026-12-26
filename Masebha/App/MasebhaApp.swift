import SwiftUI

/// App entry point (≈ the launcher Activity on Android).
@main
struct MasebhaApp: App {
    /// Receives notification taps from launch on (a wird reminder opens its wird).
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var startup = AppStartup.shared

    var body: some Scene {
        WindowGroup {
            switch startup {
            case .success(let environment):
                RootView()
                    .environment(environment)
            case .failure(let error):
                StartupErrorView(error: error)
                    .onAppear {
                        // Started in the background while the data was locked (just after a restart): try again.
                        startup = AppStartup.shared
                    }
            }
        }
    }
}
