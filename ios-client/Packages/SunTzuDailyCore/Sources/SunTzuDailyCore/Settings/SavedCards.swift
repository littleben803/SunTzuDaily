import Foundation

/// IDs are annual, so a card appears at most once even after a year changes.
/// The year preserves the original date (including February 29) for display.
public struct SavedCards: Equatable, Sendable {
    public static let freeLimit = 5

    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public let id: String
        public let year: Int
    }

    public private(set) var entries: [Entry]

    public init(data: Data = Data()) {
        let decoded = (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
        var seen = Set<String>()
        entries = decoded.filter { !$0.id.isEmpty && (1...9999).contains($0.year) && seen.insert($0.id).inserted }
    }

    public func encoded() throws -> Data {
        try JSONEncoder().encode(entries)
    }

    public func contains(_ id: String) -> Bool {
        entries.contains { $0.id == id }
    }

    public func canSave(id: String, hasFullAccess: Bool) -> Bool {
        hasFullAccess || contains(id) || entries.count < Self.freeLimit
    }

    public mutating func set(_ saved: Bool, id: String, year: Int) {
        guard saved != contains(id), !id.isEmpty, (1...9999).contains(year) else { return }
        if saved {
            entries.insert(Entry(id: id, year: year), at: 0)
        } else {
            entries.removeAll { $0.id == id }
        }
    }
}
