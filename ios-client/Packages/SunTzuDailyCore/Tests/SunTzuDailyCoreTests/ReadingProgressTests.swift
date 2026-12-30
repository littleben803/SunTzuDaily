import Foundation
import XCTest
@testable import SunTzuDailyCore

final class ReadingProgressTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suite = "ReadingProgressTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testReadCardsComicsAndStreakCalculation() throws {
        let defaults = makeDefaults()
        var calendar = Calendar(identifier: .gregorian)
        let tz = TimeZone(secondsFromGMT: 8 * 3600)!
        calendar.timeZone = tz

        let day1 = calendar.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 9))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 6, day: 11, hour: 9))!
        let day3 = calendar.date(from: DateComponents(year: 2026, month: 6, day: 12, hour: 9))!
        let day4 = calendar.date(from: DateComponents(year: 2026, month: 6, day: 13, hour: 9))!
        let day5 = calendar.date(from: DateComponents(year: 2026, month: 6, day: 14, hour: 9))!

        ReadingProgressStore.markCardRead("Q001", on: day1, in: defaults)
        ReadingProgressStore.markCardRead("Q002", on: day2, in: defaults)
        ReadingProgressStore.markComicCompleted(.assessments, on: day3, in: defaults)

        XCTAssertEqual(ReadingProgressStore.readCardIDs(in: defaults), ["Q001", "Q002"])
        XCTAssertEqual(ReadingProgressStore.completedComicIDs(in: defaults), [ComicChapter.assessments.rawValue])
        XCTAssertEqual(ReadingProgressStore.currentStreak(referenceDate: day3, timeZone: tz, in: defaults), 3)
        // Morning of day 4 before reading today still preserves the streak through yesterday.
        XCTAssertEqual(ReadingProgressStore.currentStreak(referenceDate: day4, timeZone: tz, in: defaults), 3)
        // Missing a full day resets streak to 0.
        XCTAssertEqual(ReadingProgressStore.currentStreak(referenceDate: day5, timeZone: tz, in: defaults), 0)
    }

    func testFirstReadOfferIgnoresComicProgressAndDoesNotRepeat() {
        let defaults = makeDefaults()
        ReadingProgressStore.markComicCompleted(.assessments, in: defaults)
        XCTAssertTrue(ReadingProgressStore.shouldOfferReminderOnFirstRead(in: defaults))
        ReadingProgressStore.markCardRead("Q001", in: defaults)
        XCTAssertFalse(ReadingProgressStore.shouldOfferReminderOnFirstRead(in: defaults))
    }

    func testFirstReadOfferRespectsExistingReminderChoice() {
        let defaults = makeDefaults()
        for enabled in [true, false] {
            ReadingProgressStore.setReminderEnabled(enabled, in: defaults)
            XCTAssertFalse(ReadingProgressStore.shouldOfferReminderOnFirstRead(in: defaults))
        }
    }

    func testPreferencesAndGiftPersistence() {
        let defaults = makeDefaults()
        XCTAssertTrue(ReadingProgressStore.hasFreeWallpaperGift(in: defaults))
        ReadingProgressStore.consumeFreeWallpaperGift(in: defaults)
        XCTAssertFalse(ReadingProgressStore.hasFreeWallpaperGift(in: defaults))

        XCTAssertEqual(ReadingProgressStore.languagePreference(in: defaults), .system)
        ReadingProgressStore.setLanguagePreference(.traditionalChinese, in: defaults)
        XCTAssertEqual(ReadingProgressStore.languagePreference(in: defaults), .traditionalChinese)

        ReadingProgressStore.setReminderEnabled(true, in: defaults)
        ReadingProgressStore.setReminderTime(hour: 7, minute: 30, in: defaults)
        XCTAssertTrue(ReadingProgressStore.isReminderEnabled(in: defaults))
        XCTAssertEqual(ReadingProgressStore.reminderTime(in: defaults).hour, 7)
        XCTAssertEqual(ReadingProgressStore.reminderTime(in: defaults).minute, 30)
    }
}
