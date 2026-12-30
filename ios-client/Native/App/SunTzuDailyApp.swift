import SunTzuDailyCore
import SwiftUI
import UserNotifications

extension Notification.Name {
    static let sunTzuOpenRouteURL = Notification.Name("suntzudaily.openRouteURL")
    static let sunTzuFullAccessUnlocked = Notification.Name("suntzudaily.fullAccessUnlocked")
}

@MainActor
final class DailyReminderManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = DailyReminderManager()
    private static let identifierPrefix = "suntzudaily.dailyReminder."
    private static let scheduleDays = 45

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private override init() {
        super.init()
    }

    func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        Task { await refreshAuthorizationStatus() }
    }

    func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    func enableReminder(hour: Int, minute: Int, languageCode: String) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let current = await center.notificationSettings()
        authorizationStatus = current.authorizationStatus

        let granted: Bool
        switch current.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            granted = true
        case .notDetermined:
            do {
                granted = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                granted = false
            }
            await refreshAuthorizationStatus()
        case .denied:
            granted = false
        @unknown default:
            granted = false
        }

        if granted {
            ReadingProgressStore.setReminderEnabled(true)
            ReadingProgressStore.setReminderTime(hour: hour, minute: minute)
            await syncSchedule(languageCode: languageCode)
            CalendarEvent.dailyReminderEnabled.log()
            return true
        } else {
            ReadingProgressStore.setReminderEnabled(false)
            clearPendingReminders()
            return false
        }
    }

    func disableReminder() {
        ReadingProgressStore.setReminderEnabled(false)
        clearPendingReminders()
        CalendarEvent.dailyReminderDisabled.log()
    }

    func syncSchedule(languageCode: String) async {
        await refreshAuthorizationStatus()
        guard ReadingProgressStore.isReminderEnabled(),
              authorizationStatus == .authorized || authorizationStatus == .provisional || authorizationStatus == .ephemeral else {
            clearPendingReminders()
            return
        }

        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let oldIDs = pending.map(\.identifier).filter { $0.hasPrefix(Self.identifierPrefix) }
        if !oldIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: oldIDs)
        }

        let time = ReadingProgressStore.reminderTime()
        let locale = Locale(identifier: languageCode)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)

        for offset in 0..<Self.scheduleDays {
            guard let dayDate = calendar.date(byAdding: .day, value: offset, to: startOfToday),
                  let fireDate = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: dayDate),
                  fireDate > now,
                  let calendarDate = try? CalendarDate.localDate(at: dayDate, timeZone: .autoupdatingCurrent),
                  let page = DailyArtworkCatalog.page(for: calendarDate) else {
                continue
            }

            let content = UNMutableNotificationContent()
            content.title = locale.calendarText("今日一策 · \(page.strategy.localizedTitle(locale))",
                                                "Today’s Strategy · \(page.strategy.localizedTitle(locale))")
            content.body = "\(page.strategy.localizedQuote(locale))  — \(page.strategy.localizedSource(locale))"
            content.sound = .default
            content.userInfo = ["dateURL": AppRoute.date(calendarDate).url.absoluteString]

            var components = calendar.dateComponents([.year, .month, .day], from: dayDate)
            components.hour = time.hour
            components.minute = time.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let identifier = "\(Self.identifierPrefix)\(calendarDate.year)-\(calendarDate.month)-\(calendarDate.day)"
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    private func clearPendingReminders() {
        let prefix = Self.identifierPrefix
        Task {
            let center = UNUserNotificationCenter.current()
            let requests = await center.pendingNotificationRequests()
            let ids = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            if !ids.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: ids)
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let raw = response.notification.request.content.userInfo["dateURL"] as? String
        if let raw, let url = URL(string: raw) {
            await MainActor.run {
                NotificationCenter.default.post(name: .sunTzuOpenRouteURL, object: url)
            }
        }
    }
}

@main
struct SunTzuDailyApp: App {
    @StateObject private var settings = AppSettingsLibrary()
    @State private var themeManager = SunTzuThemeManager()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Submit today's exact screen/share request before SwiftUI constructs the first card.
        Task.detached(priority: .userInitiated) {
            guard let date = try? CalendarDate.localDate(),
                  let request = DailyArtworkCatalog.page(for: date)?.imageRequest() else { return }
            _ = await ArtworkImageStore.shared.load(request)
        }
        Task { await StrategyComics.prepare() }
        CalendarAnalytics.start()
        DailyReminderManager.shared.configure()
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
                        await DailyReminderManager.shared.syncSchedule(languageCode: settings.languageCode)
                    }
                }
        }
    }
}
