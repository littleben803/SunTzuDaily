import Foundation
import XCTest
@testable import SunTzuDailyCore

final class SavedCardsTests: XCTestCase {
    func testRoundTripOrderingUniquenessAndRemoval() throws {
        var saved = SavedCards()
        saved.set(true, id: "Q060", year: 2028)
        saved.set(true, id: "Q001", year: 2029)
        saved.set(true, id: "Q060", year: 2032)
        var restored = SavedCards(data: try saved.encoded())
        XCTAssertEqual(restored.entries.map(\.id), ["Q001", "Q060"])
        XCTAssertEqual(restored.entries.last?.year, 2028)
        restored.set(false, id: "Q060", year: 2032)
        XCTAssertFalse(restored.contains("Q060"))
        XCTAssertTrue(restored.contains("Q001"))
        XCTAssertEqual(SavedCards(data: try restored.encoded()), restored)
    }

    func testMalformedAndDuplicateEntries() {
        XCTAssertTrue(SavedCards(data: Data("invalid".utf8)).entries.isEmpty)
        let data = Data(#"[{"id":"a","year":2028},{"id":"a","year":2029},{"id":"","year":1},{"id":"b","year":0}]"#.utf8)
        XCTAssertEqual(SavedCards(data: data).entries.map(\.id), ["a"])
    }

    func testFreeLimitAllowsFiveAndAlwaysAllowsExistingOrFullAccess() {
        var saved = SavedCards()
        for index in 1...SavedCards.freeLimit {
            let id = String(format: "Q%03d", index)
            XCTAssertTrue(saved.canSave(id: id, hasFullAccess: false))
            saved.set(true, id: id, year: 2026)
        }
        XCTAssertFalse(saved.canSave(id: "Q006", hasFullAccess: false))
        XCTAssertTrue(saved.canSave(id: "Q001", hasFullAccess: false))
        XCTAssertTrue(saved.canSave(id: "Q006", hasFullAccess: true))
    }
}
