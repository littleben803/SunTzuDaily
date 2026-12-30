#if os(iOS)
import SwiftUI
import Observation

// SwiftUI stores the environment value inline in each view and modifier.
// Share immutable sections across copies, replacing only the section being edited.
@propertyWrapper
private struct ThemeSection<Value: Sendable>: Sendable {
    private final class Snapshot: Sendable {
        let value: Value
        init(_ value: Value) { self.value = value }
    }

    private var snapshot: Snapshot

    init(wrappedValue: Value) { snapshot = Snapshot(wrappedValue) }

    var wrappedValue: Value {
        get { snapshot.value }
        set { snapshot = Snapshot(newValue) }
    }
}

/// A value snapshot can be passed to the App or a widget without a process-wide singleton.
@available(iOS 17, *)
public struct SunTzuTheme: Sendable {
    private static let vermilion = Color(rgb: 0xB81211)

    public struct Colors: Sendable {
        public var paper = Color(rgb: 0xF2E8E0)
        public var playbookPeach = Color(rgb: 0xFFE0CD)
        public var playbookSage = Color(rgb: 0xE9E5C9)
        public var playbookBlue = Color(rgb: 0xE1E5E5)
        public var highlight = Color.white
        public var shadow = Color(rgb: 0xD6C8BD)
        public var ink = Color(rgb: 0x23201D)
        public var secondary = Color(rgb: 0x6E655E)
        public var date = SunTzuTheme.vermilion
        public var premium = SunTzuTheme.vermilion
        public var emphasis = SunTzuTheme.vermilion
        public var indicator = SunTzuTheme.vermilion
        public var locked = SunTzuTheme.vermilion
        public var selected = Color(rgb: 0x914238)
        public var onPrimary = Color.white
        public var toast = Color(rgb: 0x23201D).opacity(0.90)
        public var onToast = Color(rgb: 0xF2E8E0)
        public var overlay = Color(rgb: 0xF2E8E0).opacity(0.4)
        public var accent = Color(rgb: 0x914238)
        public var edge = Color(rgb: 0xAA6440)
        public var contact = Color(rgb: 0x594334).opacity(0.24)
        public var separator = Color(rgb: 0xD9CBC0)
        public var disabledOpacity = 0.52
    }

    /// Optional per-key overrides. Unset colors follow the semantic palette.
    public struct KeyAppearance: Sendable {
        public var background: Color?
        public var foreground: Color?
    }

    /// Small controls share the paper's upper-left light source, with a shorter penumbra.
    public struct Controls: Sendable {
        public var standard = KeyAppearance()
        public var primary = KeyAppearance()
        public var lightOpacity: CGFloat = 1
        public var shadowOpacity: CGFloat = 0.30
        public var well = Color(rgb: 0xECDED3)
        public var deepWell = Color(rgb: 0xE3D2C4)
        public var hover = Color(rgb: 0xF7EEE7)
        public var shade = Color(rgb: 0x785945)
        public var contrastShade = Color(rgb: 0x594334).opacity(0.48)
        public var switchBed = Color(rgb: 0xD6C8BD)
        public var switchBedOn = Color(rgb: 0xE1C6B7)
        public var thumb = Color(rgb: 0xFFF8F0)
        public var thumbOn = Color(rgb: 0xAE5140)
        public var lift: CGFloat = 4
        public var blur: CGFloat = 5
        public var inset: CGFloat = 3
        public var innerBlur: CGFloat = 3.5
        public var hoverLift: CGFloat = 1
        public var latchedDepth: CGFloat = 1
        public var keyDownScale: CGFloat = 0.95
        public var latchedScale: CGFloat = 0.98
        public var pressedLightOpacity = 0.16
        public var contentPressedOpacity = 0.75

        /// Leave room for the full penumbra in clipped list cells.
        public var shadowMargin: CGFloat { ceil(lift + hoverLift + 3 * blur) }
    }

    public struct Metrics: Sendable {
        public var hairline: CGFloat = 0.5
        public var tiny: CGFloat = 2
        public var fine: CGFloat = 4
        public var tight: CGFloat = 6
        public var regular: CGFloat = 10
        public var rowGap: CGFloat = 14
        public var gutter: CGFloat = 18
        public var wide: CGFloat = 28
        public var contentWidth: CGFloat = 520
        public var small: CGFloat = 8
        public var gap: CGFloat = 12
        public var inset: CGFloat = 16
        public var margin: CGFloat = 20
        public var padding: CGFloat = 24
        public var cardRadius: CGFloat = 24
        public var compactCardRadius: CGFloat = 16
        public var keyRadius: CGFloat = 12
        public var reelRadius: CGFloat = 8
        public var hit: CGFloat = 44
        public var tabHeight: CGFloat = 61
        public var icon: CGFloat = 21
        public var stroke: CGFloat = 1
        public var lineSpacing: CGFloat = 5
        public var pressDepth: CGFloat = 2
        public var reelWidth: CGFloat = 41
        public var reelHeight: CGFloat = 60
        public var compactRatio: CGFloat = 0.8
        public var switchWidth: CGFloat = 62
        public var switchHeight: CGFloat = 34
        public var dialSize: CGFloat = 158
        public var dialTicks = 36
        public var artworkRatio: CGFloat = 1.68
        public var detailRatio: CGFloat = 3
        public var thumbnailRatio: CGFloat = 4
        public var fade: CGFloat = 0.12
        public var paperStep: CGFloat = 6
        public var paperAngle = 0.72
        public var bookmarkWidth: CGFloat = 4
        public var bookmarkHeight: CGFloat = 80
        public var maxCardWidth: CGFloat = 500
        public var maxTabletCardHeight: CGFloat = 804
    }

    public struct Depth: Sendable {
        public var offset: CGFloat = 6
        public var blur: CGFloat = 14
        public var inset: CGFloat = 4
        public var innerBlur: CGFloat = 10
        public var lift: CGFloat = 18
    }

    public struct Icons: Sendable {
        public var today = "square.3.layers.3d"
        public var library = "book"
        public var playbook = "scroll"
        public var wallpaper = "photo"
        public var favorite = "bookmark"
        public var saved = "bookmark.fill"
        public var settings = "gearshape"
        public var category = "mountain.2"
        public var expand = "arrow.up"
        public var close = "chevron.down"
        public var more = "chevron.right"
        public var locked = "lock"
        public var warning = "exclamationmark.circle"
        public var back = "chevron.left"
        public var dismiss = "xmark"
        public var check = "checkmark"
        public var next = "arrow.right"
        public var crown = "crown.fill"
        public var unlocked = "checkmark.seal.fill"
        public var legal = "doc.badge.gearshape"
        public var version = "info.circle"
        public var display = "slider.horizontal.3"
        public var homeWidget = "iphone"
        public var lockWidget = "lock.rectangle"
        public var privacy = "hand.raised"
        public var terms = "doc.text"
        public var purchase = "creditcard"
        public var documentError = "doc.badge.ellipsis"
        public var networkError = "wifi.exclamationmark"
        public var tap = "hand.tap"
        public var add = "plus.circle"
        public var search = "magnifyingglass"
        public var resize = "rectangle.on.rectangle"
        public var finish = "checkmark.circle"
        public var calendarAsset = "SunTzuIcon-calendar"
        public var bookAsset = "SunTzuIcon-open-book"
        public var settingsAsset = "SunTzuIcon-settings"
        public var wallpaperAsset = "SunTzuIcon-wallpaper"
        public var shareAsset = "SunTzuIcon-share"
        public var gallery = "square.grid.2x2"
        public var intro = "sparkles.rectangle.stack"
        public var widgetGallery = "rectangle.3.group"
        public var chinese = "character.bubble"
        public var english = "a.square"
        public var language = "globe"
        public var placeholder = "photo"
        public var sample = "mountain.2.fill"

        public subscript(tab: SunTzuTab) -> String {
            switch tab {
            case .today: today
            case .library: library
            case .wallpaper: wallpaper
            case .playbook: playbook
            case .settings: settings
            }
        }
    }

    @ThemeSection public var colors = Colors()
    @ThemeSection public var controls = Controls()
    @ThemeSection public var metrics = Metrics()
    @ThemeSection public var depth = Depth()
    // Locale and Dynamic Type are resolved on every environment read. Keep them inline.
    public var type = TypeScale()
    @ThemeSection public var icons = Icons()
    @ThemeSection public var navigation = Navigation()
    @ThemeSection public var list = ListStyle()
    @ThemeSection public var card = Card()
    @ThemeSection public var paywall = Paywall()
    @ThemeSection public var onboarding = Onboarding()
    @ThemeSection public var wallpaper = Wallpaper()
    @ThemeSection public var widget = Widget()
    @ThemeSection public var motion = SunTzuInteraction()
    public var flat = false
    public var highContrast = false
    public var reduceMotion = false
    public init() {}

    func spring(_ seconds: Double) -> Animation? {
        reduceMotion ? nil : .spring(duration: seconds, bounce: motion.bounce)
    }
}

private extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

@available(iOS 17, *)
@MainActor @Observable
public final class SunTzuThemeManager {
    public var theme: SunTzuTheme
    public init(_ theme: SunTzuTheme = .init()) { self.theme = theme }
}

@available(iOS 17, *)
private struct ThemeKey: EnvironmentKey {
    static let defaultValue = SunTzuTheme()
}

@available(iOS 17, *)
public extension EnvironmentValues {
    var sunTzuTheme: SunTzuTheme {
        get {
            var value = self[ThemeKey.self]
            value.type = value.type.resolved(locale: locale, size: dynamicTypeSize)
            return value
        }
        set { self[ThemeKey.self] = newValue }
    }
}

@available(iOS 17, *)
private struct ThemeScope: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var size
    var theme: SunTzuTheme

    func body(content: Content) -> some View {
        var value = theme
        value.type = theme.type.resolved(locale: locale, size: size)
        value.reduceMotion = theme.reduceMotion || reduceMotion
        value.highContrast = theme.highContrast || contrast == .increased
        if value.highContrast {
            value.colors.secondary = value.colors.ink
            value.colors.separator = value.colors.ink
        }
        return content.environment(\.sunTzuTheme, value)
            .foregroundStyle(value.colors.ink).tint(value.colors.accent)
            .font(value.type.text)
    }
}

@available(iOS 17, *)
public extension View {
    func sunTzuTheme(_ theme: SunTzuTheme) -> some View {
        modifier(ThemeScope(theme: theme))
    }
}
#endif
