import SunTzuDailyCore
import SwiftUI
import Foundation

extension DailyStrategy {
    var reading: StrategyReading? {
        guard let reading = StrategyReading.bySource[sourceID],
              reading.source == source else { return nil }
        return reading
    }
}

private enum PlaybookResources {
    static let topics: PlaybookTopics? = try? load("topics.json")

    static func load<T: Decodable>(_ file: String) throws -> T {
        guard let directory = DailyArtworkCatalog.directory else { throw CocoaError(.fileNoSuchFile) }
        let url = directory.appendingPathComponent("Playbook").appendingPathComponent(file)
        let raw = try Data(contentsOf: url, options: .mappedIfSafe)
        let data = file.hasSuffix(".zlib") ? try raw.sunTzuDecompressedZlib() : raw
        return try JSONDecoder().decode(T.self, from: data)
    }
}

/// Independent of the calendar slot. A quotation keeps its commentary when the deck is reordered.
struct StrategyReading: Decodable, Sendable {
    let meaning, modern, example: ComicText
    let original: ComicText?
    let source, citation: String
    let note: String?

    static let bySource: [String: StrategyReading] = {
        guard let dir = DailyArtworkCatalog.directory?.appendingPathComponent("StrategyPortraits") else { return [:] }
        let zlibURL = dir.appendingPathComponent("readings.zlib")
        if let raw = try? Data(contentsOf: zlibURL, options: .mappedIfSafe),
           let data = try? raw.sunTzuDecompressedZlib(),
           let decoded = try? JSONDecoder().decode([String: StrategyReading].self, from: data) {
            return decoded
        }
        let jsonURL = dir.appendingPathComponent("readings.json")
        guard let data = try? Data(contentsOf: jsonURL) else { return [:] }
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

private extension StrategyScenario {
    func subtitle(_ locale: Locale) -> String {
        switch self {
        case .planning: locale.calendarText("先谋后动 · 把握全局", "Plan before acting")
        case .negotiation: locale.calendarText("洞察虚实 · 掌握主动", "Gain the initiative")
        case .leadership: locale.calendarText("选贤任能 · 上下同欲", "Unite your team")
        case .breakthrough: locale.calendarText("出奇制胜 · 因势而变", "Adapt and surprise")
        case .defense: locale.calendarText("守稳底线 · 知止善退", "Know when to retreat")
        case .insight: locale.calendarText("知己知彼 · 见微知著", "Read the early signs")
        }
    }

    // The approved print sheet has two columns and three rows.
    var printIndex: Int {
        switch self {
        case .planning: 0
        case .negotiation: 1
        case .leadership: 2
        case .breakthrough: 3
        case .defense: 4
        case .insight: 5
        }
    }
}

/// Keep only the active language's pre-normalized fields in memory.
private actor PlaybookSearch {
    static let shared = PlaybookSearch()
    private var loadedFile: String?
    private var rows: [String: StrategyScenario.SearchFields] = [:]

    func matches(query: String, locale: Locale) throws -> Set<String> {
        try Task.checkCancellation()
        let file = PlaybookTopics.searchFile(for: locale)
        if loadedFile != file {
            rows = try PlaybookResources.load(file)
            loadedFile = file
        }
        let search = StrategyScenario.SearchQuery(query)
        var hits = Set<String>()
        for (id, fields) in rows {
            try Task.checkCancellation()
            if search.matches(fields) { hits.insert(id) }
        }
        return hits
    }
}

// Resolve only the selected card's bounds, in the coordinate space of its overlay.
// Nothing writes scroll geometry into view state.
private struct PlaybookOrigin<Card>: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

private struct PlaybookReveal: Transition {
    let origin: CGRect?
    let radius: CGFloat

    private struct Window: Shape {
        let origin: CGRect
        let radius: CGFloat
        var progress: CGFloat
        var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        func path(in rect: CGRect) -> Path {
            let t = min(1, max(0, progress))
            let bounds = CGRect(x: origin.minX * (1 - t), y: origin.minY * (1 - t),
                                width: origin.width + (rect.width - origin.width) * t,
                                height: origin.height + (rect.height - origin.height) * t)
            return RoundedRectangle(cornerRadius: radius * (1 - t), style: .continuous).path(in: bounds)
        }
    }

    func body(content: Content, phase: TransitionPhase) -> some View {
        if let origin, !origin.isEmpty {
            // Reveal the final layout instead of resizing the scroll view and reflowing text.
            content
                .clipShape(Window(origin: origin, radius: radius, progress: phase.isIdentity ? 1 : 0))
                .opacity(phase.isIdentity ? 1 : 0)
        } else {
            content.opacity(phase.isIdentity ? 1 : 0)
        }
    }
}

private struct PlaybookCardStyle: ButtonStyle {
    @Environment(\.sunTzuTheme) private var theme
    var tint: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        let m = theme.metrics, k = theme.controls, c = theme.colors
        let down = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: tint == nil ? m.compactCardRadius : m.keyRadius, style: .continuous)
        let lift = down ? m.pressDepth : k.lift
        let animation = down ? Animation.easeOut(duration: theme.motion.keyDownDuration)
                             : .spring(duration: theme.motion.snapDuration, bounce: theme.motion.bounce)
        return configuration.label
            .background {
                shape.fill(tint ?? c.paper)
                    .shadow(color: theme.flat ? .clear : c.highlight, radius: k.blur, x: -lift, y: -lift)
                    .shadow(color: theme.flat ? .clear : c.contact, radius: k.blur, x: lift, y: lift)
            }
            .overlay {
                shape.fill(down ? c.ink.opacity(0.05) : .clear)
                    .strokeBorder(theme.highContrast ? c.secondary : c.highlight.opacity(0.45), lineWidth: m.stroke)
                    .allowsHitTesting(false)
            }
            .scaleEffect(down && !theme.reduceMotion ? k.latchedScale : 1)
            .offset(y: down && !theme.reduceMotion ? m.pressDepth : 0)
            .animation(theme.reduceMotion ? nil : animation, value: down)
            .contentShape(shape)
    }
}

struct StrategySearchView: View {
    @FocusState private var searching: Bool
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @EnvironmentObject private var settings: AppSettingsLibrary
    let year: Int
    let isActive: Bool
    let savedCards: Binding<SavedCards>
    let todayAccess: TodayCardAccess
    let readIDs: Set<String>
    var onReviewOpportunity: (() -> Void)? = nil

    private struct SearchRequest: Equatable {
        let text: String
        let locale: Locale
    }

    @State private var query = ""
    @State private var searchResult: (request: SearchRequest, ids: Set<String>)?
    @State private var failedSearch: SearchRequest?
    private var topicsIndex: PlaybookTopics? { PlaybookResources.topics }
    @State private var selectedScenario: StrategyScenario?
    @State private var selectedItem: CatalogItem?
    @State private var pendingItem: CatalogItem?
    @State private var pendingSaveItem: CatalogItem?
    @State private var showsPaywall = false
    @State private var paywallSource: SunTzuEntry = .playbook
    @State private var hasLoggedSearch = false

    private var hasQuery: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var atHome: Bool { selectedScenario == nil && !hasQuery }
    private var source: SunTzuEntry {
        if hasQuery { return .playbookSearch }
        return selectedScenario == nil ? .playbook : .playbookTopic
    }

    private func filteredItems(in items: [CatalogItem], request: SearchRequest) -> [CatalogItem]? {
        if atHome { return items }
        guard let topicsIndex else { return nil }
        if hasQuery, searchResult?.request != request { return nil }
        let ids = hasQuery ? searchResult?.ids : nil
        return items.filter { item in
            if let ids, !ids.contains(item.page.id) { return false }
            guard let selectedScenario else { return true }
            return topicsIndex.scenarios(for: item.page.id).contains(selectedScenario)
        }
    }

    private func isUnlocked(_ item: CatalogItem) -> Bool {
        if settings.hasFullAccess { return true }
        if topicsIndex?.canPreview(item.page.id, in: selectedScenario, year: year) == true { return true }
        if savedCards.wrappedValue.contains(item.page.id) { return true }
        if let date = item.date.foundationDate, todayAccess.allows(date, hasFullAccess: false) { return true }
        if let today = try? CalendarDate.localDate(),
           item.date.year == today.year && item.date.month == today.month && item.date.day <= 2 {
            return true
        }
        return false
    }

    var body: some View {
        let items = AppCatalog.items(year: year)
        let request = SearchRequest(text: query.trimmingCharacters(in: .whitespacesAndNewlines), locale: locale)
        let matches = filteredItems(in: items, request: request)
        return ZStack {
            theme.colors.paper.ignoresSafeArea()
            VStack(spacing: 0) {
                searchField
                resultsSummary(count: matches?.count, total: items.count)
                if let topicsIndex {
                    topics(topicsIndex.counts(year: year))
                        .allowsHitTesting(atHome)
                        .accessibilityHidden(!atHome)
                        .overlayPreferenceValue(PlaybookOrigin<StrategyScenario>.self) { anchor in
                            GeometryReader { proxy in
                                if !atHome {
                                    searchResults(matches, failed: failedSearch == request)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .background(theme.colors.paper)
                                        .transition(reveal(anchor, in: proxy, radius: theme.metrics.keyRadius))
                                }
                            }
                            .animation(revealAnimation, value: selectedScenario)
                        }
                } else {
                    searchResults(nil, failed: true)
                }
            }
            .allowsHitTesting(selectedItem == nil)
            .accessibilityHidden(selectedItem != nil)
        }
        .overlayPreferenceValue(PlaybookOrigin<CatalogItem>.self) { anchor in
            GeometryReader { proxy in
                if let selectedItem {
                    detail(selectedItem)
                        .transition(reveal(anchor, in: proxy, radius: theme.metrics.compactCardRadius))
                }
            }
            .animation(revealAnimation, value: selectedItem?.id)
        }
        .sensoryFeedback(.selection, trigger: selectedScenario) { _, next in next != nil }
        .task(id: isActive ? request : nil) {
            failedSearch = nil
            guard isActive, !request.text.isEmpty else { return }
            do {
                let ids = try await PlaybookSearch.shared.matches(query: request.text, locale: request.locale)
                try Task.checkCancellation()
                searchResult = (request, ids)
            } catch {
                if !Task.isCancelled { failedSearch = request }
            }
        }
        .onChange(of: isActive) { _, active in
            if !active {
                searching = false
                query = ""
                selectedScenario = nil
                selectedItem = nil
            }
        }
        .onChange(of: query) { _, value in
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                hasLoggedSearch = false
            } else if !hasLoggedSearch {
                hasLoggedSearch = true
                CalendarEvent.strategySearched.log(["scenario": selectedScenario?.rawValue ?? "all"])
            }
        }
        .fullScreenCover(isPresented: $showsPaywall, onDismiss: finishPaywall) {
            NavigationStack { LifetimePaywallView(entry: paywallSource) }
        }
    }

    private var revealAnimation: Animation? {
        theme.reduceMotion || !isActive ? nil : .smooth(duration: theme.motion.settleDuration)
    }

    private func reveal(_ anchor: Anchor<CGRect>?, in proxy: GeometryProxy, radius: CGFloat) -> PlaybookReveal {
        let bounds = CGRect(origin: .zero, size: proxy.size)
        let origin = anchor.map { bounds.intersection(proxy[$0]) }
        return PlaybookReveal(origin: theme.reduceMotion ? nil : origin, radius: radius)
    }

    @ViewBuilder
    private func searchResults(_ matches: [CatalogItem]?, failed: Bool) -> some View {
        if failed {
            SunTzuStatusView(.error, message: settings.text("加载失败", "Load failed"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let matches {
            resultsList(matches)
        } else {
            SunTzuProgress().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func detail(_ selectedItem: CatalogItem) -> some View {
        CatalogDetailOverlay(
            item: selectedItem,
            saved: savedCards,
            onSaveLimit: { target in
                pendingSaveItem = target
                paywallSource = .favoritesLimit
                showsPaywall = true
            },
            onShared: { onReviewOpportunity?() },
            freezePullOnClose: true,
            close: {
                self.selectedItem = nil
                onReviewOpportunity?()
            }
        )
        .calendarScreen("search_reading_detail")
    }

    private var searchField: some View {
        let hint = selectedScenario == nil
            ? settings.text("搜索金句、篇目或场景", "Search quotes, chapters or scenarios")
            : settings.text("在专题内搜索", "Search this topic")
        return HStack(spacing: theme.metrics.small) {
            if let selectedScenario {
                Button {
                    searching = false
                    query = ""
                    self.selectedScenario = nil
                } label: {
                    HStack(spacing: theme.metrics.fine) {
                        Image(systemName: theme.icons.back)
                        Text(selectedScenario.title(locale))
                    }
                    .font(theme.type.caption)
                    .foregroundStyle(theme.colors.accent)
                    .frame(minHeight: theme.metrics.hit)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(settings.text("返回锦囊", "Back to Playbook"))
                .accessibilityValue(selectedScenario.title(locale))
                .accessibilityIdentifier("playbook.back")
            } else {
                Image(systemName: theme.icons.search)
                    .font(theme.type.symbol(size: theme.metrics.inset, weight: .medium))
                    .foregroundStyle(theme.colors.secondary)
                    .accessibilityHidden(true)
            }
            TextField(hint, text: $query, prompt: Text(hint).foregroundColor(theme.colors.secondary))
                .font(theme.type.action)
                .foregroundStyle(theme.colors.ink)
                .tint(theme.colors.accent)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($searching)
                .submitLabel(.search)
                .accessibilityIdentifier("search.query")
            if !query.isEmpty {
                Button { query = ""; searching = false } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme.colors.secondary)
                        .frame(width: theme.metrics.hit, height: theme.metrics.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(settings.text("清除搜索", "Clear search"))
                .accessibilityIdentifier("search.clear")
            }
        }
        .padding(.leading, theme.metrics.inset)
        .padding(.trailing, query.isEmpty ? theme.metrics.inset : 0)
        .frame(minHeight: theme.metrics.hit)
        .sunTzuSurface(.inset, radius: theme.metrics.keyRadius)
        .padding(.horizontal, theme.metrics.padding)
    }

    private func topics(_ counts: [StrategyScenario: Int]) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320, maximum: 600))], spacing: theme.metrics.gap) {
                ForEach(StrategyScenario.allCases) { scenario in
                    topicCard(scenario, count: counts[scenario, default: 0])
                }
            }
            .padding(.horizontal, theme.metrics.inset)
            .padding(.top, theme.metrics.small)
            .padding(.bottom, theme.metrics.gap)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.automatic)
    }

    private func topicCard(_ scenario: StrategyScenario, count: Int) -> some View {
        let index = scenario.printIndex
        let tint: Color = switch index % 3 {
        case 0: theme.colors.playbookPeach
        case 1: theme.colors.playbookSage
        default: theme.colors.playbookBlue
        }
        let title = scenario.title(locale)
        let quantity = settings.text("\(count) 策", "\(count)")
        return Button {
            searching = false
            selectedScenario = scenario
            CalendarEvent.playbookTopic.log(["scenario": scenario.rawValue])
        } label: {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: theme.metrics.small) {
                    HStack(alignment: .firstTextBaseline, spacing: theme.metrics.small) {
                        Text(title).font(theme.type.heading)
                            .foregroundStyle(theme.colors.ink)
                            .lineLimit(1).minimumScaleFactor(0.68)
                        Text(quantity).font(theme.type.caption).fixedSize()
                    }
                    Text(scenario.subtitle(locale))
                        .font(theme.type.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(theme.colors.secondary)
                .multilineTextAlignment(.leading)
                .padding(.vertical, theme.metrics.small)
                .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    .padding(.trailing, -theme.metrics.inset)
            }
            .padding(.leading, theme.metrics.inset)
            .frame(minHeight: 112)
            .background(alignment: .trailing) {
                GeometryReader { proxy in
                    let w = proxy.size.width * 0.47
                    let h = proxy.size.height * 1.18
                    Image("PlaybookArt").resizable()
                        .frame(width: w * 2, height: h * 3)
                        .offset(x: -CGFloat(index % 2) * w, y: -CGFloat(index / 2) * h - h * 0.075)
                        .frame(width: w, height: proxy.size.height, alignment: .topLeading)
                        .clipped()
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0),
                                                     .init(color: .black, location: 0.18)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .blendMode(.multiply)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .background(tint)
            .compositingGroup()
            .clipShape(RoundedRectangle(cornerRadius: theme.metrics.keyRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PlaybookCardStyle(tint: tint))
        .anchorPreference(key: PlaybookOrigin<StrategyScenario>.self, value: .bounds) {
            selectedScenario == scenario ? $0 : nil
        }
        .accessibilityIdentifier("playbook.topic." + scenario.rawValue)
    }

    private func resultsSummary(count resultCount: Int?, total: Int) -> some View {
        let count = resultCount ?? 0
        let summary = atHome ? settings.text("六大专题 · 共 \(total) 策", "6 topics · \(total) strategies")
                             : settings.text("共 \(count) 策", count == 1 ? "1 strategy" : "\(count) strategies")
        return HStack {
            Text(summary)
                .opacity(resultCount == nil ? 0 : 1)
                .accessibilityHidden(resultCount == nil)
                .font(theme.type.caption)
                .foregroundStyle(theme.colors.secondary)
            Spacer(minLength: theme.metrics.fine)
            if !settings.hasFullAccess {
                Button {
                    searching = false
                    paywallSource = source
                    showsPaywall = true
                } label: {
                    HStack(spacing: theme.metrics.fine) {
                        Image(systemName: theme.icons.crown)
                        Text(settings.text("永久解锁全部锦囊", "Unlock all for life"))
                        Image(systemName: theme.icons.more)
                    }
                    .font(theme.type.caption)
                    .foregroundStyle(theme.colors.premium)
                    .frame(minHeight: theme.metrics.hit)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SunTzuKeyStyle(.content))
                .accessibilityIdentifier("search.unlock")
            }
        }
        .frame(minHeight: theme.metrics.hit)
        .padding(.horizontal, theme.metrics.margin)
    }

    @ViewBuilder
    private func resultsList(_ matches: [CatalogItem]) -> some View {
        if matches.isEmpty {
            SunTzuStatusView(.empty, message: settings.text("未找到匹配的兵法条目，试试换个关键词", "No matching strategies. Try another keyword."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: theme.metrics.inset) {
                    ForEach(matches) { item in
                        resultRow(item)
                    }
                }
                .padding(.horizontal, theme.metrics.padding)
                .padding(.top, theme.metrics.gap)
                .padding(.bottom, theme.metrics.padding)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
        }
    }

    private func resultRow(_ item: CatalogItem) -> some View {
        let s = item.page.strategy
        let unlocked = isUnlocked(item)
        let isRead = readIDs.contains(item.page.id)
        return Button {
            searching = false
            CalendarEvent.playbookResult.log(["scenario": selectedScenario?.rawValue ?? "all",
                                             "access": unlocked ? "open" : "locked",
                                             "origin": source.rawValue])
            if unlocked {
                selectedItem = item
            } else {
                pendingItem = item
                paywallSource = source
                showsPaywall = true
            }
        } label: {
            VStack(alignment: .leading, spacing: theme.metrics.tight) {
                HStack(spacing: theme.metrics.small) {
                    Text(s.localizedTitle(locale))
                        .font(theme.type.navigation)
                        .foregroundStyle(theme.colors.accent)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if isRead {
                        Text(settings.text("已读", "Read"))
                            .font(theme.type.label)
                            .foregroundStyle(theme.colors.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(theme.colors.accent.opacity(0.1), in: Capsule())
                    }
                    if !unlocked {
                        SunTzuLockBadge()
                    } else if !settings.hasFullAccess {
                        let jade = Color(red: 0.08, green: 0.38, blue: 0.27)
                        Text(settings.text("免费", "Free"))
                            .font(theme.type.caption)
                            .foregroundStyle(jade)
                            .padding(.horizontal, theme.metrics.tight)
                            .padding(.vertical, theme.metrics.fine)
                            .background(jade.opacity(0.12), in: Capsule())
                            .fixedSize()
                            .accessibilityLabel(settings.text("免费", "Free"))
                    }
                }
                Text(s.localizedQuote(locale))
                    .font(theme.type.subtitle)
                    .foregroundStyle(theme.colors.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: theme.metrics.small) {
                    Text(s.localizedSource(locale))
                        .font(theme.type.caption)
                        .foregroundStyle(theme.colors.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let scenario = selectedScenario ?? topicsIndex?.scenarios(for: item.page.id).first {
                        Text(scenario.title(locale))
                            .font(theme.type.label)
                            .foregroundStyle(theme.colors.secondary)
                            .padding(.horizontal, theme.metrics.small)
                            .padding(.vertical, theme.metrics.fine)
                            .sunTzuSurface(.inset, radius: theme.metrics.reelRadius)
                            .layoutPriority(1)
                    }
                }
            }
            .padding(theme.metrics.inset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PlaybookCardStyle())
        .anchorPreference(key: PlaybookOrigin<CatalogItem>.self, value: .bounds) {
            selectedItem?.id == item.id ? $0 : nil
        }
        .accessibilityIdentifier("playbook.result." + item.page.id)
        .accessibilityHint(unlocked ? "" : settings.text("查看解锁选项", "View unlock options"))
        .multilineTextAlignment(.leading)
    }

    private func finishPaywall() {
        if settings.hasFullAccess {
            if let saveItem = pendingSaveItem {
                savedCards.wrappedValue.set(true, id: saveItem.page.id, year: saveItem.date.year)
            }
            if let target = pendingItem {
                selectedItem = target
            }
        }
        pendingItem = nil
        pendingSaveItem = nil
        if selectedItem == nil, CalendarReviewPolicy.hasPendingDelightMoment {
            onReviewOpportunity?()
        }
    }
}
