import StoreKit
import SwiftUI
import SunTzuDailyCore

private struct FullArtworkCard: View {
    let card: SunTzuCardContent
    let art: DailyStrategy
    @Binding var saved: Bool
    let expand: () -> Void
    let source: () -> Void
    let onShared: () -> Void
    @State private var draft: ShareCardDraft?
    @State private var didShare = false

    var body: some View {
        ArtworkCardFace(card: card, art: art, controls: .init(saved: $saved, expand: expand, source: source, share: {
            draft = ShareCardDraft(illustration: card.illustration, date: card.date, art: art)
        }))
        .contentShape(Rectangle())
        .onTapGesture(perform: expand)
        .sheet(item: $draft, onDismiss: {
            if didShare {
                didShare = false
                onShared()
            }
        }) { card in
            DailyShareStudio(card: card) { didShare = true }
        }
    }
}

/// Today supplies controls. Yearbook and Saved use the same face as a single tappable preview.
struct ArtworkCardFace: View {
    struct Controls {
        let saved: Binding<Bool>
        let expand: () -> Void
        let source: () -> Void
        let share: () -> Void
    }

    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.sunTzuDayTransition) private var dayTransition
    let card: SunTzuCardContent
    let art: DailyStrategy
    var controls: Controls? = nil
    private var preview: Bool { controls == nil }

    var body: some View {
        GeometryReader { area in
            let size = area.size
            let compact = size.height < 590 || size.width < 355
            let inset = min(size.width * 0.06, compact ? theme.metrics.inset : theme.metrics.padding)
            let overflow = max(0, size.width * art.height / art.width - size.height)
            card.illustration.resizable().scaledToFill()
                .frame(width: size.width, height: size.height)
                .offset(y: overflow * art.cropBias)
                .accessibilityHidden(true)
                .overlay {
                    VStack(spacing: 0) {
                        header(compact: compact, size: size)
                            .padding(.horizontal, inset)
                            .padding(.top, preview ? min(inset, size.height * 0.045) : inset)
                            .background {
                                LinearGradient(stops: [
                                    .init(color: theme.colors.paper.opacity(art.topWash), location: 0),
                                    .init(color: theme.colors.paper.opacity(art.topWash), location: 0.60),
                                    .init(color: .clear, location: 1)
                                ], startPoint: .top, endPoint: .bottom)
                                .padding(.bottom, -min(100, size.width * 0.22))
                            }
                        Spacer(minLength: 0)
                        inscription(size: size, inset: inset, compact: compact)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: preview ? theme.metrics.compactCardRadius : theme.metrics.cardRadius, style: .continuous))
                .overlay { dayAnchor(.illustration) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    // Only the front card supplies anchors. Its artwork stays mounted under the reader.
    @ViewBuilder private func dayAnchor(_ id: SunTzuDayAnchor) -> some View {
        if let dayTransition {
            Color.clear
                .matchedGeometryEffect(id: id, in: dayTransition, properties: id == .quote ? .position : .frame)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func header(compact: Bool, size: CGSize) -> some View {
        let vermilion = theme.card.vermilion
        let narrow = !preview && size.width < 300
        let scale = min(1.35, size.width / 194, size.height / 195)
        let dateScale = narrow ? min(1, size.width / 264) : 1
        return HStack(spacing: preview || narrow ? theme.metrics.tight : 10) {
            Text(verbatim: String(format: "%02d", card.date.day))
                .font(preview ? theme.type.canvasNumber(size: 38 * scale) : theme.type.font(compact ? .date : .todayDay, face: .number))
                .foregroundStyle(vermilion)
            CardDateMetadata(date: card.date, monthSize: preview ? 16 * scale : (compact ? 15 : 17) * dateScale,
                             lunarSize: preview ? 13 * scale : (compact ? 13 : 15) * dateScale,
                             showsSolarTerm: true)
                .foregroundStyle(vermilion)
            Spacer(minLength: 0)
            if let controls {
                let saved = controls.saved
                Button { saved.wrappedValue.toggle() } label: {
                    Image(systemName: saved.wrappedValue ? theme.icons.saved : theme.icons.favorite)
                }
                .buttonStyle(SunTzuArtworkButtonStyle(bookmarked: saved.wrappedValue))
                .id(card.date)
                .accessibilityIdentifier("today.bookmark")
                .accessibilityLabel(saved.wrappedValue ? locale.calendarText("取消收藏", "Remove from saved") : locale.calendarText("收藏", "Save"))
            }
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .shadow(color: .white.opacity(0.75), radius: 1, y: 1)
    }

    private func previewSource(width: CGFloat, font: CGFloat) -> String {
        let source = card.source
        if locale.calendarIsChinese {
            guard CGFloat(source.count) * font > width,
                  let end = source.firstIndex(of: "》"), end != source.indices.last else { return source }
            return "\(source[...end])\n\(source[source.index(after: end)...])"
        }
        guard CGFloat(source.count) * font * 0.54 > width,
              let range = source.range(of: " · ") else { return source }
        return "\(source[..<range.lowerBound])\n\(source[range.upperBound...])"
    }

    @ViewBuilder
    private func previewQuote(size: CGSize, width: CGFloat, dynamic: CGFloat) -> some View {
        if locale.calendarIsChinese {
            // Keep editorial line breaks unless the longest line would force tiny type.
            let displayLines = art.localizedLines(locale)
            let longest = CGFloat(displayLines.map(\.count).max() ?? 1)
            let lines = CGFloat(displayLines.count)
            let reflow = longest > 13
            let heightLimit = size.height * 0.42 / lines
            let target = max(dynamic * 1.25, size.width * 0.072)
            let points = min(target, width / (reflow ? 12 : longest), heightLimit / 1.55)
            Text(verbatim: reflow ? art.localizedQuote(locale) : displayLines.joined(separator: "\n"))
                .font(theme.type.canvas(size: points, chinese: true, title: true))
                .lineSpacing(points * 0.09)
                .multilineTextAlignment(art.align == .right ? .trailing : .leading)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            let text = art.quoteEn
            let chars = CGFloat(text.count)
            let divisor: CGFloat = chars > 110 ? 15.5 : (chars > 75 ? 13.5 : 11.5)
            let points = max(10.5, min(16.5, width / divisor, size.height * 0.072))
            Text(verbatim: text)
                .font(theme.type.canvas(size: points, chinese: false, title: true))
                .lineSpacing(points * 0.14)
                .multilineTextAlignment(art.align == .right ? .trailing : .leading)
                .lineLimit(5)
                .minimumScaleFactor(0.78)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func inscription(size: CGSize, inset: CGFloat, compact: Bool) -> some View {
        let ink = Color(red: 0.055, green: 0.044, blue: 0.034)
        let ivory = theme.card.quoteInk
        let right = art.align == .right
        let chinese = locale.calendarIsChinese
        let fade = min(132, size.width * 0.28)
        let scale = min(size.width, size.height / 1.55)
        let points = min(scale * art.font / 100, 39)
        let dynamic = UIFontMetrics(forTextStyle: .title2).scaledValue(for: points)
        let availableWidth = size.width - 2 * inset
        let alignment: HorizontalAlignment = right ? .trailing : .leading
        return VStack(alignment: alignment, spacing: 0) {
            if preview || size.width < 300 {
                previewQuote(size: size, width: availableWidth, dynamic: dynamic)
            } else if chinese {
                let displayLines = art.localizedLines(locale)
                let lineCount = CGFloat(displayLines.count)
                let longest = CGFloat(displayLines.map(\.count).max() ?? 1)
                let font = min(dynamic, availableWidth / longest, size.height * 0.33 / (1.55 * lineCount))
                VStack(alignment: alignment, spacing: font * 0.09) {
                    ForEach(displayLines.indices, id: \.self) { index in
                        Text(verbatim: displayLines[index])
                            .lineLimit(1).minimumScaleFactor(0.9)
                    }
                }
                .font(theme.type.canvas(size: font, chinese: true, title: true))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(art.localizedQuote(locale))
            } else {
                let text = art.quoteEn
                let chars = CGFloat(text.count)
                let baseRatio: CGFloat = chars > 110 ? 0.050 : (chars > 72 ? 0.058 : 0.066)
                let basePoints = min(26, max(16.5, scale * baseRatio))
                let scaled = UIFontMetrics(forTextStyle: .title2).scaledValue(for: basePoints)
                let enFont = min(scaled, compact ? 22 : 27, size.height * 0.046)
                Text(verbatim: text)
                    .font(theme.type.canvas(size: enFont, chinese: false, title: true))
                    .lineSpacing(enFont * 0.16)
                    .multilineTextAlignment(right ? .trailing : .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .minimumScaleFactor(0.84)
                    .accessibilityLabel(text)
            }
            let sourceSize = chinese ? min(16, availableWidth / 13, size.height * 0.067)
                                     : min(13.5, availableWidth / 16, size.height * 0.054)
            let smallSource = preview || size.width < 300
            let source = Text(verbatim: smallSource ? previewSource(width: availableWidth, font: sourceSize) : card.source)
                .font(smallSource ? theme.type.canvas(size: sourceSize, chinese: chinese) : theme.type.font(.action))
                .foregroundStyle(theme.card.sourceInk)
                .multilineTextAlignment(right ? .trailing : .leading)
                .lineLimit(smallSource ? 2 : (chinese ? 1 : 2))
                .minimumScaleFactor(chinese ? 0.58 : 0.75)
                .fixedSize(horizontal: false, vertical: smallSource || !chinese)
            if let controls {
                Button(action: controls.source) {
                    source.frame(minHeight: theme.metrics.hit)
                }
                .padding(.bottom, (compact ? 0 : 10) + size.height * art.lift)
                Rectangle().fill(ivory.opacity(0.35)).frame(height: 0.5)
                HStack {
                    Button(action: controls.share) {
                        HStack(spacing: theme.metrics.small) {
                            Image(systemName: "square.and.arrow.up")
                                .font(theme.type.symbol(size: theme.metrics.icon))
                            Text(locale.calendarText("分享日签", "Share Card"))
                        }
                        .frame(minHeight: theme.metrics.hit)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(locale.calendarText("分享今日日签", "Share daily card"))
                    .accessibilityIdentifier("today.share")
                    Spacer()
                    Button(action: controls.expand) {
                        Label(locale.calendarText("上拉展开", "Read more"), systemImage: "chevron.up")
                            .frame(minHeight: theme.metrics.hit)
                    }.accessibilityIdentifier("today.expand")
                }
                .font(theme.type.action).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.vertical, compact ? 3 : 9)
            } else {
                source
                    .padding(.top, min(theme.metrics.tight, size.height * 0.022))
                    .padding(.bottom, min(inset, size.height * 0.045) + size.height * art.lift)
            }
        }
        .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
        .overlay { dayAnchor(.quote) }
        .buttonStyle(.plain).foregroundStyle(ivory)
        .shadow(color: .black.opacity(0.95), radius: 1, y: 1)
        .shadow(color: .black.opacity(0.60), radius: 4, y: 2)
        .padding(.horizontal, inset)
        .background {
            GeometryReader { region in
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: ink.opacity(art.bottomShade), location: fade / (region.size.height + fade)),
                    .init(color: ink.opacity(0.80), location: 1)
                ], startPoint: .top, endPoint: .bottom)
                .padding(.top, -fade)
            }
        }
    }
}

/// Measure the tab before any navigation bar or picker reduces the preview area.
struct ArtworkCardLayout {
    let contentSize: CGSize
    let stackWidth: CGFloat
    let faceRatio: CGFloat
    let columnCount: Int

    init(viewport: CGSize, regular: Bool, theme: SunTzuTheme, landscapeColumns: Int = 4) {
        let m = theme.metrics
        let width = max(1, min(viewport.width - 2 * m.margin, m.maxCardWidth))
        let height = max(1, min(viewport.height - 2 * m.gap, regular ? m.maxTabletCardHeight : .infinity))
        contentSize = CGSize(width: width, height: height)
        // The tablet front face is the widest permitted portrait. Leave detail views
        // the full content width even when the stack must shrink in a short window.
        let backing = 3 * m.paperStep
        let faceHeight = max(1, height - backing)
        let portraitRatio = m.maxCardWidth / (m.maxTabletCardHeight - backing)
        stackWidth = min(width, faceHeight * portraitRatio)
        faceRatio = stackWidth / faceHeight
        columnCount = viewport.width > viewport.height ? landscapeColumns : 2
    }
}

struct TodayView: View {
    @Environment(\.dailyReminderOffer) private var reminderOffer
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.locale) private var locale
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var settings: AppSettingsLibrary
    @Binding var selectedDate: Date
    @Binding var saved: SavedCards
    let routeRevision: Int
    let dateAccess: TodayCardAccess
    let onDateLimit: (Date) -> Void
    let onSaveLimit: (CatalogItem) -> Void
    var reviewTriggerSignal = 0
    @State private var detail: CatalogItem?
    @State private var slidingOut = false
    @Namespace private var dayTransition
    @State private var dayFeedback = false
    @State private var bookmarkFeedback = false
    @State private var showSource = false
    @State private var reviewTrigger = 0

    var body: some View {
        GeometryReader { viewport in
            cards(viewport: viewport.size)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: dayFeedback)
        .sensoryFeedback(.selection, trigger: bookmarkFeedback)
        .onChange(of: reviewTriggerSignal) { _, _ in
            reviewTrigger += 1
        }
        .task(id: reviewTrigger) {
            guard reviewTrigger > 0,
                  detail == nil,
                  scenePhase == .active else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, detail == nil, scenePhase == .active, !reminderOffer.wrappedValue else { return }
            if CalendarReviewPolicy.claimIfEligible() {
                requestReview()
            }
        }
    }

    private func cards(viewport: CGSize) -> some View {
        let layout = ArtworkCardLayout(viewport: viewport, regular: horizontalSizeClass == .regular, theme: theme)
        let expanded = detail != nil
        let motion = theme.motion
        let animation = Animation.smooth(duration: expanded ? motion.unfoldDuration : motion.settleDuration)
        return ZStack {
            // Keep the artwork behind the detail throughout the interactive pull.
            if dateAccess.allows(selectedDate, hasFullAccess: settings.hasFullAccess),
               let item = cardItem(for: selectedDate) {
                stack(item)
                    .frame(width: layout.stackWidth)
                    .id(routeRevision)
                    .scaleEffect(expanded && !slidingOut && !theme.reduceMotion ? motion.backingScale : 1, anchor: .top)
                    .allowsHitTesting(!expanded)
                    .accessibilityElement(children: expanded ? .ignore : .contain)
                    .accessibilityHidden(expanded)
            } else if !expanded {
                SunTzuStatusView(.error, message: locale.calendarText("当天内容未能加载", "Today’s card could not be loaded"))
            }
            if let detail {
                ReadingDetail(item: detail, sourceVisible: showSource, saved: $saved, onSaveLimit: onSaveLimit,
                              onShared: { reviewTrigger += 1 },
                              onPullClose: slideDetailOut,
                              close: theme.reduceMotion ? finishReading : slideDetailOut)
                    .environment(\.sunTzuDayTransition, theme.reduceMotion ? nil : dayTransition)
                    .modifier(DetailShadowFade())
                    .offset(y: slidingOut ? viewport.height + theme.depth.blur + theme.depth.offset : 0)
                    .allowsHitTesting(!slidingOut)
                    .accessibilityHidden(slidingOut)
                    .calendarScreen("today_reading_detail")
                    // Keep the moving artwork opaque so body text never bleeds through it.
                    .transition(theme.reduceMotion ? .opacity : .scale(scale: 0.99, anchor: .top))
                    .zIndex(1)
            }
        }
        .frame(width: layout.contentSize.width, height: layout.contentSize.height)
        .animation(theme.reduceMotion ? .easeOut(duration: motion.fadeDuration) : animation, value: expanded)
        .onChange(of: routeRevision) { _, _ in
            slidingOut = false
            detail = nil
        }
    }

    private func slideDetailOut() {
        guard !slidingOut else { return }
        // Keep both matched views in their current roles until the sheet has cleared the viewport.
        withAnimation(.easeOut(duration: theme.motion.settleDuration), completionCriteria: .removed) {
            slidingOut = true
        } completion: {
            guard slidingOut else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                slidingOut = false
                finishReading()
            }
        }
    }

    private func finishReading() {
        detail = nil
        reviewTrigger += 1
    }

    private func cardItem(for value: Date) -> CatalogItem? {
        guard let date = try? CalendarDate.localDate(at: value, timeZone: .autoupdatingCurrent),
              let page = DailyArtworkCatalog.page(for: date) else { return nil }
        return CatalogItem(date: date, page: page)
    }

    private func stack(_ item: CatalogItem) -> some View {
        let origin = selectedDate
        let revision = routeRevision
        func destination(_ direction: SunTzuInteraction.Direction) -> Date? {
            dateAccess.date(byAddingDays: direction.rawValue, to: origin)
        }
        func canOpen(_ date: Date) -> Bool {
            TodayCardAccess().allows(date, hasFullAccess: settings.hasFullAccess)
        }
        let turn: (SunTzuInteraction.Direction) -> Void = { direction in
            guard selectedDate == origin, revision == routeRevision,
                  let target = destination(direction) else { return }
            // Recheck at commit in case access changed during the exit animation.
            guard canOpen(target) else {
                onDateLimit(target)
                return
            }
            selectedDate = target
            dayFeedback.toggle()
            let event: CalendarEvent = direction == .next ? .nextDay : .previousDay
            event.log()
        }
        // Both neighbors can be previewed, even across the free window.
        let previous = destination(.previous).flatMap(cardItem(for:))
        let next = destination(.next).flatMap(cardItem(for:))
        let nearby = [previous, next].compactMap { $0?.page.imageRequest() }
        return SunTzuCardStack(onChange: turn, onExpand: { open(item) }, onBoundary: turn,
                               canChange: { destination($0).map(canOpen) ?? false }) {
            face(item, neighbors: nearby, isFront: true)
        } neighbor: { direction in
            (direction == .next ? next : previous).map { face($0, neighbors: []) }
        }
    }

    private func open(_ item: CatalogItem, source: Bool = false) {
        showSource = source
        detail = item
        dayFeedback.toggle()
    }

    @ViewBuilder private func face(_ item: CatalogItem, neighbors: [ArtworkRequest], isFront: Bool = false) -> some View {
        if let request = item.page.imageRequest() {
            // The share action uses this illustration, so always request the full portrait.
            ArtworkImageView(request, neighbors: neighbors,
                             failureMessage: locale.calendarText("当天内容未能加载", "Today’s card could not be loaded")) { bitmap in
                if let image = bitmap?.image {
                    let id = item.page.id
                    FullArtworkCard(card: item.card(image: Image(uiImage: image), locale: locale), art: item.page.strategy,
                                    saved: Binding(get: { saved.contains(id) },
                                                   set: { isSaved in
                                                       if isSaved && !saved.canSave(id: id, hasFullAccess: settings.hasFullAccess) {
                                                           onSaveLimit(item)
                                                           return
                                                       }
                                                       saved.set(isSaved, id: id, year: item.date.year)
                                                       bookmarkFeedback.toggle()
                                                       if isSaved && saved.entries.count >= 3 && CalendarReviewPolicy.hasReadAtLeastOne {
                                                           CalendarReviewPolicy.markDelightMoment()
                                                           reviewTrigger += 1
                                                       }
                                                   }),
                                    expand: { open(item) }, source: { open(item, source: true) },
                                    onShared: { reviewTrigger += 1 })
                        .environment(\.sunTzuDayTransition, isFront && detail == nil && !theme.reduceMotion ? dayTransition : nil)
                } else {
                    theme.colors.paper
                }
            }
        } else {
            SunTzuStatusView(.error, message: locale.calendarText("当天内容未能加载", "Today’s card could not be loaded"))
        }
    }
}

@MainActor
extension CatalogItem {
    var comic: ComicPage? {
        guard let id = page.strategy.comicID else { return nil }
        return StrategyComics.page(id: id)
    }

    func card(image: Image, locale: Locale) -> SunTzuCardContent {
        let art = page.strategy
        return SunTzuCardContent(date: date, themeTitle: art.localizedTitle(locale), number: art.localizedBook(locale),
                          quote: art.localizedQuote(locale), source: art.localizedSource(locale), illustration: image)
    }

    func readingCard(_ locale: Locale, image: UIImage?, placeholder: String) -> SunTzuCardContent {
        card(image: image.map(Image.init(uiImage:)) ?? Image(systemName: placeholder), locale: locale)
    }
}

/// Fade the card shadow within the existing gap before TabView clips it.
private struct DetailShadowFade: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.sunTzuTheme) private var theme

    func body(content: Content) -> some View {
        let m = theme.metrics
        content.overlay(alignment: .bottom) {
            if sizeClass == .compact && !theme.flat {
                let paper = theme.colors.paper
                LinearGradient(stops: [
                    .init(color: paper.opacity(0), location: 0),
                    .init(color: paper.opacity(0.15), location: 0.25),
                    .init(color: paper.opacity(0.85), location: 0.75),
                    .init(color: paper, location: 1)
                ], startPoint: .top, endPoint: .bottom)
                .frame(height: m.gap)
                .padding(.horizontal, -m.margin)
                .offset(y: m.gap)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

struct ReadingDetail: View {
    @Environment(\.dailyReminderOffer) private var reminderOffer
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @EnvironmentObject private var settings: AppSettingsLibrary
    let item: CatalogItem
    var saved: Binding<SavedCards>? = nil
    var onSaveLimit: ((CatalogItem) -> Void)? = nil
    var onShared: (() -> Void)? = nil
    private let onPullClose: (() -> Void)?
    @State private var section: SunTzuReadingSection = .meaning
    @State private var sourceVisible: Bool
    @State private var switchedSection = false
    @State private var readingStart: ContinuousClock.Instant?
    @State private var closedByReader = false
    @State private var bookmarkFeedback = false
    @State private var draft: ShareCardDraft?
    @State private var didShare = false
    let close: () -> Void

    init(item: CatalogItem,
         sourceVisible: Bool = false,
         saved: Binding<SavedCards>? = nil,
         onSaveLimit: ((CatalogItem) -> Void)? = nil,
         onShared: (() -> Void)? = nil,
         onPullClose: (() -> Void)? = nil,
         close: @escaping () -> Void) {
        self.item = item
        self.saved = saved
        self.onSaveLimit = onSaveLimit
        self.onShared = onShared
        self.onPullClose = onPullClose
        _sourceVisible = State(initialValue: sourceVisible)
        self.close = close
    }

    var body: some View {
        Group {
            if let request = item.page.imageRequest() {
                ArtworkImageView(request) { bitmap in detail(image: bitmap?.image) }
            } else {
                detail(image: nil)
            }
        }
        .sheet(item: $draft, onDismiss: {
            if didShare {
                didShare = false
                onShared?()
            }
        }) { card in
            DailyShareStudio(card: card) { didShare = true }
        }
        .sensoryFeedback(.selection, trigger: bookmarkFeedback)
        .onChange(of: section) { _, _ in switchedSection = true }
        .onAppear { readingStart = .now }
        .onDisappear {
            guard let start = readingStart else { return }
            readingStart = nil
            let elapsed = start.duration(to: .now)
            if elapsed >= .seconds(15) || (switchedSection && elapsed >= .seconds(8)) {
                // A tab switch or full-screen cover can hide the reader without closing it.
                let offer = closedByReader && item.page.strategy.reading != nil && shouldOfferReminder()
                CalendarReviewPolicy.recordReading(contentID: item.page.id)
                if offer { reminderOffer.wrappedValue = true }
            }
        }
    }

    private func shouldOfferReminder() -> Bool {
        #if DEBUG
        if settings.replayReminderOffer {
            settings.replayReminderOffer = false
            return true
        }
        #endif
        return ReadingProgressStore.shouldOfferReminderOnFirstRead()
            && DailyReminderManager.shared.authorizationStatus != .denied
    }

    private func closeReading() {
        closedByReader = true
        close()
    }

    private func toggleSave() {
        guard let saved else { return }
        let id = item.page.id
        let next = !saved.wrappedValue.contains(id)
        if next && !saved.wrappedValue.canSave(id: id, hasFullAccess: settings.hasFullAccess) {
            onSaveLimit?(item)
            return
        }
        saved.wrappedValue.set(next, id: id, year: item.date.year)
        bookmarkFeedback.toggle()
        if next && saved.wrappedValue.entries.count >= 3 && CalendarReviewPolicy.hasReadAtLeastOne {
            CalendarReviewPolicy.markDelightMoment()
        }
    }

    private func detail(image: UIImage?) -> some View {
        let shareAction: (() -> Void)? = image.map { illustration in
            {
                draft = ShareCardDraft(illustration: Image(uiImage: illustration), date: item.date, art: item.page.strategy)
            }
        }
        let isSavedValue: Bool? = saved?.wrappedValue.contains(item.page.id)
        let toggleAction: (() -> Void)? = saved == nil ? nil : { toggleSave() }
        return SunTzuDetailCard(
            item.readingCard(locale, image: image, placeholder: theme.icons.placeholder),
            selection: $section,
            comic: item.comic,
            isSaved: isSavedValue,
            onToggleSave: toggleAction,
            onShare: shareAction,
            onPullClose: onPullClose.map { dismiss in
                {
                    closedByReader = true
                    dismiss()
                }
            },
            onClose: closeReading,
            onSource: {
                sourceVisible = section != .meaning || !sourceVisible
                section = .meaning
            }
        ) { part in
            readingBody(part: part)
        }
        .accessibilityAction(.escape, closeReading)
    }

    @ViewBuilder
    private func readingBody(part: SunTzuReadingSection) -> some View {
        VStack(alignment: .leading, spacing: theme.metrics.inset) {
            if let reading = item.page.strategy.reading {
                if sourceVisible && part == .meaning {
                    if let original = reading.original {
                        Text(original(locale)).foregroundStyle(theme.colors.accent)
                    } else {
                        sourceDetails(item.page.strategy, reading)
                    }
                }
                Text(verbatim: reading.text(part, locale: locale))
            } else {
                Text(locale.calendarText("本句详解未能加载", "Reading unavailable"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sourceDetails(_ art: DailyStrategy, _ reading: StrategyReading) -> some View {
        VStack(alignment: .leading, spacing: theme.metrics.small) {
            Text(verbatim: locale.calendarIsChinese
                 ? locale.calendarChinese("\(art.kind) · \(reading.citation)")
                 : "\(art.localizedKind(locale)) · \(art.sourceEn)")
                .font(theme.type.action).foregroundStyle(theme.colors.accent)
            if locale.calendarIsChinese, let passage = art.passage, passage != "篇题" {
                Text(locale.calendarText("所注经文", "Passage discussed"))
                    .font(theme.type.caption).foregroundStyle(theme.colors.secondary)
                let excerpt = passage.hasSuffix("，") || passage.hasSuffix("；") ? passage + "……" : passage
                Text(verbatim: locale.calendarChinese(excerpt))
            }
            if locale.calendarIsChinese, let note = reading.note { Text(verbatim: locale.calendarChinese(note)) }
        }
        .font(theme.type.caption)
        .foregroundStyle(theme.colors.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct FavoritesView: View {
    @Environment(\.dailyReminderOffer) private var reminderOffer
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.requestReview) private var requestReview
    @EnvironmentObject private var settings: AppSettingsLibrary
    @Binding var saved: SavedCards
    let access: TodayCardAccess
    let cardLayout: ArtworkCardLayout
    var onClose: (() -> Void)? = nil
    @State private var detail: CatalogItem?
    @State private var showsPaywall = false
    @State private var reviewTrigger = 0

    private var items: [CatalogItem] {
        saved.entries.compactMap { entry in
            guard let page = DailyArtworkCatalog.page(contentID: entry.id),
                  let date = try? CalendarDate(year: entry.year, month: page.month, day: page.day) else { return nil }
            return CatalogItem(date: date, page: page)
        }
    }

    var body: some View {
        Group {
            if let detail, saved.contains(detail.page.id) {
                ReadingDetail(item: detail, saved: $saved, onSaveLimit: { _ in showsPaywall = true },
                              onShared: { reviewTrigger += 1 }) {
                    self.detail = nil
                    reviewTrigger += 1
                }
                    .calendarScreen("favorites_reading_detail")
                    .modifier(DetailShadowFade())
                    .padding(.vertical, theme.metrics.gap)
                    .frame(maxWidth: theme.metrics.maxCardWidth)
                    .padding(.horizontal, theme.metrics.margin)
            } else {
                let cards = items
                if cards.isEmpty {
                    EmptyFavoritesView()
                } else {
                    VStack(spacing: 0) {
                        if !settings.hasFullAccess {
                            freeLimitBanner
                        }
                        ArtworkCardGrid(items: cards, layout: cardLayout, identifier: "favorites",
                                        isUnlocked: { _ in true }, removeFromSaved: remove) { item in
                            detail = item
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.paper.ignoresSafeArea())
        .sunTzuInlineNavigation(title: settings.favoritesTitle)
        .toolbar(detail == nil ? .visible : .hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if let onClose, detail == nil {
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: onClose) {
                        Image(systemName: theme.icons.dismiss)
                            .font(theme.type.symbol(size: theme.metrics.icon, weight: .regular))
                            .foregroundStyle(theme.colors.secondary)
                            .frame(width: theme.metrics.hit, height: theme.metrics.hit)
                    }
                    .buttonStyle(SunTzuKeyStyle())
                    .accessibilityLabel(settings.text("关闭", "Close"))
                }
                .keyBackgroundOnly()
            }
        }
        .onChange(of: saved) { _, cards in
            if let detail, !cards.contains(detail.page.id) { self.detail = nil }
        }
        .fullScreenCover(isPresented: $showsPaywall, onDismiss: {
            if detail == nil, CalendarReviewPolicy.hasPendingDelightMoment {
                reviewTrigger += 1
            }
        }) {
            NavigationStack { LifetimePaywallView(entry: .favoritesLimit) }
        }
        .task(id: reviewTrigger) {
            guard reviewTrigger > 0,
                  detail == nil,
                  !showsPaywall else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, detail == nil, !showsPaywall, !reminderOffer.wrappedValue else { return }
            if CalendarReviewPolicy.claimIfEligible() {
                requestReview()
            }
        }
    }

    private var freeLimitBanner: some View {
        let count = saved.entries.count
        let limit = SavedCards.freeLimit
        return HStack(spacing: theme.metrics.small) {
            Text(settings.text(
                "免费锦囊已藏 \(count)/\(limit) 策 · 已藏内容永不锁定",
                "\(count)/\(limit) free saves · Saved cards stay unlocked forever"
            ))
                .font(theme.type.caption)
                .foregroundStyle(theme.colors.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            Button { showsPaywall = true } label: {
                Text(settings.text("无限典藏", "Unlimited"))
                    .font(theme.type.label)
                    .foregroundStyle(theme.colors.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(theme.colors.accent.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, theme.metrics.gutter)
        .padding(.vertical, theme.metrics.small)
    }

    private func remove(_ item: CatalogItem) {
        saved.set(false, id: item.page.id, year: item.date.year)
    }
}

private struct EmptyFavoritesView: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale

    var body: some View {
        GeometryReader { viewport in
            let size = viewport.size
            let wide = size.width > 520 && size.height < 420
            let layout = wide ? AnyLayout(HStackLayout(spacing: theme.metrics.wide))
                              : AnyLayout(VStackLayout(spacing: theme.metrics.padding))
            ScrollView {
                layout {
                    Image("SavedBook")
                        .resizable()
                        .scaledToFit()
                        .frame(width: min(320, size.width * (wide ? 0.36 : 0.72)))
                        .accessibilityHidden(true)
                    VStack(spacing: theme.metrics.gap) {
                        Text(locale.calendarText("还没有收藏", "No saved cards yet"))
                            .font(theme.type.heading)
                            .foregroundStyle(theme.colors.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(locale.calendarText("轻点今日卡片右上角的书签，\n把想重读的金句留在这里。",
                                                 "Tap the bookmark on a Today card to save it here for later."))
                            .font(theme.type.action)
                            .foregroundStyle(theme.colors.secondary)
                            .lineSpacing(theme.metrics.fine)
                            .frame(maxWidth: 300)
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(theme.metrics.margin)
                .padding(.bottom, wide ? 0 : size.height * 0.1)
                .frame(maxWidth: .infinity, minHeight: size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

struct CardDateMetadata: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    let date: CalendarDate
    let monthSize: CGFloat
    let lunarSize: CGFloat
    var alignment: HorizontalAlignment = .leading
    var showsSolarTerm = false

    private var weekday: String {
        locale.calendarIsChinese
            ? "\(date.month)月.\(date.displayDate(locale: locale, template: "EEEE"))"
            : date.displayDate(locale: locale, template: "MMMEEE")
    }

    var body: some View {
        VStack(alignment: alignment, spacing: 2) {
            theme.type.dateText(weekday, role: .caption, fixedSize: monthSize)
                .frame(height: monthSize * 1.25, alignment: .top)
            if locale.language.languageCode?.identifier == "zh",
               let lunar = ArtworkLunarDate.text(year: date.year, month: date.month, day: date.day) {
                let term = showsSolarTerm ? ArtworkSolarTerm.name(year: date.year, month: date.month, day: date.day) : nil
                let display = term.map { "\(lunar) · \($0)" } ?? lunar
                Text(verbatim: locale.calendarChinese(display))
                    .font(theme.type.canvas(size: lunarSize, chinese: true))
                    .frame(height: lunarSize * 1.25, alignment: .top)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

extension CalendarDate {
    var foundationDate: Date? {
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = .autoupdatingCurrent
        components.year = year
        components.month = month
        components.day = day
        return components.date
    }
}

@MainActor
enum CalendarReviewPolicy {
    private static let defaults = UserDefaults.standard
    private static let delightPendingKey = "review.delightPending"
    private static let delightMarkedAtKey = "review.delightMarkedAt"
    private static let postPurchasePendingKey = "review.postPurchasePending"
    private static let readPackIDsKey = "review.readPackIDs"
    private static let versionRequestCountKey = "review.versionRequestCount"
    private static let cooldownSeconds: TimeInterval = 14 * 86400
    private static let delightTTLSeconds: TimeInterval = 7 * 86400
    private static let maxRequestsPerVersion = 2

    private static func recordDay(_ key: String, limit: Int, now: Date) {
        let day = Calendar(identifier: .gregorian).dateComponents(in: .current, from: now)
        let dayKey = "\(day.year!)-\(day.month!)-\(day.day!)"
        var days = defaults.stringArray(forKey: key) ?? []
        guard days.count < limit, !days.contains(dayKey) else { return }
        days.append(dayKey)
        defaults.set(days, forKey: key)
    }

    static func recordVisit(now: Date = .now) {
        if defaults.object(forKey: "review.firstVisit") == nil {
            defaults.set(now, forKey: "review.firstVisit")
        }
        recordDay("review.visitDays", limit: 3, now: now)
    }

    static var hasReadAtLeastOne: Bool {
        (defaults.stringArray(forKey: readPackIDsKey)?.count ?? 0) >= 1
            || !ReadingProgressStore.readCardIDs().isEmpty
            || !ReadingProgressStore.completedComicIDs().isEmpty
    }

    static func recordReading(contentID: String? = nil, now: Date = .now) {
        recordDay("review.readingDays", limit: 2, now: now)
        if let contentID, !contentID.isEmpty {
            ReadingProgressStore.markCardRead(contentID, on: now)
            var ids = defaults.stringArray(forKey: readPackIDsKey) ?? []
            if !ids.contains(contentID), ids.count < 5 {
                ids.append(contentID)
                defaults.set(ids, forKey: readPackIDsKey)
            }
        }
        markPostPurchaseExperienceCompleted(now: now)
    }

    static func markPostPurchaseExperiencePending() {
        defaults.set(true, forKey: postPurchasePendingKey)
    }

    static func markPostPurchaseExperienceCompleted(now: Date = .now) {
        guard defaults.bool(forKey: postPurchasePendingKey) else { return }
        defaults.set(false, forKey: postPurchasePendingKey)
        markDelightMoment(now: now)
    }

    static func markDelightMoment(now: Date = .now) {
        defaults.set(true, forKey: delightPendingKey)
        defaults.set(now, forKey: delightMarkedAtKey)
    }

    static var hasPendingDelightMoment: Bool {
        guard defaults.bool(forKey: delightPendingKey) else { return false }
        if let markedAt = defaults.object(forKey: delightMarkedAtKey) as? Date,
           Date().timeIntervalSince(markedAt) > delightTTLSeconds {
            defaults.set(false, forKey: delightPendingKey)
            return false
        }
        return true
    }

    private static func canClaimInCurrentVersion(now: Date) -> String? {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return nil
        }
        let lastVersion = defaults.string(forKey: "review.lastVersion")
        let countInVersion = (lastVersion == version) ? defaults.integer(forKey: versionRequestCountKey) : 0
        guard countInVersion < maxRequestsPerVersion else { return nil }
        if let last = defaults.object(forKey: "review.lastRequest") as? Date,
           now.timeIntervalSince(last) < cooldownSeconds { return nil }
        return version
    }

    private static func commitClaim(version: String, now: Date) {
        let lastVersion = defaults.string(forKey: "review.lastVersion")
        let nextCount = (lastVersion == version) ? defaults.integer(forKey: versionRequestCountKey) + 1 : 1
        defaults.set(false, forKey: delightPendingKey)
        defaults.set(now, forKey: "review.lastRequest")
        defaults.set(version, forKey: "review.lastVersion")
        defaults.set(nextCount, forKey: versionRequestCountKey)
    }

    static func claimDelightRequest(now: Date = .now) -> Bool {
        guard hasPendingDelightMoment else { return false }
        guard let version = canClaimInCurrentVersion(now: now) else { return false }
        commitClaim(version: version, now: now)
        return true
    }

    static func claimRequest(now: Date = .now) -> Bool {
        let readPacks = defaults.stringArray(forKey: readPackIDsKey)?.count ?? 0
        let firstDayDeepReader = readPacks >= 2
        let returningReader: Bool = {
            guard let first = defaults.object(forKey: "review.firstVisit") as? Date else { return false }
            return now.timeIntervalSince(first) >= 86400
                && (defaults.stringArray(forKey: "review.visitDays")?.count ?? 0) >= 2
                && (defaults.stringArray(forKey: "review.readingDays")?.count ?? 0) >= 1
        }()
        guard (firstDayDeepReader || returningReader),
              let version = canClaimInCurrentVersion(now: now) else { return false }
        commitClaim(version: version, now: now)
        return true
    }

    static func claimIfEligible(now: Date = .now) -> Bool {
        claimDelightRequest(now: now) || claimRequest(now: now)
    }
}
