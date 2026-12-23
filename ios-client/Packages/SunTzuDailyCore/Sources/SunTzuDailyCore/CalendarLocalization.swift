import Foundation

private final class TraditionalChineseConverter: @unchecked Sendable {
    static let shared = TraditionalChineseConverter()
    private let lock = NSLock()
    private var cache: [String: String] = [:]

    // Post-conversion refinements for classical military texts, historical names,
    // solar terms, and standard Traditional Chinese usage.
    private static let postCorrections: [(String, String)] = [
        ("範增", "范增"),
        ("範蠡", "范蠡"),
        ("範雎", "范雎"),
        ("範仲淹", "范仲淹"),
        ("並州", "并州"),
        ("谷雨", "穀雨"),
        ("一鐘", "一鍾"),
        ("二十鐘", "二十鍾"),
        ("反復", "反覆"),
        ("精准", "精準"),
        ("標准", "標準"),
        ("水准", "水準"),
        ("准則", "準則"),
        ("瞄准", "瞄準"),
        ("准確", "準確"),
        ("不准", "不準"),
        ("啓蒙", "啟蒙"),
        ("高台", "高臺"),
        ("城台", "城臺"),
        ("將台", "將臺"),
        ("烽火台", "烽火臺"),
        ("平台", "平臺"),
        ("舞台", "舞臺"),
        ("帳台", "帳臺"),
        ("前台", "前臺"),
        ("後台", "後臺"),
        ("出台", "出臺"),
        ("站台", "站臺"),
    ]

    func convert(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        lock.lock()
        if let cached = cache[text] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let mutable = NSMutableString(string: text)
        CFStringTransform(mutable, nil, "Simplified-Traditional" as CFString, false)
        var result = mutable as String
        for (wrong, right) in Self.postCorrections where result.contains(wrong) {
            result = result.replacingOccurrences(of: wrong, with: right)
        }

        lock.lock()
        if cache.count > 4096 { cache.removeAll(keepingCapacity: true) }
        cache[text] = result
        lock.unlock()
        return result
    }
}

public extension String {
    var calendarTraditionalChinese: String {
        TraditionalChineseConverter.shared.convert(self)
    }
}

public extension Locale {
    var calendarIsChinese: Bool { identifier.lowercased().hasPrefix("zh") }

    var calendarIsTraditionalChinese: Bool {
        let lower = identifier.lowercased()
        guard lower.hasPrefix("zh") else { return false }
        return lower.contains("hant") || lower.contains("-tw") || lower.contains("_tw")
            || lower.contains("-hk") || lower.contains("_hk")
            || lower.contains("-mo") || lower.contains("_mo")
    }

    func calendarChinese(_ simplified: String) -> String {
        calendarIsTraditionalChinese ? simplified.calendarTraditionalChinese : simplified
    }

    func calendarText(_ chinese: String, _ english: String) -> String {
        guard calendarIsChinese else { return english }
        return calendarIsTraditionalChinese ? chinese.calendarTraditionalChinese : chinese
    }

    func calendarText(_ simplified: String, traditional: String, _ english: String) -> String {
        guard calendarIsChinese else { return english }
        return calendarIsTraditionalChinese ? traditional : simplified
    }

    func calendarMonth(_ month: Int) -> String {
        guard (1...12).contains(month) else { return "—" }
        return calendarIsChinese ? "\(month)月" : ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][month - 1]
    }
}

public extension CalendarDate {
    func displayDate(locale: Locale, template: String = "yMMMd") -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else { return "—" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        if locale.calendarIsTraditionalChinese {
            formatter.locale = Locale(identifier: "zh_Hant")
        } else if locale.calendarIsChinese {
            formatter.locale = Locale(identifier: "zh_Hans")
        } else {
            formatter.locale = Locale(identifier: "en_US")
        }
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}
