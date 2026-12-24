import Foundation
import XCTest
@testable import SunTzuDailyCore

final class TodayCardAccessTests: XCTestCase {
    func testPastTwoDaysAndTodayAcrossNewYear() throws {
        let utc = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let access = TodayCardAccess(now: try instant("2027-01-01T12:00:00Z"), timeZone: utc)

        for offset in -4...2 {
            let date = try XCTUnwrap(access.date(byAddingDays: offset, to: access.today))
            XCTAssertEqual(access.allows(date, hasFullAccess: false), (-2...0).contains(offset))
            XCTAssertTrue(access.allows(date, hasFullAccess: true))
        }
    }

    func testWindowMovesAtLocalMidnightAcrossDaylightSavingChange() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let beforeMidnight = TodayCardAccess(now: try instant("2026-03-08T07:59:00Z"), timeZone: zone)
        let afterMidnight = TodayCardAccess(now: try instant("2026-03-08T08:00:00Z"), timeZone: zone)
        let pastEdge = try instant("2026-03-05T20:00:00Z")
        let newToday = try instant("2026-03-08T19:00:00Z")

        XCTAssertTrue(beforeMidnight.allows(pastEdge, hasFullAccess: false))
        XCTAssertFalse(afterMidnight.allows(pastEdge, hasFullAccess: false))
        XCTAssertFalse(beforeMidnight.allows(newToday, hasFullAccess: false))
        XCTAssertTrue(afterMidnight.allows(newToday, hasFullAccess: false))
    }

    private func instant(_ iso8601: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: iso8601))
    }
}
