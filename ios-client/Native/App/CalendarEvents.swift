import SwiftUI
import StoreKit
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

    // Both purchase() and Transaction.updates can deliver the same verified purchase.
    @MainActor static func logTransaction(_ transaction: StoreKit.Transaction) {
        #if RELEASE_ANALYTICS && !DEBUG
        guard transaction.revocationDate == nil, transaction.ownershipType == .purchased,
              transaction.environment == .production, FirebaseApp.app() != nil else { return }
        let key = "analytics.lastReportedLifetimeTransaction"
        let id = String(transaction.id)
        guard UserDefaults.standard.string(forKey: key) != id else { return }
        Analytics.logTransaction(transaction)
        UserDefaults.standard.set(id, forKey: key)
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
    case dailyCardShared = "daily_card_shared", reviewStoreOpenAccepted = "review_store_open_accepted"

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

    @MainActor
    func scenePrompt(settings: AppSettingsLibrary) -> String? {
        switch self {
        case .today, .dateLink:
            settings.text("免费版可翻阅最近 3 天。永久解锁，自由翻阅全年 366 页兵法经典。",
                          "Free includes the past 3 days. Unlock for life to browse all 366 strategies.")
        case .widget:
            settings.text("永久解锁，桌面小组件每日自动换插画，并自由搭配日期、农历与金句。",
                          "Unlock for life for daily widget artwork and custom display options.")
        case .preview, .layout, .export:
            settings.text("永久解锁，畅览全部 366 张东方美学壁纸并高清导出分享。",
                          "Unlock for life to browse all 366 wallpapers and export in HD.")
        case .year, .month, .detail:
            settings.text("永久解锁，自由查看任意年份与月份的完整年度册。",
                          "Unlock for life to browse every year and month in the Yearbook.")
        case .comicLibrary, .todayComic, .yearbookComic, .favoritesComic:
            settings.text("永久解锁，畅读全部 49 篇原创全彩兵法漫画与实战解析。",
                          "Unlock for life to read all 49 original full-color Art of War comics.")
        case .favorites:
            settings.text("永久解锁，随时重温你收藏的每一页往日兵法金句。",
                          "Unlock for life to revisit all your saved strategies anytime.")
        case .onboarding, .settings:
            nil
        }
    }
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
