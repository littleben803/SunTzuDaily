import Foundation

/// Generated from the unfiltered calendar deck by scripts/rebuild_playbook_indexes.py.
public struct PlaybookTopics: Codable, Sendable {
    struct Topic: Codable, Sendable {
        let count: Int
        let previews: [String]
    }

    let tags: [String: [StrategyScenario]]
    let regular: [String: Topic]
    let leap: [String: Topic]

    public func scenarios(for id: String) -> [StrategyScenario] { tags[id] ?? [] }

    private func topics(year: Int) -> [String: Topic] {
        CalendarDate.isLeapYear(year) ? leap : regular
    }

    public func counts(year: Int) -> [StrategyScenario: Int] {
        let entries = topics(year: year)
        return Dictionary(uniqueKeysWithValues: StrategyScenario.allCases.map {
            ($0, entries[$0.rawValue]?.count ?? 0)
        })
    }

    public func canPreview(_ id: String, in scenario: StrategyScenario?, year: Int) -> Bool {
        let entries = topics(year: year)
        if let scenario { return entries[scenario.rawValue]?.previews.contains(id) == true }
        return entries.values.contains { $0.previews.contains(id) }
    }

    public static func searchFile(for locale: Locale) -> String {
        locale.calendarIsChinese ? "search-zh.zlib" : "search-en.zlib"
    }
}
