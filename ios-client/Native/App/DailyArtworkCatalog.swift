import SunTzuDailyCore
import Foundation

extension DailyStrategy {
    var reading: StrategyReading? {
        guard let reading = StrategyReading.bySource[sourceID],
              reading.source == source else { return nil }
        return reading
    }
}

/// Independent of the calendar slot. A quotation keeps its commentary when the deck is reordered.
struct StrategyReading: Decodable, Sendable {
    let meaning, modern, example: ComicText
    let original: ComicText?
    let source, citation: String
    let note: String?

    static let bySource: [String: StrategyReading] = {
        guard let url = DailyArtworkCatalog.directory?.appendingPathComponent("StrategyPortraits/readings.json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: StrategyReading].self, from: data)) ?? [:]
    }()

    func text(_ section: SunTzuReadingSection, locale: Locale) -> String {
        switch section {
        case .meaning: meaning(locale)
        case .modern: modern(locale)
        case .example: example(locale)
        }
    }
}

extension ArtworkPage {
    func imageRequest(maxPixels: Int = .max) -> ArtworkRequest? {
        artworkURL.map { ArtworkRequest(portrait: $0, maxPixels: maxPixels) }
    }

    func previewRequest(size: CGSize, scale: CGFloat) -> ArtworkRequest? {
        // Cover both axes of scaledToFill. Bucket nearby sizes on resize.
        let ratio = strategy.height / max(1, strategy.width)
        let longest = max(size.height, size.width * ratio) * scale
        return imageRequest(maxPixels: min(1536, max(128, Int(ceil(longest / 128)) * 128)))
    }
}
