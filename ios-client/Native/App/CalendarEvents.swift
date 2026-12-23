import SwiftUI
#if RELEASE_ANALYTICS && !DEBUG
import FirebaseAnalytics
import FirebaseCore
#endif

enum CalendarAnalytics {
    @MainActor static func start() {
        #if RELEASE_ANALYTICS && !DEBUG
        FirebaseApp.configure()
        Analytics.setAnalyticsCollectionEnabled(true)
        #endif
    }

    fileprivate static func send(_ name: String, _ fields: [String: String]) {
        #if RELEASE_ANALYTICS && !DEBUG
        Analytics.logEvent(name, parameters: fields)
        #endif
    }
}

enum CalendarEvent: String {
    case onboardingStep = "onboarding_step_viewed"
    case onboardingSkipped = "onboarding_skipped", onboardingCompleted = "onboarding_completed"
    case nextDay = "today_next_day_viewed", previousDay = "today_previous_day_viewed"
    case dateLink = "date_link_opened", dateLinkLocked = "date_link_paywall_requested"
    case yearSelected = "yearbook_year_selected", monthSelected = "yearbook_month_selected"
    case preview = "wallpaper_preview_changed", layout = "wallpaper_layout_changed"
    case exportRequest = "wallpaper_export_requested", exportReady = "wallpaper_export_ready"
    case exportFailed = "wallpaper_export_failed", savedToPhotos = "wallpaper_saved_to_photos"
    case shareCompleted = "wallpaper_share_completed", shareCancelled = "wallpaper_share_cancelled"
    case shareFailed = "wallpaper_share_failed", preference = "widget_display_option_changed"

    func log(_ fields: [String: String] = [:]) {
        CalendarAnalytics.send(rawValue, fields)
    }
}

enum SunTzuEntry: String {
    case onboarding, settings, favorites = "favorites_detail"
    case comicLibrary = "comic_library", todayComic = "today_detail_comic"
    case yearbookComic = "yearbook_detail_comic", favoritesComic = "favorites_detail_comic"
    case today = "today_date_limit", dateLink = "date_link", widget = "widget_settings"
    case year = "yearbook_year", month = "yearbook_month", detail = "yearbook_detail"
    case preview = "wallpaper_preview", layout = "wallpaper_layout", export = "wallpaper_export"
}

// Require the presenting entry at each boundary, including asynchronous StoreKit results.
enum PaywallEvent: String {
    case viewed = "paywall_viewed"
    case purchaseStarted = "purchase_started", purchaseSucceeded = "purchase_succeeded"
    case purchasePending = "purchase_pending", purchaseCancelled = "purchase_cancelled"
    case purchaseFailed = "purchase_failed", verificationFailed = "purchase_verification_failed"
    case restoreStarted = "purchase_restore_started", restoreSucceeded = "purchase_restore_succeeded"
    case nothingToRestore = "purchase_restore_nothing_found", restorePending = "purchase_restore_pending"
    case restoreCancelled = "purchase_restore_cancelled", restoreFailed = "purchase_restore_failed"

    func log(source: SunTzuEntry) {
        CalendarAnalytics.send(rawValue, ["paywall_source": source.rawValue])
    }
}

extension View {
    func calendarScreen(_ name: String, visible: Bool = true) -> some View {
        #if RELEASE_ANALYTICS && !DEBUG
        onChange(of: visible ? name : nil, initial: true) { _, screen in
            guard let screen else { return }
            Analytics.logEvent(AnalyticsEventScreenView, parameters: [
                AnalyticsParameterScreenName: screen, AnalyticsParameterScreenClass: screen
            ])
        }
        #else
        self
        #endif
    }
}
