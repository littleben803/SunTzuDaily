import SunTzuDailyCore
import SwiftUI

@main
struct SunTzuDailyApp: App {
    @StateObject private var settings = AppSettingsLibrary()
    @State private var themeManager = SunTzuThemeManager()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        CalendarAnalytics.start()
        // Discard pre-release bookmarks. Current bookmarks use Q numbers in v2.
        UserDefaults.standard.removeObject(forKey: "suntzudaily.savedCards.v1")
    }

    var body: some Scene {
        WindowGroup {
            StartupView()
                .environmentObject(settings)
                .sunTzuTheme(themeManager.theme)
                .environment(\.locale, Locale(identifier: settings.languageCode))
                .task(id: scenePhase) {
                    settings.startStoreKit()
                    if scenePhase == .active {
                        await settings.refreshFullAccess()
                    }
                }
        }
    }
}
