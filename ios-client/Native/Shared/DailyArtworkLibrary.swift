import SunTzuDailyCore
import Foundation

/// The Q number identifies the same month and day in every year.
struct DailyStrategy: Decodable, Sendable {
    enum Side: String, Decodable, Sendable { case left, right }
    let month, day: Int
    let number, sourceID, book, source, title, topic, kind, scene: String
    let quoteEn, sourceEn, titleEn: String
    let comicID, passage: String?
    let lines: [String]
    let align, titleAlign, wallAlign: Side
    let topWash, bottomShade, wallShade: Double
    let width, height, font, cropBias, lift, wallInset: CGFloat

    var filename: String { "StrategyPortraits/\(number)-V.avif" }
    var quote: String { lines.joined() }

    func localizedLines(_ locale: Locale) -> [String] { lines.map { locale.calendarChinese($0) } }
    func localizedQuote(_ locale: Locale) -> String { locale.calendarText(quote, quoteEn) }
    func localizedSource(_ locale: Locale) -> String { locale.calendarText(source, sourceEn) }
    func localizedTitle(_ locale: Locale) -> String { locale.calendarText(title, titleEn) }
    func localizedBook(_ locale: Locale) -> String {
        locale.calendarText(book, book == "三十六计" ? "The Thirty-Six Stratagems" : "The Art of War")
    }
    func localizedKind(_ locale: Locale) -> String {
        if locale.calendarIsChinese { return locale.calendarChinese(kind) }
        switch kind {
        case "正文": return "Original Text"
        case "古注": return "Classical Commentary"
        case "注中引语": return "Quoted in Commentary"
        case "计文": return "Stratagem Text"
        case "按语": return "Editorial Note"
        case "总说": return "General Introduction"
        default: return kind
        }
    }
}

struct ArtworkPage: Identifiable, Sendable {
    let strategy: DailyStrategy
    var id: String { strategy.number }

    var month: Int { strategy.month }
    var day: Int { strategy.day }
    var artworkURL: URL? { DailyArtworkCatalog.directory?.appendingPathComponent(strategy.filename) }
}

enum DailyArtworkCatalog {
    static let directory = SunTzuResources.bundle?.resourceURL?.appendingPathComponent("DailyArtwork", isDirectory: true)

    static let pages: [ArtworkPage] = {
        guard let url = directory?.appendingPathComponent("StrategyPortraits/index.json"),
              let data = try? Data(contentsOf: url),
              let rows = try? JSONDecoder().decode([String: DailyStrategy].self, from: data),
              rows.count == 366 else { return [] }
        var dates = Set<Int>()
        for (id, row) in rows {
            guard id == row.number, (try? CalendarDate(year: 2028, month: row.month, day: row.day)) != nil,
                  dates.insert(row.month * 100 + row.day).inserted else { return [] }
        }
        return rows.values.map { ArtworkPage(strategy: $0) }.sorted { $0.id < $1.id }
    }()

    private static let byID = Dictionary(uniqueKeysWithValues: pages.map { ($0.id, $0) })
    private static let byMonthDay = Dictionary(uniqueKeysWithValues: pages.map { ($0.month * 100 + $0.day, $0) })

    static func page(contentID: String) -> ArtworkPage? { byID[contentID] }
    static func page(for date: CalendarDate) -> ArtworkPage? { byMonthDay[date.month * 100 + date.day] }
}
