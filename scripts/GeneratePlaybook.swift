import Foundation

// Compile alongside the app's actual classification, localization and normalization rules.
private struct Strategy: Decodable {
    let month, day: Int
    let number, sourceID, book, topic, title, source, quoteEn, titleEn, sourceEn: String
    let lines: [String]
    var quote: String { lines.joined() }
}

private struct Reading: Decodable {
    struct Text: Decodable {
        let zh, en: String
        func localized(_ locale: Locale) -> String { locale.calendarText(zh, en) }
    }
    let source: String
    let modern, meaning, example: Text
}

@main
struct GeneratePlaybook {
    static func main() throws {
        let input = URL(fileURLWithPath: CommandLine.arguments[1])
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        func write<T: Encodable>(_ value: T, _ name: String) throws {
            let encoded = try encoder.encode(value)
            let payload = name.hasSuffix(".zlib") ? try encoded.sunTzuCompressedZlib() : encoded
            try payload.write(to: output.appendingPathComponent(name))
        }
        func read<T: Decodable>(_ name: String) throws -> [String: T] {
            let url = input.appendingPathComponent(name)
            let raw = try Data(contentsOf: url)
            let data = name.hasSuffix(".zlib") ? try raw.sunTzuDecompressedZlib() : raw
            return try JSONDecoder().decode([String: T].self, from: data)
        }
        let cards: [String: Strategy] = try read("index.json")
        let readingsFile = FileManager.default.fileExists(atPath: input.appendingPathComponent("readings.zlib").path)
            ? "readings.zlib" : "readings.json"
        let readings: [String: Reading] = try read(readingsFile)
        var dates = Set<CalendarDate>()
        var tags = [String: [StrategyScenario]]()
        let ids = cards.keys.sorted()
        // DailyArtworkCatalog requires one row for every date, including February 29.
        guard cards.count == 366 else { throw InvalidIndex("Expected 366 calendar cards, got \(cards.count)") }
        for (id, s) in cards {
            let date = try CalendarDate(year: 2028, month: s.month, day: s.day)
            guard id == s.number, dates.insert(date).inserted,
                  readings[s.sourceID]?.source == s.source else {
                throw InvalidIndex("Invalid ID, duplicate date or mismatched reading for \(id)")
            }
            tags[id] = StrategyScenario.scenarios(book: s.book, topic: s.topic, title: s.title,
                                                   quote: s.quote, source: s.source)
        }
        func topics(leap: Bool) -> [String: PlaybookTopics.Topic] {
            var result = [String: PlaybookTopics.Topic]()
            var usedPreviews = Set<String>()
            for scenario in StrategyScenario.allCases {
                let members = ids.filter { id in
                    let s = cards[id]!
                    return (leap || s.month != 2 || s.day != 29) && tags[id]!.contains(scenario)
                }
                let primaryFresh = members.filter { tags[$0]?.first == scenario && !usedPreviews.contains($0) }
                let secondaryFresh = members.filter { tags[$0]?.first != scenario && !usedPreviews.contains($0) }
                let fallback = members.filter { usedPreviews.contains($0) }
                let previews = Array((primaryFresh + secondaryFresh + fallback).prefix(2))
                usedPreviews.formUnion(previews)
                result[scenario.rawValue] = .init(count: members.count, previews: previews)
            }
            return result
        }
        try write(PlaybookTopics(tags: tags, regular: topics(leap: false), leap: topics(leap: true)), "topics.json")
        for language in ["zh-Hans", "en"] {
            let locale = Locale(identifier: language)
            var rows = [String: StrategyScenario.SearchFields]()
            for (id, s) in cards {
                let reading = readings[s.sourceID]!
                let fields = [s.quote, s.title, s.source, s.topic, s.book, s.quoteEn, s.titleEn, s.sourceEn,
                              reading.modern.localized(locale), reading.meaning.localized(locale),
                              reading.example.localized(locale)]
                rows[id] = StrategyScenario.SearchFields(fields)
            }
            try write(rows, PlaybookTopics.searchFile(for: locale))
        }
    }

    struct InvalidIndex: Error {
        let reason: String
        init(_ reason: String) { self.reason = reason }
    }
}
