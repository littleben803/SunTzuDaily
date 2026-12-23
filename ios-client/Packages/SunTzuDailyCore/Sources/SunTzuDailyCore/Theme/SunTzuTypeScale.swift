#if os(iOS)
import CoreText
import SwiftUI
import UIKit

@available(iOS 17, *)
public extension SunTzuTheme {
    /// App text is scaled per environment. Artwork uses the same faces at fixed canvas sizes.
    struct TypeScale: Sendable {
        public enum Face: String, Sendable {
            case chinese = "SourceHanSerifSC-Bold"
            case english = "SourceSerif4Roman-ExtraLight"
            case number = "LibreBodoni-Regular"

            private var resource: (String, String) {
                switch self {
                case .chinese: ("SourceHanSerifSC-Bold", "otf")
                case .english: ("SourceSerif4", "ttf")
                case .number: ("LibreBodoni", "ttf")
                }
            }

            private func register() {
                let bundle = Bundle.main.bundleURL
                let owner = bundle.pathExtension == "appex"
                    ? Bundle(url: bundle.deletingLastPathComponent().deletingLastPathComponent())
                    : Bundle.main
                let (file, ext) = resource
                guard let url = owner?.url(forResource: file, withExtension: ext) else {
                    assertionFailure("Missing bundled typeface: \(file)")
                    return
                }
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }

            private static let chineseRegistration: Void = Face.chinese.register()
            private static let englishRegistration: Void = Face.english.register()
            private static let numberRegistration: Void = Face.number.register()

            /// The variable font's PostScript name identifies its default instance, not the requested weight.
            public func fixed(size: CGFloat, weight: Int = 600) -> Font {
                switch self {
                case .chinese: _ = Self.chineseRegistration
                case .english: _ = Self.englishRegistration
                case .number: _ = Self.numberRegistration
                }
                var descriptor = CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: rawValue] as CFDictionary)
                if self != .chinese {
                    descriptor = CTFontDescriptorCreateCopyWithVariation(
                        descriptor, NSNumber(value: 0x77676874), CGFloat(self == .number ? 700 : weight)) // wght
                }
                if self == .english {
                    descriptor = CTFontDescriptorCreateCopyWithVariation(
                        descriptor, NSNumber(value: 0x6F70737A), min(60, max(8, size))) // opsz
                }
                return Font(CTFontCreateWithFontDescriptor(descriptor, size, nil))
            }
        }

        public enum Role: Sendable {
            case display, heading, navigation, subtitle, text, action, caption, label, note
            case quote, compactQuote, date, todayDay, price, priceStatus, step
        }

        public var quoteSize: CGFloat = 32
        public var detailSize: CGFloat = 21
        public var locale = Locale.current
        public var dynamicTypeSize: DynamicTypeSize = .large

        public init() {}

        public func resolved(locale: Locale, size: DynamicTypeSize) -> Self {
            var copy = self
            copy.locale = locale
            copy.dynamicTypeSize = size
            return copy
        }

        private func spec(_ role: Role) -> (CGFloat, UIFont.TextStyle, Int) {
            switch role {
            case .display: (30, .largeTitle, 700)
            case .heading: (24, .title2, 700)
            case .navigation: (18, .headline, 600)
            case .subtitle: (17, .headline, 600)
            case .text: (17, .body, 400)
            case .action: (15, .subheadline, 600)
            case .caption: (13, .footnote, 500)
            case .label: (12, .caption2, 600)
            case .note: (13, .footnote, 400)
            case .quote: (quoteSize, .largeTitle, 700)
            case .compactQuote: (detailSize, .title3, 700)
            case .date: (34, .largeTitle, 700)
            case .todayDay: (64, .largeTitle, 700)
            case .price: (32, .title1, 700)
            case .priceStatus: (17, .body, 500)
            case .step: (17, .headline, 700)
            }
        }

        private var face: Face { locale.calendarIsChinese ? .chinese : .english }

        public func font(_ role: Role, face override: Face? = nil) -> Font {
            let (points, style, weight) = spec(role)
            let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
            let size = UIFontMetrics(forTextStyle: style).scaledValue(for: points, compatibleWith: traits)
            let numeric = role == .date || role == .todayDay || role == .price || role == .step
            return (override ?? (numeric ? .number : face)).fixed(size: size, weight: weight)
        }

        public var display: Font { font(.display) }
        public var heading: Font { font(.heading) }
        public var navigation: Font { font(.navigation) }
        public var subtitle: Font { font(.subtitle) }
        public var text: Font { font(.text) }
        public var action: Font { font(.action) }
        public var caption: Font { font(.caption) }
        public var label: Font { font(.label) }
        public var note: Font { font(.note) }
        public var date: Font { font(.date) }
        public func price(showingAmount: Bool) -> Font { font(showingAmount ? .price : .priceStatus) }
        public func quote(compact: Bool) -> Font { font(compact ? .compactQuote : .quote) }

        /// Preserve all separators, localized words and date order supplied by the formatter.
        public func dateText(_ string: String, role: Role, fixedSize: CGFloat? = nil) -> Text {
            let words = fixedSize.map { face.fixed(size: $0, weight: 700) } ?? font(role)
            let digits = fixedSize.map { Face.number.fixed(size: $0) } ?? font(role, face: .number)
            var result = AttributedString(string)
            result.font = words
            for range in string.ranges(of: /[0-9]+/) {
                if let start = AttributedString.Index(range.lowerBound, within: result),
                   let end = AttributedString.Index(range.upperBound, within: result) {
                    result[start..<end].font = digits
                }
            }
            return Text(result)
        }

        /// SF Symbols retain their own metrics, independent of the reading face.
        public func symbol(size: CGFloat, weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight)
        }

        /// Illustration and miniature screen text must not depend on the reader's Dynamic Type size.
        public func canvasNumber(size: CGFloat) -> Font { Face.number.fixed(size: size) }

        public func canvas(size: CGFloat, chinese: Bool? = nil, title: Bool = false) -> Font {
            let face: Face = (chinese ?? locale.calendarIsChinese) ? .chinese : .english
            return face.fixed(size: size, weight: title ? 700 : 600)
        }
    }
}
#endif
