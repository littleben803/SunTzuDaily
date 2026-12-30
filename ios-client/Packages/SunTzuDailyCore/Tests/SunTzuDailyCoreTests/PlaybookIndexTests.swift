import Foundation
import XCTest
@testable import SunTzuDailyCore

#if os(macOS)
// Host-side parity check against the shipped deck. No app bundle or simulator required.
final class PlaybookIndexTests: XCTestCase {
    private struct Card: Decodable {
        let sourceID, book, topic, title, source, quoteEn, titleEn, sourceEn: String
        let lines: [String]
        let month, day: Int
    }
    private struct Reading: Decodable {
        let source: String
        let modern, meaning, example: ComicText
    }

    private func load<T: Decodable>(_ file: String) throws -> T {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../../Native/Resources/DailyArtwork")
        let raw = try Data(contentsOf: root.appendingPathComponent(file))
        let data = file.hasSuffix(".zlib") ? try raw.sunTzuDecompressedZlib() : raw
        return try JSONDecoder().decode(T.self, from: data)
    }

    func testTopicMembershipCountsAndFreeAccess() throws {
        let cards: [String: Card] = try load("StrategyPortraits/index.json")
        let index: PlaybookTopics = try load("Playbook/topics.json")
        XCTAssertEqual(Set(cards.keys), Set(index.tags.keys))
        for (id, s) in cards {
            XCTAssertEqual(index.scenarios(for: id), StrategyScenario.scenarios(
                book: s.book, topic: s.topic, title: s.title, quote: s.lines.joined(), source: s.source), id)
        }
        for year in [2026, 2028] {
            let ids = cards.filter { CalendarDate.isLeapYear(year) || $0.value.month != 2 || $0.value.day != 29 }.keys.sorted()
            var global = Set<String>()
            var usedPreviews = Set<String>()
            for topic in StrategyScenario.allCases {
                let members = ids.filter { index.scenarios(for: $0).contains(topic) }
                XCTAssertEqual(index.counts(year: year)[topic], members.count)
                let primaryFresh = members.filter { index.scenarios(for: $0).first == topic && !usedPreviews.contains($0) }
                let secondaryFresh = members.filter { index.scenarios(for: $0).first != topic && !usedPreviews.contains($0) }
                let fallback = members.filter { usedPreviews.contains($0) }
                let free = Array((primaryFresh + secondaryFresh + fallback).prefix(2))
                usedPreviews.formUnion(free)
                XCTAssertEqual(Set(ids.filter { index.canPreview($0, in: topic, year: year) }), Set(free))
                global.formUnion(free)
            }
            XCTAssertEqual(global.count, StrategyScenario.allCases.count * 2)
            XCTAssertEqual(Set(ids.filter { index.canPreview($0, in: nil, year: year) }), global)
        }
    }

    func testAllLocalizedSearchFieldsMatchOriginalRuntimePreparation() throws {
        let cards: [String: Card] = try load("StrategyPortraits/index.json")
        let readings: [String: Reading] = try load("StrategyPortraits/readings.zlib")
        for (language, file) in [("zh_CN", "zh"), ("zh_TW", "zh"), ("en_US", "en")] {
            let locale = Locale(identifier: language)
            XCTAssertEqual(PlaybookTopics.searchFile(for: locale), "search-\(file).zlib")
            let rows: [String: StrategyScenario.SearchFields] = try load("Playbook/search-\(file).zlib")
            XCTAssertEqual(Set(cards.keys), Set(rows.keys))
            let sourceLocale = locale.calendarIsChinese ? Locale(identifier: "zh-Hans") : locale
            for (id, s) in cards {
                let reading = try XCTUnwrap(readings[s.sourceID])
                XCTAssertEqual(reading.source, s.source)
                let fields = [s.lines.joined(), s.title, s.source, s.topic, s.book, s.quoteEn, s.titleEn, s.sourceEn,
                              reading.modern(sourceLocale), reading.meaning(sourceLocale), reading.example(sourceLocale)]
                if rows[id] != StrategyScenario.SearchFields(fields) {
                    XCTFail("Stale search fields for \(language) \(id)")
                }
            }
        }
    }
}
#endif
