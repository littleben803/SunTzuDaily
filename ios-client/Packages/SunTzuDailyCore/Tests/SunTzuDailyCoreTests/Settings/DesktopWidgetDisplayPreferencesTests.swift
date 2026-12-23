import Foundation
import XCTest
@testable import SunTzuDailyCore

final class DesktopWidgetDisplayPreferencesTests: XCTestCase {
    private typealias Preferences = DesktopWidgetDisplayPreferences

    func testExistingQuoteSettingSurvivesTheRename() throws {
        let defaults = try isolatedDefaults()
        XCTAssertTrue(Preferences(defaults: defaults).showsQuote)
        defaults.set(false, forKey: "settings.desktop-widget.shows-quote")
        let stored = Preferences(defaults: defaults)
        XCTAssertFalse(stored.resolved(hasFullAccess: true, languageCode: "en").showsQuote)
        XCTAssertTrue(stored.resolved(hasFullAccess: false, languageCode: "zh-Hans").showsQuote)
        XCTAssertFalse(Preferences(defaults: defaults).showsQuote)
    }

    func testFreeWidgetKeepsDateAndQuoteButNeverUsesDailyArtwork() {
        let requested = Preferences(showsDate: false, showsLunarDate: true, showsQuote: false,
                                    usesDailyArtwork: true)
        for language in ["zh-Hans", "en"] {
            let free = requested.resolved(hasFullAccess: false, languageCode: language)
            XCTAssertEqual(free, Preferences(usesDailyArtwork: false))
        }
    }

    func testExistingPurchaseDefaultsToDailyArtworkWithoutChangingOtherPreferences() throws {
        let defaults = try isolatedDefaults()
        defaults.set(true, forKey: Preferences.verifiedFullAccessKey)
        defaults.set(false, forKey: Preferences.showsDateKey)
        defaults.set(true, forKey: Preferences.showsLunarDateKey)
        let stored = Preferences(defaults: defaults)
        let chinese = stored.resolved(hasFullAccess: true, languageCode: "zh-Hans")
        XCTAssertTrue(chinese.usesDailyArtwork)
        XCTAssertFalse(chinese.showsDate)
        XCTAssertTrue(chinese.showsLunarDate)
        let english = stored.resolved(hasFullAccess: true, languageCode: "en")
        XCTAssertTrue(english.usesDailyArtwork)
        XCTAssertFalse(english.showsLunarDate)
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
