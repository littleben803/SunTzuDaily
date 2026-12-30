import Foundation

public struct DesktopWidgetDisplayPreferences: Equatable, Sendable {
    public static let lockScreenWidgetKind = "SunTzuDaily.LockScreen"
    public static let widgetKind = "SunTzuDaily.Desktop"
    public static let dailyArtworkKey = "settings.desktop-widget.daily-artwork"
    public static let showsDateKey = "settings.desktop-widget.shows-date"
    public static let showsLunarDateKey = "settings.desktop-widget.shows-lunar-date"
    public static let defaultUsesDailyQuote = true
    // Reuse the former visibility preference. Off now keeps the Beauty Stratagem quote.
    public static let dailyQuoteKey = "settings.desktop-widget.shows-quote"
    public static let languageCodeKey = "settings.desktop-widget.language"
    public static let verifiedFullAccessKey = "settings.desktop-widget.verified-full-access"
    #if DEBUG
    public static let debugLanguageKey = "debug.desktop-widget.language"
    public static let mockFullAccessKey = "debug.desktop-widget.full-access"
    #endif

    public static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: "group.com.ideaboxapps.suntzudaily")
    }

    public let showsDate: Bool
    public let showsLunarDate: Bool
    public let usesDailyQuote: Bool
    public let usesDailyArtwork: Bool

    public init(showsDate: Bool = true, showsLunarDate: Bool = true,
                usesDailyQuote: Bool = Self.defaultUsesDailyQuote, usesDailyArtwork: Bool = true) {
        self.showsDate = showsDate
        self.showsLunarDate = showsLunarDate
        self.usesDailyQuote = usesDailyQuote
        self.usesDailyArtwork = usesDailyArtwork
    }

    public init(defaults: UserDefaults?) {
        self.init(
            usesDailyQuote: defaults?.object(forKey: Self.dailyQuoteKey) as? Bool ?? Self.defaultUsesDailyQuote,
            usesDailyArtwork: defaults?.object(forKey: Self.dailyArtworkKey) as? Bool ?? true
        )
    }

    /// Only a new grant turns daily artwork back on. Routine entitlement checks
    /// must preserve the user's explicit choice.
    public static func syncVerifiedAccess(_ unlocked: Bool, in defaults: UserDefaults) -> Bool {
        let previous = defaults.object(forKey: verifiedFullAccessKey) as? Bool
        guard previous != unlocked else { return false }
        if unlocked { defaults.set(true, forKey: dailyArtworkKey) }
        defaults.set(unlocked, forKey: verifiedFullAccessKey)
        return true
    }

    public func quoteContentID(for dailyID: String) -> String {
        usesDailyQuote ? dailyID : "Q361" // 《三十六计·美人计》
    }

    public func resolved(hasFullAccess: Bool, languageCode: String) -> Self {
        // Both tiers ignore legacy date switches. The lock screen has its own renderer.
        Self(
            showsLunarDate: languageCode.lowercased().hasPrefix("zh"),
            usesDailyQuote: hasFullAccess && usesDailyQuote,
            usesDailyArtwork: hasFullAccess && usesDailyArtwork
        )
    }
}
