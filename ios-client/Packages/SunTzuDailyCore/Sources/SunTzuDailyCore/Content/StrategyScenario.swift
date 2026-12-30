import Foundation

public enum StrategyScenario: String, CaseIterable, Identifiable, Codable, Sendable {
    case planning
    case negotiation
    case leadership
    case breakthrough
    case defense
    case insight

    public var id: String { rawValue }

    public func title(_ locale: Locale) -> String {
        switch self {
        case .planning: locale.calendarText("战略布局", "Planning")
        case .negotiation: locale.calendarText("博弈谈判", "Negotiation")
        case .leadership: locale.calendarText("带兵管理", "Leadership")
        case .breakthrough: locale.calendarText("破局应变", "Breakthrough")
        case .defense: locale.calendarText("逆境止损", "Resilience")
        case .insight: locale.calendarText("识人察势", "Insight")
        }
    }

    public var icon: String {
        switch self {
        case .planning: "map"
        case .negotiation: "scale.3d"
        case .leadership: "person.3"
        case .breakthrough: "bolt"
        case .defense: "shield"
        case .insight: "eye"
        }
    }

    /// Maps every daily strategy to at least one practical modern decision scenario.
    public static func scenarios(book: String, topic: String, title: String, quote: String, source: String) -> [StrategyScenario] {
        let combined = "\(book) \(topic) \(title) \(quote) \(source)"
        var result: [StrategyScenario] = []

        if containsAny(combined, ["计篇", "谋攻", "形篇", "五事", "七问", "庙算", "多算", "全胜", "伐谋", "伐交", "先胜", "大局", "远交", "布局", "筹谋", "算"]) {
            result.append(.planning)
        }
        if containsAny(combined, ["诡道", "虚实", "示形", "利", "诱", "假", "借", "瞒", "笑里", "抛砖", "欲擒", "反客", "连环", "美人", "反间", "空城", "谈判", "离间", "欺"]) {
            result.append(.negotiation)
        }
        if containsAny(combined, ["将", "道", "同心", "御众", "治军", "赏罚", "仁", "信", "严", "士卒", "军令", "指挥", "用人", "众", "民", "纪律", "团结", "人心"]) {
            result.append(.leadership)
        }
        if containsAny(combined, ["势篇", "军争", "九变", "出奇", "奇正", "避实", "击虚", "声东", "围魏", "暗度", "釜底", "擒贼", "火攻", "速", "疾", "变", "三十六计", "攻"]) {
            result.append(.breakthrough)
        }
        if containsAny(combined, ["慎战", "守", "不败", "久战", "止", "退", "走为上", "脱壳", "险", "危", "死生", "绝境", "九地", "苦肉", "以逸待劳", "隔岸", "怒", "戒", "稳"]) {
            result.append(.defense)
        }
        if containsAny(combined, ["用间", "行军", "地形", "察", "知彼", "知己", "天时", "地利", "情", "兆", "机", "候", "草", "风", "侦", "视", "明", "智"]) {
            result.append(.insight)
        }

        if result.isEmpty {
            result.append(book == "三十六计" ? .breakthrough : .planning)
        }
        return result
    }

    /// Case-insensitive, simplified/traditional-tolerant multi-token search matching.
    public static func matches(query: String, fields: [String]) -> Bool {
        SearchQuery(query).matches(SearchFields(fields))
    }

    /// Retain field boundaries so a token cannot span a title and a quotation.
    public struct SearchFields: Codable, Equatable, Sendable {
        fileprivate let values: [String]

        public init(_ fields: [String]) {
            values = fields.map(StrategyScenario.normalize)
        }
    }

    public struct SearchQuery: Sendable {
        private let tokens: [String]

        public init(_ query: String) {
            tokens = query.components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .map(StrategyScenario.normalize)
        }

        public func matches(_ fields: SearchFields) -> Bool {
            tokens.allSatisfy { token in
                fields.values.contains { $0.contains(token) }
            }
        }
    }

    private static func normalize(_ value: String) -> String {
        let mutable = NSMutableString(string: value.lowercased())
        CFStringTransform(mutable, nil, "Traditional-Simplified" as CFString, false)
        return mutable as String
    }

    private static func containsAny(_ text: String, _ keywords: [String]) -> Bool {
        keywords.contains { text.contains($0) }
    }
}
