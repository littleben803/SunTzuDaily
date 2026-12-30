import Foundation
import XCTest
@testable import SunTzuDailyCore

final class StrategyScenarioTests: XCTestCase {
    func testScenarioClassificationCoversEveryKindAndSupportsMultiTag() {
        let planning = StrategyScenario.scenarios(
            book: "孙子兵法",
            topic: "慎战",
            title: "发兵之前",
            quote: "兵者，国之大事，死生之地，存亡之道，不可不察也。",
            source: "《孙子兵法·计篇》"
        )
        XCTAssertTrue(planning.contains(.planning))
        XCTAssertTrue(planning.contains(.defense))

        let negotiation = StrategyScenario.scenarios(
            book: "三十六计",
            topic: "笑里藏刀",
            title: "暗藏杀机",
            quote: "信而安之，阴以图之。",
            source: "《三十六计·笑里藏刀》"
        )
        XCTAssertTrue(negotiation.contains(.negotiation))
        XCTAssertTrue(negotiation.contains(.breakthrough))
    }

    func testSearchMatchesSimplifiedTraditionalAndEnglishCaseInsensitively() {
        let fields = [
            "兵者，诡道也。",
            "《孙子兵法·计篇》",
            "Warfare rests on deception."
        ]
        XCTAssertTrue(StrategyScenario.matches(query: "詭道", fields: fields))
        XCTAssertTrue(StrategyScenario.matches(query: "兵者 计篇", fields: fields))
        XCTAssertTrue(StrategyScenario.matches(query: "deception warfare", fields: fields))
        XCTAssertFalse(StrategyScenario.matches(query: "火攻", fields: fields))
    }

    func testPreparedSearchKeepsFieldsSeparateAndRespectsAllTokens() {
        let fields = StrategyScenario.SearchFields(["谋攻", "知己知彼", "Know your enemy"])
        for query in ["謀攻", "  知己\n ENEMY  ", "know\t谋攻", "  "] {
            XCTAssertTrue(StrategyScenario.SearchQuery(query).matches(fields), query)
        }
        for query in ["攻知", "谋攻 retreat", "知彼 know 火攻"] {
            XCTAssertFalse(StrategyScenario.SearchQuery(query).matches(fields), query)
        }
    }
}
