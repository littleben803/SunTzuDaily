import SwiftUI
import StoreKit
import SunTzuDailyCore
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
    case dailyReminderEnabled = "daily_reminder_enabled", dailyReminderDisabled = "daily_reminder_disabled"
    case languageChanged = "language_changed", strategySearched = "strategy_searched"
    case playbookSection = "playbook_section_selected"
    case playbookTopic = "playbook_topic_opened"
    case playbookResult = "playbook_result_tapped"
    case wallpaperFreeGiftUsed = "wallpaper_free_gift_used"

    func log(_ fields: [String: String] = [:]) {
        CalendarAnalytics.send(rawValue, fields)
    }
}

enum SunTzuEntry: String {
    case onboarding, settings, favoritesLimit = "favorites_limit"
    case comicLibrary = "comic_library", todayComic = "today_detail_comic"
    case yearbookComic = "yearbook_detail_comic", favoritesComic = "favorites_detail_comic"
    case today = "today_date_limit", dateLink = "date_link", widget = "widget_settings"
    case appIcon = "app_icon"
    case shareTemplate = "share_template", shareWatermark = "share_watermark"
    case year = "yearbook_year", month = "yearbook_month", detail = "yearbook_detail"
    case preview = "wallpaper_preview", export = "wallpaper_export"
    case playbook, playbookTopic = "playbook_topic", playbookSearch = "playbook_search"
    case playbookComic = "playbook_detail_comic"

    @MainActor
    func scenePrompt(settings: AppSettingsLibrary) -> String? {
        switch self {
        case .today, .dateLink:
            settings.text("免费版可翻阅最近 3 天。永久解锁，自由翻阅全年 366 页兵法经典。",
                          "Free includes the past 3 days. Unlock for life to browse all 366 strategies.")
        case .widget:
            settings.text("永久解锁后，桌面小组件可分别开启每日换插画和每日换金句。",
                          "Unlock daily updates for widget artwork, quotes, or both.")
        case .shareTemplate, .shareWatermark:
            settings.text("解锁全部日签模板，可隐藏底部推广水印。",
                          "Unlock all card designs and remove the promotional footer.")
        case .preview, .export:
            settings.text("永久解锁，畅览全部 366 张东方美学壁纸并无限高清导出分享。",
                          "Unlock for life to browse all 366 wallpapers and export in HD anytime.")
        case .year, .month, .detail:
            settings.text("永久解锁，自由查看任意年份与月份的完整年度册。",
                          "Unlock for life to browse every year and month in the Yearbook.")
        case .comicLibrary, .todayComic, .playbookComic, .yearbookComic, .favoritesComic:
            settings.text("4 篇漫画完整免费，其余每篇均可试读第 1 章。永久解锁，畅读全部 49 篇 2,017 格全彩兵法画卷。",
                          "4 comics are completely free, and Chapter 1 of every other comic is free to preview. Unlock all 49 full-color comics for life.")
        case .favoritesLimit:
            settings.text("免费锦囊可藏 \(SavedCards.freeLimit) 策（已藏内容永不锁定）。永久解锁，开启无限典藏。",
                          "Free saves up to \(SavedCards.freeLimit) strategies forever. Unlock for life for unlimited saves.")
        case .playbook, .playbookTopic, .playbookSearch:
            settings.text("每个专题前 2 策免费。永久解锁，畅读全部锦囊详解与实战案例。",
                          "Read the first 2 strategies in each topic for free. Unlock the full Playbook for life, including all explanations and case studies.")
        case .appIcon:
            settings.text("永久解锁，自由切换经典朱红、朱砂兵符、宣纸山河与玄金兵书 4 款桌面图标。",
                          "Unlock for life to switch freely among all 4 custom App icons.")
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
