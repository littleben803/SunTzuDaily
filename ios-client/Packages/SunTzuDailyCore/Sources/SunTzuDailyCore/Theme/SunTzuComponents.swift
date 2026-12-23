#if os(iOS)
import SwiftUI

@available(iOS 17, *)
public struct SunTzuProgress: View {
    @Environment(\.sunTzuTheme) private var theme
    private let title: String?
    public init(_ title: String? = nil) { self.title = title }
    public var body: some View {
        Group {
            if let title { ProgressView { Text(title).font(theme.type.text) } }
            else { ProgressView() }
        }
        .progressViewStyle(.circular)
    }
}

@available(iOS 17, *)
public struct SunTzuDivider: View {
    public enum Kind { case reading, year, benefit }
    @Environment(\.sunTzuTheme) private var theme
    private let kind: Kind
    public init(_ kind: Kind = .reading) { self.kind = kind }
    public var body: some View {
        let m = theme.metrics
        Group {
            switch kind {
            case .reading:
                Rectangle().fill(theme.colors.separator).frame(height: m.stroke).padding(.horizontal, m.padding)
            case .year:
                Rectangle().fill(theme.colors.separator.opacity(theme.navigation.dividerOpacity))
                    .frame(width: m.stroke, height: theme.navigation.dividerHeight)
            case .benefit:
                Rectangle().fill(theme.colors.secondary.opacity(theme.paywall.ruleOpacity))
                    .frame(width: m.hairline, height: theme.paywall.ruleHeight)
            }
        }.accessibilityHidden(true)
    }
}

@available(iOS 17, *)
public struct SunTzuLockBadge: View {
    @Environment(\.sunTzuTheme) private var theme
    public init() {}
    public var body: some View {
        let card = theme.card
        Image(systemName: theme.icons.locked)
            .font(theme.type.symbol(size: card.lockIcon, weight: .semibold))
            .foregroundStyle(theme.colors.locked)
            .frame(width: card.lockSize, height: card.lockSize)
            .background(theme.colors.paper, in: Circle())
            .overlay(Circle().strokeBorder(theme.colors.separator, lineWidth: card.lockStroke))
            .accessibilityHidden(true)
    }
}

@available(iOS 17, *)
public struct SunTzuLockedPreview: ViewModifier {
    @Environment(\.sunTzuTheme) private var theme
    private let cornerRadius: CGFloat
    public init(cornerRadius: CGFloat) { self.cornerRadius = cornerRadius }
    public func body(content: Content) -> some View {
        content.blur(radius: theme.card.lockBlur)
            .overlay { theme.colors.overlay }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay { SunTzuLockBadge() }
    }
}

@available(iOS 17, *)
public struct SunTzuToast: View {
    @Environment(\.sunTzuTheme) private var theme
    private let message: String
    public init(_ message: String) { self.message = message }
    public var body: some View {
        Text(message).font(theme.type.caption).foregroundStyle(theme.colors.onToast)
            .padding(.horizontal, theme.metrics.gutter).padding(.vertical, theme.metrics.gap)
            .background(theme.colors.toast, in: Capsule())
            .allowsHitTesting(false)
    }
}

@available(iOS 17, *)
public struct SunTzuPageIndicator: View {
    @Environment(\.sunTzuTheme) private var theme
    private let page: Int
    private let count: Int
    public init(page: Int, count: Int) { self.page = page; self.count = count }
    public var body: some View {
        HStack(spacing: theme.metrics.regular) {
            ForEach(0..<count, id: \.self) { index in
                Circle().fill(index == page ? theme.colors.indicator :
                                theme.colors.secondary.opacity(theme.onboarding.inactiveOpacity))
                    .frame(width: theme.onboarding.dot, height: theme.onboarding.dot)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(page + 1) / \(count)"))
    }
}

@available(iOS 17, *)
public struct SunTzuListRow: View {
    @Environment(\.sunTzuTheme) private var theme
    private let title: String
    private let icon: String
    private let value: String?
    public init(_ title: String, icon: String, value: String? = nil) {
        self.title = title
        self.icon = icon
        self.value = value
    }
    public var body: some View {
        HStack {
            Label(title, systemImage: icon).symbolRenderingMode(.monochrome).font(theme.type.text)
            if let value {
                Spacer()
                SunTzuNote(value).multilineTextAlignment(.trailing)
            }
        }
    }
}

@available(iOS 17, *)
public struct SunTzuListHeader: View {
    @Environment(\.sunTzuTheme) private var theme
    private let title: String
    public init(_ title: String) { self.title = title }
    public var body: some View {
        Text(title).font(theme.type.caption).foregroundStyle(theme.colors.ink).textCase(nil)
    }
}

@available(iOS 17, *)
public struct SunTzuNote: View {
    @Environment(\.sunTzuTheme) private var theme
    private let message: String
    public init(_ message: String) { self.message = message }
    public var body: some View {
        Text(message).font(theme.type.note).foregroundStyle(theme.colors.secondary)
    }
}

@available(iOS 17, *)
public extension View {
    func sunTzuShadow(_ shadow: SunTzuTheme.Shadow, color: Color) -> some View {
        self.shadow(color: color.opacity(shadow.opacity), radius: shadow.radius, x: shadow.x, y: shadow.y)
    }

    func sunTzuTextHalo(_ halo: SunTzuTheme.TextHalo, color: Color) -> some View {
        shadow(color: color, radius: halo.radius, x: -halo.offset, y: -halo.offset)
            .shadow(color: color, radius: halo.radius, x: halo.offset, y: halo.offset)
            .shadow(color: color, radius: halo.blur)
    }

    func sunTzuListRows() -> some View { modifier(ThemedRows()) }
    func sunTzuList() -> some View { modifier(ThemedList()) }
    func sunTzuWallpaperFrame() -> some View { modifier(WallpaperFrame()) }
    func sunTzuWallpaperShadow() -> some View { modifier(WallpaperShadow()) }
}

@available(iOS 17, *)
private struct ThemedRows: ViewModifier {
    @Environment(\.sunTzuTheme) private var theme
    func body(content: Content) -> some View {
        content.listRowBackground(theme.colors.paper).listRowSeparatorTint(theme.colors.separator)
    }
}

@available(iOS 17, *)
private struct ThemedList: ViewModifier {
    @Environment(\.sunTzuTheme) private var theme
    func body(content: Content) -> some View {
        content.font(theme.type.text)
            .toggleStyle(SunTzuSwitchStyle())
            .scrollContentBackground(.hidden)
            .background(theme.colors.paper.ignoresSafeArea())
    }
}

@available(iOS 17, *)
private struct WallpaperFrame: ViewModifier {
    @Environment(\.sunTzuTheme) private var theme
    func body(content: Content) -> some View {
        let w = theme.wallpaper
        let shape = RoundedRectangle(cornerRadius: w.radius, style: .continuous)
        content.clipShape(shape)
            .overlay { shape.strokeBorder(w.rim, lineWidth: w.rimWidth) }
            .overlay {
                RoundedRectangle(cornerRadius: max(0, w.radius - theme.metrics.stroke), style: .continuous)
                    .strokeBorder(theme.colors.separator.opacity(w.innerOpacity), lineWidth: theme.metrics.hairline)
                    .padding(w.innerInset)
            }
    }
}

@available(iOS 17, *)
private struct WallpaperShadow: ViewModifier {
    @Environment(\.sunTzuTheme) private var theme
    func body(content: Content) -> some View {
        let w = theme.wallpaper, ink = theme.colors.secondary
        content
            .shadow(color: ink.opacity(theme.flat ? 0 : w.nearOpacity), radius: w.nearBlur, y: w.nearOffset)
            .shadow(color: ink.opacity(theme.flat ? 0 : w.farOpacity), radius: w.farBlur, y: w.farOffset)
    }
}

@available(iOS 17, *)
public struct SunTzuBenefitRow: View {
    @Environment(\.sunTzuTheme) private var theme
    private let title: String
    private let asset: String
    private let compact: Bool
    public init(_ title: String, asset: String, compact: Bool = false) {
        self.title = title
        self.asset = asset
        self.compact = compact
    }
    public var body: some View {
        let size = compact ? theme.paywall.introBenefit : theme.paywall.benefit
        HStack(spacing: compact ? theme.metrics.rowGap : theme.metrics.inset) {
            Image(asset).renderingMode(.template).resizable().scaledToFit()
                .frame(width: size.width, height: size.height)
                .foregroundStyle(theme.colors.premium).accessibilityHidden(true)
            if !compact { SunTzuDivider(.benefit) }
            Text(title).font(theme.type.text).foregroundStyle(theme.colors.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 17, *)
public struct SunTzuStepCard: View {
    @Environment(\.sunTzuTheme) private var theme
    @ScaledMetric(relativeTo: .headline) private var scale: CGFloat = 1
    private let number: Int
    private let icon: String
    private let title: String
    private let detail: String
    public init(number: Int, icon: String, title: String, detail: String) {
        self.number = number
        self.icon = icon
        self.title = title
        self.detail = detail
    }
    public var body: some View {
        let m = theme.metrics, c = theme.colors
        let side = theme.list.badge * scale
        HStack(alignment: .top, spacing: m.gap) {
            Text(number, format: .number).font(theme.type.font(.step))
                .foregroundStyle(c.emphasis).frame(width: side, height: side)
                .background(c.emphasis.opacity(theme.list.badgeOpacity), in: Circle())
                .accessibilityLabel(theme.type.locale.calendarText("第\(number)步", "Step \(number)"))
            VStack(alignment: .leading, spacing: m.tight) {
                HStack(alignment: .firstTextBaseline, spacing: m.tight) {
                    Image(systemName: icon).foregroundStyle(c.emphasis).accessibilityHidden(true)
                    Text(title)
                }.font(theme.type.subtitle)
                Text(detail).font(theme.type.note).lineSpacing(theme.list.guideLineSpacing)
            }
            .foregroundStyle(c.ink).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(m.rowGap)
        .sunTzuSurface(.raised, radius: m.compactCardRadius)
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 17, *)
public extension View {
    func sunTzuInlineNavigation(title: String) -> some View {
        modifier(SunTzuInlineNavigation(title: title))
    }
}

@available(iOS 17, *)
private struct SunTzuInlineNavigation: ViewModifier {
    @Environment(\.sunTzuTheme) private var theme
    let title: String

    func body(content: Content) -> some View {
        content.navigationTitle("")
            .toolbarBackground(theme.colors.paper, for: .navigationBar)
            .tint(theme.colors.accent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(theme.type.navigation)
                        .lineLimit(1)
                        .minimumScaleFactor(theme.navigation.titleScale)
                }
            }
    }
}
#endif
