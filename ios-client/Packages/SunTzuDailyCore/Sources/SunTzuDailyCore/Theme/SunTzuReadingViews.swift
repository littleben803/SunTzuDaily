#if os(iOS)
import SwiftUI

@available(iOS 17, *)
public struct SunTzuTabBar: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var size
    @Binding private var selection: SunTzuTab
    @Binding private var pressedTab: SunTzuTab?
    @State private var selectionFeedback = false
    private let vertical: Bool

    public init(selection: Binding<SunTzuTab>, vertical: Bool = false,
                pressedTab: Binding<SunTzuTab?> = .constant(nil)) {
        _selection = selection
        _pressedTab = pressedTab
        self.vertical = vertical
    }

    public var body: some View {
        let m = theme.metrics
        let layout = vertical ? AnyLayout(VStackLayout(spacing: m.gap)) : AnyLayout(HStackLayout(spacing: m.small))
        layout {
            ForEach(SunTzuTab.allCases, id: \.self) { item in
                Button {
                    guard selection != item else { return }
                    selection = item
                    selectionFeedback.toggle()
                } label: {
                    VStack(spacing: m.fine) {
                        Image(systemName: theme.icons[item]).font(theme.type.symbol(size: m.icon))
                        if !size.isAccessibilitySize || vertical {
                            Text(item.title(locale)).font(theme.type.label).lineLimit(1).minimumScaleFactor(0.75)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: m.tabHeight)
                    .modifier(TabKeyPressure(item: item, pressedTab: $pressedTab))
                }
                .buttonStyle(SunTzuKeyStyle(.interlocking, selected: selection == item))
                .accessibilityLabel(item.title(locale))
                .accessibilityIdentifier("tab.\(item)")
            }
        }
        .sensoryFeedback(.selection, trigger: selectionFeedback)
    }
}

/// Observe the button's native press lifecycle, including drag-out cancellation.
@available(iOS 17, *)
private struct TabKeyPressure: ViewModifier {
    @Environment(\.sunTzuKeyPressed) private var pressed
    let item: SunTzuTab
    @Binding var pressedTab: SunTzuTab?

    func body(content: Content) -> some View {
        content
            .onChange(of: pressed) { _, down in
                if down { pressedTab = item }
                else if pressedTab == item { pressedTab = nil }
            }
            .onDisappear { if pressedTab == item { pressedTab = nil } }
    }
}

@available(iOS 17, *)
public struct SunTzuReadingPicker: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var size
    @Binding private var selection: SunTzuReadingSection
    @State private var selectionFeedback = false
    public init(selection: Binding<SunTzuReadingSection>) { _selection = selection }

    public var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: theme.metrics.gap))
            : AnyLayout(HStackLayout(spacing: theme.metrics.gap))
        layout {
            ForEach(SunTzuReadingSection.allCases, id: \.self) { section in
                Button {
                    guard selection != section else { return }
                    selection = section
                    selectionFeedback.toggle()
                } label: {
                    Text(section.title(locale)).frame(maxWidth: .infinity)
                }
                .buttonStyle(SunTzuKeyStyle(.interlocking, selected: section == selection))
            }
        }
        .sensoryFeedback(.selection, trigger: selectionFeedback)
    }
}

/// Presentation data only. Art is provided by the host, never loaded by the theme.
@available(iOS 17, *)
public struct SunTzuCardContent {
    public let date: CalendarDate
    public let themeTitle: String
    public let number: String
    public let quote: String
    public let source: String
    public let illustration: Image
    let isComic: Bool

    public init(date: CalendarDate, themeTitle: String, number: String,
                quote: String, source: String, illustration: Image, isComic: Bool = false) {
        self.date = date
        self.themeTitle = themeTitle
        self.number = number
        self.quote = quote
        self.source = source
        self.illustration = illustration
        self.isComic = isComic
    }
}

@available(iOS 17, *)
private struct ArtworkStrip: View {
    @Environment(\.sunTzuTheme) var theme
    let image: Image
    let ratio: CGFloat
    let fits: Bool

    var body: some View {
        let m = theme.metrics
        Color.clear.aspectRatio(ratio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                image.resizable().aspectRatio(contentMode: fits ? .fit : .fill)
            }
            .clipped()
            .mask(LinearGradient(stops: [
                .init(color: .clear, location: 0), .init(color: .black, location: m.fade),
                .init(color: .black, location: 1 - m.fade), .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom))
            .blendMode(.multiply).accessibilityHidden(true)
    }
}

@available(iOS 17, *)
public struct SunTzuArtworkButtonStyle: ButtonStyle {
    @Environment(\.sunTzuTheme) private var theme
    private let bookmarked: Bool?

    public init(bookmarked: Bool? = nil) { self.bookmarked = bookmarked }

    @ViewBuilder
    public func makeBody(configuration: Configuration) -> some View {
        let m = theme.metrics
        if let bookmarked {
            let down = configuration.isPressed
            let inset = down || bookmarked
            let travel = down ? m.pressDepth : (bookmarked ? theme.motion.bookmarkTravel : 0)
            configuration.label
                .font(theme.type.symbol(size: m.icon))
                .foregroundStyle(bookmarked ? theme.card.vermilion : theme.colors.ink)
                .contentTransition(.opacity)
                .scaleEffect(down && !theme.reduceMotion ? 0.89 : 1)
                .offset(y: theme.reduceMotion ? 0 : travel)
                .frame(width: m.hit, height: m.hit)
                .background {
                    Circle().fill(theme.colors.paper.opacity(inset ? 0.86 : 0.62))
                        .overlay {
                            Circle().strokeBorder(theme.controls.shade.opacity(0.32), lineWidth: 1.5)
                                .offset(y: 1).blur(radius: 1).clipShape(Circle())
                                .opacity(inset && !theme.flat ? 1 : 0)
                        }
                        .shadow(color: theme.colors.contact.opacity(inset || theme.flat ? 0 : 1), radius: 2, y: 2)
                }
                .overlay { Circle().strokeBorder(.white.opacity(0.55), lineWidth: 1) }
                .contentShape(Rectangle())
                .animation(theme.spring(theme.motion.keyDownDuration), value: down)
                .animation(theme.spring(theme.motion.snapDuration), value: bookmarked)
        } else {
            configuration.label
                .font(theme.type.symbol(size: m.icon))
                .foregroundStyle(theme.colors.ink)
                .frame(width: m.hit, height: m.hit)
                .background(theme.colors.paper.opacity(0.62), in: Circle())
                .overlay { Circle().strokeBorder(.white.opacity(0.55), lineWidth: 1) }
                .contentShape(Rectangle())
                .opacity(configuration.isPressed ? theme.controls.contentPressedOpacity : 1)
        }
    }
}

@available(iOS 17, *)
private struct CardHeader<Control: View>: View {
    @Environment(\.sunTzuTheme) var theme
    @Environment(\.locale) var locale
    let card: SunTzuCardContent
    let compact: Bool
    let control: Control
    let source: () -> Void

    var body: some View {
        let m = theme.metrics, c = theme.colors
        let padding = compact ? m.gap : m.padding
        VStack(alignment: .leading, spacing: m.small) {
            HStack(spacing: m.gap) {
                todayDate
                Spacer(minLength: 0)
                control
            }
            .padding(.horizontal, m.padding).padding(.vertical, padding)
            SunTzuDivider()
            HStack {
                Label(card.themeTitle, systemImage: theme.icons.category).font(theme.type.action)
                Spacer()
                Text(card.number).font(theme.type.caption).foregroundStyle(c.secondary)
            }
            .padding(.horizontal, m.padding)
            ArtworkStrip(image: card.illustration, ratio: compact ? m.detailRatio : m.artworkRatio, fits: card.isComic)
            VStack(alignment: .leading, spacing: m.fine) {
                Text(displayQuote)
                    .font(theme.type.quote(compact: compact))
                    .lineSpacing(m.lineSpacing).fixedSize(horizontal: false, vertical: true)
                Button(action: source) {
                    Text(card.source)
                        .font(theme.type.caption).foregroundStyle(c.secondary)
                        .frame(minWidth: m.hit, minHeight: m.hit, alignment: .leading)
                        .padding(.trailing, m.gap * 2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SunTzuKeyStyle(.content))
            }.padding(.horizontal, m.padding)
        }
    }

    private var displayQuote: String {
        if compact { return card.quote.replacingOccurrences(of: "\n", with: " ") }
        // Keep short parallel clauses together on the full-size calendar leaf.
        if card.isComic && locale.calendarIsChinese {
            let clauses = card.quote.split(separator: "，")
            if clauses.count == 2, clauses.allSatisfy({ $0.count <= 7 }) {
                return clauses.joined(separator: "，\n")
            }
        }
        return card.quote
    }

    private var todayDate: some View {
        let date = card.date
        let month = locale.calendarMonth(date.month)
        let weekday = date.displayDate(locale: locale, template: "EEEE")
        let separator = locale.calendarText(".", " · ")
        let accessible = theme.type.dynamicTypeSize.isAccessibilitySize
        let layout = accessible
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.metrics.fine))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: theme.metrics.regular))
        return layout {
            SunTzuDayDigits(today: date.day).fixedSize()
            VStack(alignment: .leading, spacing: theme.metrics.tiny) {
                theme.type.dateText(month + separator + weekday, role: .subtitle)
                if locale.calendarIsChinese,
                   let lunar = ArtworkLunarDate.text(year: date.year, month: date.month, day: date.day) {
                    let term = ArtworkSolarTerm.name(year: date.year, month: date.month, day: date.day)
                    let display = term.map { "\(lunar) · \($0)" } ?? lunar
                    Text(verbatim: locale.calendarChinese(display))
                        .font(theme.type.action)
                }
            }
            .foregroundStyle(theme.colors.date)
            .lineLimit(accessible ? nil : 1)
            .minimumScaleFactor(0.7)
        }
    }
}

@available(iOS 17, *)
public struct SunTzuTodayCard: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    private let card: SunTzuCardContent
    @Binding private var saved: Bool
    private let expand: () -> Void
    private let source: () -> Void

    public init(_ card: SunTzuCardContent, saved: Binding<Bool>,
                onExpand: @escaping () -> Void, onSource: @escaping () -> Void) {
        self.card = card
        _saved = saved
        expand = onExpand
        source = onSource
    }

    public var body: some View {
        let m = theme.metrics
        VStack(spacing: 0) {
            ViewThatFits(in: .vertical) {
                CardHeader(card: card, compact: false, control: bookmark, source: source)
                CardHeader(card: card, compact: true, control: bookmark, source: source)
                ScrollView {
                    CardHeader(card: card, compact: true, control: bookmark, source: source)
                }
            }
            Spacer(minLength: m.gap)
            SunTzuDivider()
            HStack {
                Text(locale.calendarText("今日一策", "Daily strategy")).font(theme.type.action)
                Spacer()
                Button(action: expand) {
                    Text(locale.calendarText("上拉展开", "Read more"))
                        .font(theme.type.action).foregroundStyle(theme.colors.accent)
                        .frame(minWidth: m.hit, minHeight: m.hit, alignment: .trailing)
                        .padding(.leading, m.gap * 2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SunTzuKeyStyle(.content))
                .accessibilityIdentifier("today.expand")
            }.padding(.horizontal, m.padding).padding(.vertical, m.gap)
        }
    }

    private var bookmark: some View {
        Button { saved.toggle() } label: {
            Image(systemName: saved ? theme.icons.saved : theme.icons.favorite)
                .font(theme.type.symbol(size: theme.metrics.icon))
        }
        .buttonStyle(SunTzuKeyStyle(selected: saved))
        .accessibilityIdentifier("today.bookmark")
        .accessibilityLabel(saved ? locale.calendarText("取消收藏", "Remove from saved") : locale.calendarText("收藏", "Save"))
    }
}

@available(iOS 17, *)
public extension EnvironmentValues {
    @Entry var sunTzuDayTransition: Namespace.ID? = nil
}

@available(iOS 17, *)
public enum SunTzuDayAnchor: Hashable { case illustration, quote }

@available(iOS 17, *)
public struct SunTzuDetailCard<Reading: View>: View {
    @Environment(\.sunTzuDayTransition) private var dayTransition
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @State private var contentTop: CGFloat = 0
    @State private var releasedPull: CGFloat?
    @GestureState private var touching = false
    @State private var startedAtTop: Bool?
    @Binding private var selection: SunTzuReadingSection
    private let card: SunTzuCardContent
    private let comic: ComicPage?
    private let pullClose: (() -> Void)?
    private let close: () -> Void
    private let source: () -> Void
    private let isSaved: Bool?
    private let toggleSave: (() -> Void)?
    private let share: (() -> Void)?
    private let showsReadingPicker: Bool
    private let reading: (SunTzuReadingSection) -> Reading

    public init(_ card: SunTzuCardContent, selection: Binding<SunTzuReadingSection>,
                comic: ComicPage? = nil, showsReadingPicker: Bool = true,
                isSaved: Bool? = nil, onToggleSave: (() -> Void)? = nil, onShare: (() -> Void)? = nil,
                onPullClose: (() -> Void)? = nil,
                onClose: @escaping () -> Void, onSource: @escaping () -> Void,
                @ViewBuilder reading: @escaping (SunTzuReadingSection) -> Reading) {
        self.card = card
        self.comic = comic
        self.showsReadingPicker = showsReadingPicker
        self.isSaved = isSaved
        toggleSave = onToggleSave
        share = onShare
        pullClose = onPullClose
        _selection = selection
        close = onClose
        source = onSource
        self.reading = reading
    }

    public var body: some View {
        let m = theme.metrics
        // The native scroll view still bounces back after release. Compensate inside it
        // while the outer card stays at the release position for the host's exit.
        let bounce = theme.reduceMotion ? 0 : max(0, contentTop)
        let pull = releasedPull ?? bounce
        VStack(spacing: 0) {
            readingScroll(pull: bounce)
            if let comic {
                ComicDetailLink(page: comic)
                    .padding(.horizontal, m.padding)
                    .padding(.top, m.gap)
                    .padding(.bottom, m.padding)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: m.cardRadius))
        .sunTzuSurface(.raised, radius: m.cardRadius)
        .scaleEffect(dayTransition == nil ? 1 : 1 - min(1, pull / max(1, theme.motion.detailDismissThreshold)) * 0.025,
                     anchor: .top)
        .offset(y: pull)
    }

    private func readingScroll(pull: CGFloat) -> some View {
        let m = theme.metrics
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero.zIndex(1)
                if showsReadingPicker {
                    SunTzuReadingPicker(selection: $selection)
                        .padding(.top, m.inset)
                        .padding(.horizontal, m.padding)
                }
                reading(selection)
                    .font(theme.type.text).lineSpacing(m.lineSpacing)
                    .padding(m.padding)
            }
            // Cancel native bounce on the content, leaving the viewport anchored to the comic.
            .offset(y: -pull)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { proxy in
                // Below the top, only the sign matters. Avoid updates for every scroll step.
                max(-1, proxy.frame(in: .scrollView).minY)
            } action: { contentTop = $0 }
        }
        .scrollBounceBehavior(.always, axes: .vertical)
        .simultaneousGesture(pullToClose)
        .onChange(of: touching) { _, active in
            if !active { startedAtTop = nil }
        }
    }

    // Align the portrait and the visible strip slightly above center for headroom.
    private enum HeroFocus: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height * 0.46 }
    }

    private var hero: some View {
        let m = theme.metrics
        let headroom = m.gap + m.hit + m.small
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: card.quote.replacingOccurrences(of: "\n", with: " "))
                .font(theme.type.quote(compact: true))
                .foregroundStyle(Color(red: 1, green: 0.97, blue: 0.90))
                .lineSpacing(m.lineSpacing)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: source) {
                Text(verbatim: card.source)
                    .font(theme.type.caption)
                    .foregroundStyle(Color(red: 1, green: 0.87, blue: 0.68))
                    .frame(minWidth: m.hit, minHeight: m.hit, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SunTzuKeyStyle(.content))
        }
        .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, m.padding)
        .modifier(DayMatch(id: .quote, namespace: dayTransition))
        .padding(.top, headroom)
        .padding(.bottom, m.padding)
        .background {
            heroArtwork(headroom: headroom)
                .background(theme.colors.paper)
                .modifier(DayMatch(id: .illustration, namespace: dayTransition))
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: m.small) {
                if let share {
                    Button(action: share) { Image(systemName: "square.and.arrow.up") }
                        .buttonStyle(SunTzuArtworkButtonStyle())
                        .accessibilityIdentifier("reading.share")
                        .accessibilityLabel(locale.calendarText("分享日签", "Share Card"))
                }
                if let isSaved, let toggleSave {
                    Button(action: toggleSave) {
                        Image(systemName: isSaved ? theme.icons.saved : theme.icons.favorite)
                    }
                    .buttonStyle(SunTzuArtworkButtonStyle(bookmarked: isSaved))
                    .accessibilityIdentifier("reading.bookmark")
                    .accessibilityLabel(isSaved ? locale.calendarText("取消收藏", "Remove from saved") : locale.calendarText("收藏", "Save"))
                }
                closeButton
            }
            .shadow(color: .white.opacity(0.75), radius: 1, y: 1)
            .padding(.top, m.gap).padding(.trailing, m.padding)
        }
    }

    private struct DayMatch: ViewModifier {
        let id: SunTzuDayAnchor
        let namespace: Namespace.ID?
        func body(content: Content) -> some View {
            if let namespace {
                content.matchedGeometryEffect(id: id, in: namespace,
                                              properties: id == .quote ? .position : .frame)
            } else {
                content
            }
        }
    }

    private func heroArtwork(headroom: CGFloat) -> some View {
        let m = theme.metrics
        let ink = Color(red: 0.055, green: 0.044, blue: 0.034)
        let focus = Alignment(horizontal: .center, vertical: VerticalAlignment(HeroFocus.self))
        // Ease the text shading off below the source before fading the artwork into paper.
        let fade = m.gap
        return GeometryReader { area in
            let height = max(area.size.height, headroom + m.padding)
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: ink.opacity(theme.highContrast ? 0.80 : 0.54), location: headroom / height),
                .init(color: ink.opacity(theme.highContrast ? 0.80 : 0.60), location: 1 - m.padding / height),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom)
            .background(alignment: focus) {
                card.illustration.resizable().scaledToFill()
            }
            .clipped()
            .mask(LinearGradient(stops: [
                .init(color: .black, location: 1 - fade / height),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var pullToClose: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($touching) { _, active, _ in active = true }
            .onChanged { _ in
                // A drag that scrolls back to the top cannot also dismiss the card.
                if startedAtTop == nil { startedAtTop = contentTop >= 0 }
            }
            .onEnded { value in
                defer { startedAtTop = nil }
                let delta = value.translation
                guard startedAtTop == true, theme.motion.axis(for: delta) == .vertical,
                      delta.height >= theme.motion.detailDismissThreshold else { return }
                if let pullClose, !theme.reduceMotion {
                    releasedPull = max(0, contentTop)
                    pullClose()
                } else {
                    withAnimation(theme.spring(theme.motion.settleDuration)) { close() }
                }
            }
    }

    private var closeButton: some View {
        Button(action: close) { Image(systemName: theme.icons.close) }
            .buttonStyle(SunTzuArtworkButtonStyle())
            .accessibilityIdentifier("reading.close")
            .accessibilityLabel(locale.calendarText("收起", "Close"))
    }
}

/// Read-only by construction: no mutation capability on a saved or yearbook row.
@available(iOS 17, *)
public struct SunTzuReadingRow: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    private let card: SunTzuCardContent
    private let open: () -> Void
    public init(_ card: SunTzuCardContent, onOpen: @escaping () -> Void) {
        self.card = card
        open = onOpen
    }

    public var body: some View {
        let m = theme.metrics
        Button(action: open) {
            VStack(alignment: .leading, spacing: m.small) {
                ArtworkStrip(image: card.illustration, ratio: m.thumbnailRatio, fits: card.isComic)
                VStack(alignment: .leading, spacing: m.small) {
                    HStack {
                        theme.type.dateText(card.date.displayDate(locale: locale, template: "MMMd"), role: .caption).foregroundStyle(theme.colors.accent)
                        Spacer()
                        Text(card.themeTitle)
                    }
                    Text(card.quote.replacingOccurrences(of: "\n", with: " "))
                        .font(theme.type.quote(compact: true))
                        .foregroundStyle(theme.colors.ink)
                    HStack { Text(card.source); Spacer(); Image(systemName: theme.icons.more) }
                }
                .font(theme.type.caption).foregroundStyle(theme.colors.secondary)
                .padding(.horizontal, m.inset).padding(.bottom, m.inset)
            }
            .clipShape(RoundedRectangle(cornerRadius: m.cardRadius))
        }.buttonStyle(SunTzuKeyStyle())
    }
}
#endif
