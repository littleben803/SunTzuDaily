import Foundation
import XCTest
@testable import SunTzuDailyCore

final class DesktopWidgetDisplayPreferencesTests: XCTestCase {
    private typealias Preferences = DesktopWidgetDisplayPreferences

    func testDateAndQuotePolicyIgnoresLegacyDateSwitches() throws {
        let defaults = try isolatedDefaults()
        defaults.set(false, forKey: Preferences.showsDateKey)
        defaults.set(false, forKey: Preferences.showsLunarDateKey)
        for language in ["zh-Hans", "zh-Hant", "en"] {
            for paid in [true, false] {
                let display = Preferences(defaults: defaults).resolved(hasFullAccess: paid, languageCode: language)
                XCTAssertTrue(display.showsDate)
                XCTAssertEqual(display.showsLunarDate, language != "en")
                XCTAssertEqual(display.usesDailyQuote, paid)
                XCTAssertEqual(display.usesDailyArtwork, paid)
            }
        }
        defaults.set(true, forKey: Preferences.dailyQuoteKey)
        let stored = Preferences(defaults: defaults)
        XCTAssertTrue(stored.resolved(hasFullAccess: true, languageCode: "en").usesDailyQuote)
        XCTAssertFalse(stored.resolved(hasFullAccess: false, languageCode: "zh-Hans").usesDailyQuote)
    }

    func testFreeWidgetAlwaysUsesFixedArtworkAndBeautyStratagemWhilePaidOptionsAreIndependent() {
        for artwork in [true, false] {
            for quote in [true, false] {
                let preferences = Preferences(usesDailyQuote: quote, usesDailyArtwork: artwork)
                let free = preferences.resolved(hasFullAccess: false, languageCode: "zh-Hans")
                let paid = preferences.resolved(hasFullAccess: true, languageCode: "zh-Hans")
                XCTAssertFalse(free.usesDailyArtwork)
                XCTAssertFalse(free.usesDailyQuote)
                XCTAssertEqual(paid.usesDailyArtwork, artwork)
                XCTAssertEqual(paid.usesDailyQuote, quote)
                for day in ["Q135", "Q136"] {
                    XCTAssertEqual(free.quoteContentID(for: day), "Q361")
                    XCTAssertEqual(paid.quoteContentID(for: day), quote ? day : "Q361")
                }
            }
        }
    }

    func testPaidQuoteDefaultsOnAndRespectsExplicitOptOut() throws {
        let defaults = try isolatedDefaults()
        func usesDailyQuote() -> Bool {
            Preferences(defaults: defaults).resolved(
                hasFullAccess: defaults.bool(forKey: Preferences.verifiedFullAccessKey),
                languageCode: "zh-Hans"
            ).usesDailyQuote
        }
        XCTAssertFalse(usesDailyQuote())
        XCTAssertTrue(Preferences.syncVerifiedAccess(true, in: defaults))
        XCTAssertTrue(usesDailyQuote())
        defaults.set(false, forKey: "settings.desktop-widget.shows-quote")
        XCTAssertFalse(Preferences.syncVerifiedAccess(true, in: defaults))
        XCTAssertFalse(usesDailyQuote())
        XCTAssertTrue(Preferences.syncVerifiedAccess(false, in: defaults))
        XCTAssertTrue(Preferences.syncVerifiedAccess(true, in: defaults))
        XCTAssertFalse(usesDailyQuote())
    }

    func testLegacyPinnedPageIsIgnoredWithoutChangingDisplayOptions() throws {
        let defaults = try isolatedDefaults()
        defaults.set(true, forKey: Preferences.dailyQuoteKey)
        for daily in [true, false] {
            defaults.set(daily, forKey: Preferences.dailyArtworkKey)
            defaults.set("Q362", forKey: "settings.desktop-widget.pinned-content-id")
            let stored = Preferences(defaults: defaults)
            XCTAssertEqual(stored.resolved(hasFullAccess: true, languageCode: "zh-Hans"),
                           Preferences(usesDailyQuote: true, usesDailyArtwork: daily))
            XCTAssertEqual(stored.resolved(hasFullAccess: false, languageCode: "zh-Hans"),
                           Preferences(usesDailyQuote: false, usesDailyArtwork: false))
        }
    }

    func testNewGrantEnablesArtworkAndRepeatedChecksRespectManualOptOut() throws {
        let defaults = try isolatedDefaults()
        func daily() -> Bool {
            Preferences(defaults: defaults).resolved(
                hasFullAccess: defaults.bool(forKey: Preferences.verifiedFullAccessKey),
                languageCode: "zh-Hans"
            ).usesDailyArtwork
        }
        XCTAssertFalse(daily())
        XCTAssertTrue(Preferences.syncVerifiedAccess(false, in: defaults))
        defaults.set(false, forKey: Preferences.dailyArtworkKey)
        XCTAssertTrue(Preferences.syncVerifiedAccess(true, in: defaults))
        XCTAssertTrue(daily())
        defaults.set(false, forKey: Preferences.dailyArtworkKey)
        XCTAssertFalse(Preferences.syncVerifiedAccess(true, in: defaults))
        XCTAssertFalse(daily())
        defaults.set(true, forKey: Preferences.dailyArtworkKey)
        XCTAssertTrue(daily())
        XCTAssertTrue(Preferences.syncVerifiedAccess(false, in: defaults))
        XCTAssertFalse(daily())
        XCTAssertTrue(Preferences.syncVerifiedAccess(true, in: defaults))
        XCTAssertTrue(daily())
    }

    private func isolatedDefaults() throws -> UserDefaults {
        let suite = "DesktopWidgetTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return defaults
    }
}
