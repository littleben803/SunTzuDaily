import Foundation

public enum ContentLanguagePreference: String, CaseIterable, Codable, Sendable {
    case system
    case chinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case english = "en"

    public func resolvedLanguage(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        switch self {
        case .chinese: return "zh-Hans"
        case .traditionalChinese: return "zh-Hant"
        case .english: return "en"
        case .system:
            guard let first = preferredLanguages.first?.lowercased(), first.hasPrefix("zh") else {
                return "en"
            }
            if first.contains("hant") || first.contains("-tw") || first.contains("_tw")
                || first.contains("-hk") || first.contains("_hk")
                || first.contains("-mo") || first.contains("_mo") {
                return "zh-Hant"
            }
            return "zh-Hans"
        }
    }
}
