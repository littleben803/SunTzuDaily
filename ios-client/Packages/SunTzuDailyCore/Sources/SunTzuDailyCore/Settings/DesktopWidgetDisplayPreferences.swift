import Foundation

public struct DesktopWidgetDisplayPreferences: Equatable, Sendable {
    public static let lockScreenWidgetKind = "SunTzuDaily.LockScreen"
    public static let widgetKind = "SunTzuDaily.Desktop"
    public static let dailyArtworkKey = "settings.desktop-widget.daily-artwork"
    public static let showsDateKey = "settings.desktop-widget.shows-date"
    public static let showsLunarDateKey = "settings.desktop-widget.shows-lunar-date"
    public static let showsQuoteKey = "settings.desktop-widget.shows-quote"
    public static let languageCodeKey = "settings.desktop-widget.language"
    public static let verifiedFullAccessKey = "settings.desktop-widget.verified-full-access"
    #if DEBUG
    public static let debugLanguageKey = "debug.desktop-widget.language"
    public static let mockFullAccessKey = "debug.desktop-widget.full-access"
    #endif
    public static let defaultShowsLunarDate = false

    public static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: "group.com.ideaboxapps.suntzudaily")
    }

    public let showsDate: Bool
    public let showsLunarDate: Bool
    public let showsQuote: Bool
    public let usesDailyArtwork: Bool

    public init(showsDate: Bool = true, showsLunarDate: Bool = Self.defaultShowsLunarDate,
                showsQuote: Bool = true, usesDailyArtwork: Bool = true) {
        self.showsDate = showsDate
        self.showsLunarDate = showsLunarDate
        self.showsQuote = showsQuote
        self.usesDailyArtwork = usesDailyArtwork
    }

    public init(defaults: UserDefaults?) {
        self.init(
            showsDate: defaults?.object(forKey: Self.showsDateKey) as? Bool ?? true,
            showsLunarDate: defaults?.object(forKey: Self.showsLunarDateKey) as? Bool ?? Self.defaultShowsLunarDate,
            showsQuote: defaults?.object(forKey: Self.showsQuoteKey) as? Bool ?? true,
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

    public func resolved(hasFullAccess: Bool, languageCode: String) -> Self {
        guard hasFullAccess else { return Self(usesDailyArtwork: false) }
        return Self(
            showsDate: showsDate,
            showsLunarDate: showsLunarDate && languageCode.lowercased().hasPrefix("zh"),
            showsQuote: showsQuote,
            usesDailyArtwork: usesDailyArtwork
        )
    }
}
