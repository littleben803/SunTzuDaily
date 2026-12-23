import Foundation
import XCTest
@testable import SunTzuDailyCore

final class CalendarLocalizationTests: XCTestCase {
    func testChineseVariantsAndEnglishFallback() {
        for code in ["zh-Hans", "zh_CN"] {
            let locale = Locale(identifier: code)
            XCTAssertTrue(locale.calendarIsChinese)
            XCTAssertFalse(locale.calendarIsTraditionalChinese)
            XCTAssertEqual(locale.calendarText("孙子兵法日历", "Sun Tzu Daily"), "孙子兵法日历")
        }
        for code in ["zh-Hant", "zh-Hant-TW", "zh-HK", "zh_MO"] {
            let locale = Locale(identifier: code)
            XCTAssertTrue(locale.calendarIsChinese)
            XCTAssertTrue(locale.calendarIsTraditionalChinese)
            XCTAssertEqual(locale.calendarText("孙子兵法日历", "Sun Tzu Daily"), "孫子兵法日曆")
            XCTAssertEqual(locale.calendarText("范增与范蠡在并州", "Test"), "范增與范蠡在并州")
            XCTAssertEqual(locale.calendarText("谷雨时节精准反复", "Test"), "穀雨時節精準反覆")
        }
        for code in ["en", "en-GB", "fr", "ja"] {
            XCTAssertEqual(Locale(identifier: code).calendarText("今日", "Today"), "Today")
            XCTAssertEqual(Locale(identifier: code).calendarMonth(11), "Nov")
        }
    }

    func testCivilDateFormattingDoesNotShiftDayOrUseSystemLanguage() throws {
        let date = try CalendarDate(year: 2028, month: 2, day: 29)
        XCTAssertEqual(date.displayDate(locale: Locale(identifier: "en")), "Feb 29, 2028")
        XCTAssertEqual(date.displayDate(locale: Locale(identifier: "en"), template: "EEE"), "Tue")
        XCTAssertEqual(date.displayDate(locale: Locale(identifier: "zh-Hans")), "2028年2月29日")
        XCTAssertEqual(date.displayDate(locale: Locale(identifier: "zh-Hant")), "2028年2月29日")
        XCTAssertEqual(Locale(identifier: "en").calendarMonth(0), "—")
        XCTAssertEqual(Locale(identifier: "en").calendarMonth(13), "—")
    }
}
