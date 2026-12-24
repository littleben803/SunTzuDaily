import StoreKit
import SwiftUI
import Accessibility
import SunTzuDailyCore
import UIKit

struct RootTabView: View {
    var reportsTab = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.sunTzuTheme) private var theme
    @State private var selection: SunTzuTab = .today
    // Keep the pushed collection when rotating between tab bar and sidebar layouts.
    @State private var settingsPath: [AppSettingsView.Destination] = []
    @AppStorage("suntzudaily.savedCards.v2") private var savedData = Data()

    private var savedCards: Binding<SavedCards> {
        Binding(get: { SavedCards(data: savedData) }, set: { value in
            if let data = try? value.encoded() { savedData = data }
        })
    }
    @State private var hingeIsOpen = false
    @State private var duoDetailItem: CatalogItem?
    @State private var duoWallpaperLayout: WallpaperLayout = .original
    @State private var wallpaperPosition = 0
    @State private var todayAccess = TodayCardAccess()
    @State private var selectedTodayDate = TodayCardAccess().today
    @State private var routeRevision = 0
    @State private var showsTodayPaywall = false
    @State private var todayPaywallSource: SunTzuEntry = .today
    @State private var pendingTodayDate: Date?
    @State private var todayReviewSignal = 0
    @EnvironmentObject private var settings: AppSettingsLibrary

    private var canBrowseAllTodayCards: Bool {
        return settings.hasFullAccess
    }

    // The reader handles both the comic library and links inside reading details.
    private var comicPaywallSource: SunTzuEntry {
        switch selection {
        case .today: .todayComic
        case .yearbook: .yearbookComic
        case .settings: .favoritesComic
        default: .comicLibrary
        }
    }

    var body: some View {
        Group {
            GeometryReader { geometry in
                if hingeIsOpen {
                    duoNavigation(size: geometry.size)
                } else if horizontalSizeClass == .regular {
                    iPadNavigation
                } else {
                    compactTabs
                }
            }
            .background {
                if #available(iOS 27.1, *) {
                    DuoHingeObserver { hingeIsOpen = $0 }
                        .allowsHitTesting(false)
                }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                CalendarReviewPolicy.recordVisit()
                settings.reload()
                refreshTodayAccess()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refreshTodayAccess() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in refreshTodayAccess() }
        .onChange(of: canBrowseAllTodayCards) { _, _ in refreshTodayAccess() }
        .calendarScreen(selection == .library ? "comics" : selection.rawValue, visible: reportsTab)
        .onOpenURL(perform: openRoute)
        .comicReader(hasFullAccess: { [settings] in settings.hasFullAccess }) {
            NavigationStack { LifetimePaywallView(entry: comicPaywallSource) }
        }
        .fullScreenCover(isPresented: $showsTodayPaywall, onDismiss: finishTodayPaywall) {
            NavigationStack { todayPaywall }
        }
        .environmentObject(settings)
        .environment(\.locale, Locale(identifier: settings.languageCode))
        .preferredColorScheme(theme.navigation.scheme)
    }

    private var compactTabs: some View {
        VStack(spacing: theme.metrics.small) {
            TabView(selection: $selection) {
                todayPage().tag(SunTzuTab.today).toolbar(.hidden, for: .tabBar)
                ComicShelf().tag(SunTzuTab.library).toolbar(.hidden, for: .tabBar)
                WallpaperWorkshopView(position: $wallpaperPosition, isActive: selection == .wallpaper)
                    .tag(SunTzuTab.wallpaper).toolbar(.hidden, for: .tabBar)
                YearbookView().tag(SunTzuTab.yearbook).toolbar(.hidden, for: .tabBar)
                settingsPage.tag(SunTzuTab.settings).toolbar(.hidden, for: .tabBar)
            }
            SunTzuTabBar(selection: $selection)
                .padding(.horizontal, theme.metrics.margin)
                .padding(.bottom, theme.metrics.small)
        }
        .background(theme.colors.paper.ignoresSafeArea())
    }

    private var iPadNavigation: some View {
        HStack(spacing: theme.metrics.gap) {
            capsuleTabs
            selectedPage(usesTabletLayout: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.leading, theme.metrics.inset)
        .background(theme.colors.paper.ignoresSafeArea())
    }

    private var capsuleTabs: some View {
        ScrollView {
            SunTzuTabBar(selection: $selection, vertical: true)
                .padding(.vertical, theme.metrics.gap)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollClipDisabled()
        .frame(width: theme.metrics.tabHeight + theme.metrics.margin)
    }

    private func duoNavigation(size: CGSize) -> some View {
        HStack(spacing: theme.metrics.small) {
            capsuleTabs
                .padding(.top, theme.metrics.gutter)
                .padding(.leading, theme.metrics.gap)
                .frame(maxHeight: .infinity, alignment: .top)
            Group {
                if selection == .today {
                    todayPage()
                } else if selection == .yearbook {
                    YearbookView(duoDetail: $duoDetailItem)
                } else if selection == .wallpaper {
                    WallpaperWorkshopView(
                        position: $wallpaperPosition,
                        duoLayout: $duoWallpaperLayout,
                        expandsPreview: size.height > size.width
                    )
                } else {
                    selectedPage()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(theme.colors.paper.ignoresSafeArea())
        .accessibilityHidden(duoDetailItem != nil)
        .allowsHitTesting(duoDetailItem == nil)
        .overlay {
            if let item = duoDetailItem {
                CatalogDetailOverlay(
                    item: item,
                    close: { duoDetailItem = nil }
                )
                .calendarScreen("yearbook_reading_detail")
                .ignoresSafeArea()
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .animation(theme.reduceMotion ? nil : .easeInOut(duration: theme.motion.detailDuration), value: duoDetailItem?.id)
        .onDisappear { duoDetailItem = nil }
    }

    @ViewBuilder
    private func selectedPage(usesTabletLayout: Bool = false) -> some View {
        switch selection {
        case .today:
            todayPage()
        case .library: ComicShelf()
        case .wallpaper: WallpaperWorkshopView(position: $wallpaperPosition, expandsPreview: usesTabletLayout)
        case .yearbook: YearbookView()
        case .settings: settingsPage
        }
    }

    private var settingsPage: some View {
        GeometryReader { viewport in
            let layout = ArtworkCardLayout(viewport: viewport.size, regular: horizontalSizeClass == .regular,
                                           theme: theme, landscapeColumns: hingeIsOpen ? 3 : 4)
            NavigationStack(path: $settingsPath) {
                AppSettingsView(savedCards: savedCards, todayAccess: todayAccess, cardLayout: layout)
            }
        }
    }

    private func todayPage() -> some View {
        TodayView(selectedDate: $selectedTodayDate, saved: savedCards,
                  routeRevision: routeRevision, dateAccess: todayAccess,
                  onDateLimit: { requestTodayPaywall(for: $0, source: .today) },
                  reviewTriggerSignal: todayReviewSignal)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.paper.ignoresSafeArea())
    }

    private var todayPaywall: some View {
        LifetimePaywallView(entry: todayPaywallSource)
    }

    private func requestTodayPaywall(for date: Date, source: SunTzuEntry) {
        if !showsTodayPaywall { todayPaywallSource = source }
        pendingTodayDate = date
        showsTodayPaywall = true
    }

    private func finishTodayPaywall() {
        let destination = pendingTodayDate
        pendingTodayDate = nil
        if settings.hasFullAccess, let destination {
            showTodayDate(destination)
        }
        if CalendarReviewPolicy.hasPendingDelightMoment {
            todayReviewSignal += 1
        }
    }

    private func refreshTodayAccess() {
        let access = TodayCardAccess()
        if todayAccess != access { todayAccess = access }
        if !access.allows(selectedTodayDate, hasFullAccess: canBrowseAllTodayCards) {
            showTodayDate(access.today)
        }
    }

    private func openRoute(_ url: URL) {
        guard case let .date(date) = AppRoute(url: url),
              let destination = foundationDate(for: date)
        else {
            return
        }

        duoDetailItem = nil
        selection = .today
        refreshTodayAccess()
        let allowed = todayAccess.allows(destination, hasFullAccess: canBrowseAllTodayCards)
        (allowed ? CalendarEvent.dateLink : .dateLinkLocked).log()
        if allowed {
            pendingTodayDate = nil
            showsTodayPaywall = false
            showTodayDate(destination)
        } else {
            requestTodayPaywall(for: destination, source: .dateLink)
        }
    }

    private func showTodayDate(_ date: Date) {
        selectedTodayDate = date
        routeRevision &+= 1
    }

    private func foundationDate(for date: CalendarDate) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let noon = calendar.date(from: DateComponents(
            year: date.year,
            month: date.month,
            day: date.day,
            hour: 12
        ))
        return noon.map(calendar.startOfDay(for:))
    }
}

struct CatalogItem: Identifiable {
    let date: CalendarDate
    let page: ArtworkPage
    var id: String { "\(date.year)-\(date.month)-\(date.day)-\(page.id)" }
}

enum AppCatalog {
    static var wallpaperPages: [ArtworkPage] {
        let pages = DailyArtworkCatalog.pages
        guard let day = try? CalendarDate.localDate(),
              let start = pages.firstIndex(where: { $0.month == day.month && $0.day == day.day })
        else { return pages }
        return Array(pages[start...] + pages[..<start])
    }

    static func items(year: Int) -> [CatalogItem] {
        DailyArtworkCatalog.pages.compactMap { page in
            guard let date = try? CalendarDate(year: year, month: page.month, day: page.day) else { return nil }
            return CatalogItem(date: date, page: page)
        }
    }

}

struct ScreenTitle: View {
    @Environment(\.sunTzuTheme) private var theme
    let title: String
    var body: some View {
        Text(title)
            .font(theme.type.heading)
            .foregroundStyle(theme.colors.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.metrics.padding)
            .padding(.vertical, theme.metrics.gap)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct YearbookView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.requestReview) private var requestReview
    private enum Action {
        case chooseYear
        case showMonth(Int)
        case openDetail(CatalogItem)
    }

    var duoDetail: Binding<CatalogItem?>? = nil
    @EnvironmentObject private var settings: AppSettingsLibrary
    @Environment(\.scenePhase) private var scenePhase
    @State private var currentDate = try! CalendarDate.localDate()
    @State private var selectedYear: Int?
    @State private var selectedMonth: Int?
    @State private var selectedItem: CatalogItem?
    @State private var showsYearPicker = false
    @State private var showsPaywall = false
    @State private var pendingAction: Action?
    @State private var reviewTrigger = 0

    private var year: Int { (settings.hasFullAccess ? selectedYear : nil) ?? currentDate.year }
    private var month: Int { (settings.hasFullAccess ? selectedMonth : nil) ?? currentDate.month }

    var body: some View {
        GeometryReader { viewport in
            page(size: viewport.size)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { refreshCurrentDate() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refreshCurrentDate() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in refreshCurrentDate() }
        .onChange(of: settings.hasFullAccess) { _, _ in refreshCurrentDate() }
        .fullScreenCover(isPresented: $showsPaywall, onDismiss: finishPaywall) {
            NavigationStack { paywall }
        }
        .task(id: reviewTrigger) {
            guard reviewTrigger > 0,
                  selectedItem == nil,
                  !showsPaywall,
                  UIDevice.current.userInterfaceIdiom == .phone else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, selectedItem == nil, !showsPaywall else { return }
            if CalendarReviewPolicy.claimIfEligible() {
                requestReview()
            }
        }
    }

    private func page(size: CGSize) -> some View {
        let layout = ArtworkCardLayout(viewport: size, regular: horizontalSizeClass == .regular,
                                       theme: theme, landscapeColumns: duoDetail == nil ? 4 : 3)
        return ZStack {
            theme.colors.paper.ignoresSafeArea()
            VStack(spacing: theme.metrics.gap) {
                ScreenTitle(title: SunTzuTab.yearbook.title(locale))
                picker
                YearbookMonthGrid(year: year, month: month, layout: layout,
                                  isDetailUnlocked: isDetailUnlocked) { item in
                    request(.openDetail(item))
                }
                // Let card shadows extend into the gap below the month picker.
                .padding(.top, -theme.metrics.gap)
                // Each month starts at the top with a fresh lazy layout.
                .id("\(year)-\(month)")
            }
            if let selectedItem {
                CatalogDetailOverlay(item: selectedItem) {
                    self.selectedItem = nil
                    reviewTrigger += 1
                }
                    .calendarScreen("yearbook_reading_detail")
                    .transition(.opacity).zIndex(4)
            }
        }
        .animation(theme.reduceMotion ? nil : .easeInOut(duration: theme.motion.snapDuration), value: selectedItem?.id)
    }

    private var picker: some View {
        HStack(spacing: theme.metrics.rowGap) {
            Button { request(.chooseYear) } label: {
                HStack(spacing: theme.navigation.yearIconGap) {
                    theme.type.dateText(locale.calendarText("\(String(year))年", String(year)), role: .subtitle)
                    Image(systemName: settings.hasFullAccess ? theme.icons.close : theme.icons.locked)
                        .font(theme.type.symbol(size: theme.navigation.yearIcon, weight: .medium))
                }
                .foregroundStyle(theme.colors.ink)
                .padding(.horizontal, theme.navigation.yearInset)
                .frame(height: theme.navigation.yearHeight)
                .frame(minHeight: theme.metrics.hit)
                .contentShape(Rectangle())
            }
            .buttonStyle(SunTzuKeyStyle())
            .fixedSize()
            .accessibilityLabel(locale.calendarText("选择年份，当前\(String(year))年", "Choose year, current year \(year)"))
            .accessibilityHint(settings.hasFullAccess ? "" : settings.text("打开解锁选项", "Opens unlock options"))
            .popover(isPresented: $showsYearPicker) { yearPicker }
            SunTzuDivider(.year)
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: theme.metrics.gap) {
                        ForEach(1...12, id: \.self) { value in
                            Button { request(.showMonth(value)) } label: {
                                theme.type.dateText(locale.calendarMonth(value), role: .action)
                                    .frame(minWidth: theme.metrics.hit, minHeight: theme.metrics.hit)
                            }
                            .buttonStyle(SunTzuKeyStyle(selected: value == month))
                            .accessibilityAddTraits(value == month ? .isSelected : [])
                            .id(value)
                        }
                    }
                    .padding(theme.metrics.small)
                }
                .scrollIndicators(.hidden)
                .onAppear { reader.scrollTo(month, anchor: .center) }
                .onChange(of: year) { _, _ in reader.scrollTo(month, anchor: .center) }
                .onChange(of: month) { _, value in
                    withAnimation(theme.reduceMotion ? nil : .easeOut(duration: theme.motion.selectionDuration)) { reader.scrollTo(value, anchor: .center) }
                }
            }
            .frame(height: theme.metrics.tabHeight)
        }
        .padding(.horizontal, theme.metrics.gutter)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var yearPicker: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: theme.metrics.gap) {
                    ForEach((currentDate.year - 10)...(currentDate.year + 10), id: \.self) { value in
                        Button {
                            if value != year { CalendarEvent.yearSelected.log() }
                            selectedYear = value
                            showsYearPicker = false
                        } label: {
                            HStack {
                                theme.type.dateText(locale.calendarText("\(String(value))年", String(value)), role: .subtitle)
                                Spacer()
                                if value == year { Image(systemName: theme.icons.check) }
                            }
                            .foregroundStyle(value == year ? theme.colors.date : theme.colors.ink)
                            .frame(minHeight: theme.metrics.hit)
                            .padding(.horizontal, theme.metrics.inset)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(SunTzuKeyStyle(selected: value == year))
                        .id(value)
                    }
                }
                .padding(theme.metrics.gap)
            }
            .background(theme.colors.paper)
            .frame(width: theme.navigation.yearList.width, height: theme.navigation.yearList.height)
            .onAppear { reader.scrollTo(year, anchor: .center) }
        }
        .presentationCompactAdaptation(.popover)
    }

    private var paywall: some View {
        let entry: SunTzuEntry = switch pendingAction {
        case .chooseYear: .year
        case .showMonth: .month
        case .openDetail, nil: .detail
        }
        return LifetimePaywallView(entry: entry)
    }

    private func isDetailUnlocked(_ date: CalendarDate) -> Bool {
        settings.hasFullAccess || (date.year == currentDate.year && date.month == currentDate.month && date.day <= 2)
    }

    private func request(_ action: Action) {
        refreshCurrentDate()
        switch action {
        case .showMonth(let value) where value == month:
            return
        case .openDetail(let item) where isDetailUnlocked(item.date):
            perform(action)
        default:
            if settings.hasFullAccess {
                perform(action)
            } else {
                pendingAction = action
                showsPaywall = true
            }
        }
    }

    private func finishPaywall() {
        let action = pendingAction
        pendingAction = nil
        if settings.hasFullAccess, let action { perform(action) }
        if selectedItem == nil, CalendarReviewPolicy.hasPendingDelightMoment {
            reviewTrigger += 1
        }
    }

    private func perform(_ action: Action) {
        switch action {
        case .chooseYear:
            showsYearPicker = true
        case .showMonth(let value):
            if value != month { CalendarEvent.monthSelected.log() }
            selectedMonth = value
        case .openDetail(let item):
            if let duoDetail {
                duoDetail.wrappedValue = item
            } else {
                selectedItem = item
            }
        }
    }

    private func refreshCurrentDate() {
        if let date = try? CalendarDate.localDate(), date != currentDate { currentDate = date }
        if !settings.hasFullAccess {
            showsYearPicker = false
            if let item = duoDetail?.wrappedValue ?? selectedItem, !isDetailUnlocked(item.date) {
                duoDetail?.wrappedValue = nil
                selectedItem = nil
            }
        }
    }
}

private struct YearbookMonthGrid: View {
    let year: Int
    let month: Int
    let layout: ArtworkCardLayout
    let isDetailUnlocked: (CalendarDate) -> Bool
    let openDetail: (CatalogItem) -> Void
    @State private var items: [CatalogItem] = []

    var body: some View {
        ArtworkCardGrid(items: items, layout: layout, identifier: "yearbook",
                        isUnlocked: { isDetailUnlocked($0.date) }, openDetail: openDetail)
            .task {
                guard items.isEmpty else { return }
                items = AppCatalog.items(year: year).filter { $0.date.month == month }
            }
    }
}

struct ArtworkCardGrid: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary
    let items: [CatalogItem]
    let layout: ArtworkCardLayout
    let identifier: String
    let isUnlocked: (CatalogItem) -> Bool
    var removeFromSaved: ((CatalogItem) -> Void)? = nil
    let openDetail: (CatalogItem) -> Void

    var body: some View {
        let m = theme.metrics
        let count = layout.columnCount
        ScrollView {
            HStack(alignment: .top, spacing: m.inset) {
                ForEach(0..<count, id: \.self) { column in
                    LazyVStack(spacing: m.rowGap) {
                        let indices = stride(from: column, to: items.count, by: count)
                        ForEach(indices.map { (index: $0, item: items[$0]) }, id: \.item.id) { entry in
                            card(entry.item, index: entry.index)
                                .accessibilitySortPriority(Double(items.count - entry.index))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, m.gutter)
            .padding(.top, m.inset)
            .padding(.bottom, m.small)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func card(_ item: CatalogItem, index: Int) -> some View {
        let locked = !isUnlocked(item)
        let next = index + layout.columnCount
        let neighbor = items.indices.contains(next) ? items[next] : nil
        let face = CatalogCard(item: item, locked: locked, next: neighbor,
                               nextLocked: neighbor.map { !isUnlocked($0) } ?? false)
            .aspectRatio(layout.faceRatio, contentMode: .fit)
        let button = Button { openDetail(item) } label: {
            if locked {
                face.modifier(SunTzuLockedPreview(cornerRadius: theme.metrics.compactCardRadius))
            } else {
                face
            }
        }
        .buttonStyle(SunTzuKeyStyle(.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cardLabel(for: item, locked: locked))
        .accessibilityIdentifier("\(identifier).card.\(item.page.id)")
        .accessibilityAddTraits(.isButton)

        if let removeFromSaved {
            button
                .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: theme.metrics.compactCardRadius, style: .continuous))
                .contextMenu {
                    Button(role: .destructive) { removeFromSaved(item) } label: {
                        Label(settings.text("取消收藏", "Remove from Saved"), systemImage: "bookmark.slash")
                    }
                    .accessibilityIdentifier("favorites.remove")
                }
        } else {
            button
        }
    }

    private func cardLabel(for item: CatalogItem, locked: Bool) -> String {
        let date = item.date
        if locked {
            return settings.text("\(date.month)月\(date.day)日，已锁定，打开解锁选项",
                                 "\(date.month)/\(date.day), Locked, open unlock options")
        }
        let art = item.page.strategy
        let readingZh = "\(art.quote) \(art.source)"
        let readingEn = "\(art.quoteEn) \(art.sourceEn)"
        return settings.text("\(date.month)月\(date.day)日，\(readingZh)，打开兵法详解",
                             "\(date.month)/\(date.day), \(readingEn), Open reading details")
    }

}

private struct CatalogCard: View {
    @Environment(\.displayScale) private var displayScale
    @Environment(\.locale) private var locale
    let item: CatalogItem
    let locked: Bool
    let next: CatalogItem?
    let nextLocked: Bool

    var body: some View {
        GeometryReader { area in
            if let request = item.page.previewRequest(size: area.size, scale: locked ? 1 : displayScale) {
                let neighbor = next?.page.previewRequest(size: area.size, scale: nextLocked ? 1 : displayScale)
                ArtworkImageView(request, neighbors: neighbor.map { [$0] } ?? [],
                                 failureMessage: locale.calendarText("加载失败", "Load failed")) { bitmap in
                    Color.clear.overlay {
                        if let image = bitmap?.image {
                            ArtworkCardFace(card: item.card(image: Image(uiImage: image), locale: locale), art: item.page.strategy)
                        }
                    }
                }
            }
        }
    }
}

private struct WallpaperWorkshopView: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.requestReview) private var requestReview
    private enum Action {
        case layout(WallpaperLayout)
        case export(ArtworkPage, WallpaperLayout)
        case preview(position: Int)
    }

    private static let freePreviewRange = -1...1
    private static let freeBoundaryRange = -2...2

    // Position zero is the session anchor. Only lookup indices wrap.
    @Binding var position: Int
    var duoLayout: Binding<WallpaperLayout>? = nil
    var isActive = true
    var expandsPreview = false
    private var reduceMotion: Bool { theme.reduceMotion }
    @EnvironmentObject private var settings: AppSettingsLibrary
    @State private var showsPaywall = false
    @State private var pendingAction: Action?
    @State private var phoneLayout: WallpaperLayout = .original
    private var layout: WallpaperLayout {
        get { duoLayout?.wrappedValue ?? phoneLayout }
        nonmutating set {
            if let duoLayout { duoLayout.wrappedValue = newValue }
            else { phoneLayout = newValue }
        }
    }
    @State private var scrollTarget: Int? = 0
    @State private var isScrolling = false
    @State private var userScrollPending = false
    @State private var userScrollRevision = 0
    @GestureState private var isDragging = false
    @State private var centeredTarget: Int?
    @State private var isChangingLayout = false
    @State private var layoutAnimationRevision = 0
    @State private var toastMessage: String?
    @State private var toastRevision = 0
    @State private var showsExportUnavailableNotice = false
    @State private var exportTask: Task<Void, Never>?
    @State private var exportError: String?
    @State private var shareRequest: ShareRequest?
    @State private var reviewTrigger = 0
    // Keep the existing carousel limits, anchored on the current local day.
    @State private var items: [ArtworkPage] = AppCatalog.wallpaperPages
    private var selectedIndex: Int { items.isEmpty ? 0 : wrappedIndex(position) }

    var body: some View {
        ZStack {
            theme.colors.paper.ignoresSafeArea()
            VStack(spacing: theme.metrics.gap) {
                ScreenTitle(title: SunTzuTab.wallpaper.pageTitle(locale))
                layoutPicker
                carousel
                    .padding(.bottom, expandsPreview && duoLayout == nil ? theme.metrics.padding : 0)
                Button(action: exportWallpaper) {
                    Group {
                        if exportTask != nil {
                            SunTzuProgress().accessibilityLabel(locale.calendarText("正在生成高清壁纸", "Generating HD wallpaper"))
                        } else {
                            Text(locale.calendarText("导出高清壁纸", "Export HD Wallpaper")).font(theme.type.subtitle)
                        }
                    }
                    .foregroundStyle(theme.colors.accent)
                    .frame(maxWidth: .infinity, minHeight: theme.metrics.tabHeight)
                }
                .buttonStyle(SunTzuKeyStyle())
                .padding(.horizontal, theme.metrics.padding)
                .padding(.bottom, theme.metrics.regular)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            items = AppCatalog.wallpaperPages
        }
        .onChange(of: settings.hasFullAccess, initial: true) { _, hasFullAccess in
            if !hasFullAccess, !Self.freeBoundaryRange.contains(position), pendingAction == nil {
                position = 0
            }
        }
        .fullScreenCover(isPresented: $showsPaywall, onDismiss: finishPaywall) {
            NavigationStack { paywall }
        }
        .task(id: reviewTrigger) {
            guard reviewTrigger > 0,
                  shareRequest == nil,
                  !showsPaywall,
                  exportTask == nil,
                  UIDevice.current.userInterfaceIdiom == .phone else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, shareRequest == nil, !showsPaywall, exportTask == nil else { return }
            if CalendarReviewPolicy.claimDelightRequest() {
                requestReview()
            }
        }
        .overlay(alignment: .bottom) {
            if let toastMessage {
                SunTzuToast(toastMessage)
                    .padding(.horizontal, theme.metrics.padding)
                    .padding(.bottom, theme.card.toastInset)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .task(id: toastRevision) {
            guard toastMessage != nil else { return }
            do { try await Task.sleep(for: .seconds(theme.motion.toastDuration)) } catch { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: theme.motion.fadeDuration)) { toastMessage = nil }
        }
        .onChange(of: isActive) { _, active in
            if !active { exportTask?.cancel() }
        }
        .onDisappear { exportTask?.cancel() }
        .sheet(item: $shareRequest) { request in
            ActivityShareSheet(request: request) {
                showToast(settings.text("已保存到相册", "Saved to Photos"))
                CalendarReviewPolicy.markDelightMoment()
                reviewTrigger += 1
            }
        }
        .alert(locale.calendarText("导出失败", "Export Failed"), isPresented: exportErrorBinding) {
            Button(locale.calendarText("知道了", "OK"), role: .cancel) {}
        } message: {
            Text(exportError ?? locale.calendarText("无法生成高清壁纸", "Unable to generate the wallpaper"))
        }
    }

    private func showToast(_ message: String) {
        toastMessage = message
        toastRevision += 1
        AccessibilityNotification.Announcement(message).post()
    }

    private func exportWallpaper() {
        guard !isScrolling, !isChangingLayout else {
            showToast(locale.calendarText("画面调整中，请稍候再导出", "Adjusting the layout. Please try exporting again shortly."))
            return
        }
        guard exportTask == nil else {
            showToast(locale.calendarText("壁纸正在生成，请稍候", "Generating your wallpaper. Please wait."))
            return
        }
        guard items.indices.contains(selectedIndex) else {
            showToast(locale.calendarText("暂无可导出的壁纸", "No wallpaper is available to export."))
            return
        }
        let item = items[selectedIndex]
        let exportLayout = layout
        CalendarEvent.exportRequest.log(["layout": exportLayout.analyticsName])
        if settings.hasFullAccess {
            performExport(item, layout: exportLayout)
        } else {
            requestPaywall(.export(item, exportLayout))
        }
    }

    private func performExport(_ page: ArtworkPage, layout exportLayout: WallpaperLayout) {
        guard exportTask == nil else { return }
        exportError = nil
        exportTask = Task { @MainActor in
            defer { exportTask = nil }
            do {
                let url = try await WallpaperExporter.export(page: page, layout: exportLayout, locale: locale, theme: theme)
                guard !Task.isCancelled else { return }
                CalendarEvent.exportReady.log(["layout": exportLayout.analyticsName])
                shareRequest = ShareRequest(activityItems: [url], layout: exportLayout)
            } catch {
                guard !Task.isCancelled else { return }
                CalendarEvent.exportFailed.log(["layout": exportLayout.analyticsName])
                exportError = (error as? WallpaperExportError)?.message(locale: locale) ?? error.localizedDescription
            }
        }
    }

    private var exportErrorBinding: Binding<Bool> {
        Binding(
            get: { exportError != nil },
            set: { isPresented in
                if !isPresented { exportError = nil }
            }
        )
    }

    @ViewBuilder private var carousel: some View {
        if items.isEmpty {
            SunTzuStatusView(.empty, message: locale.calendarText("暂无壁纸内容", "No Wallpapers Available"))
        } else {
            GeometryReader { proxy in
                let ratio = WallpaperPreview.screenAspectRatio
                let maximumWidth = if expandsPreview {
                    proxy.size.width * 0.80
                } else {
                    min(360, proxy.size.width * (duoLayout != nil ? 0.46 : 0.70))
                }
                let width = max(1, min(maximumWidth, (proxy.size.height - 28) * ratio))
                let height = width / ratio
                trackScrollActivity(
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: theme.metrics.rowGap) {
                            ForEach(scrollPositions, id: \.self) { target in
                                trackAlignment(
                                    carouselCard(at: target, relativeIndex: target - position)
                                        .frame(width: width, height: height)
                                        .sunTzuWallpaperShadow(),
                                    target: target, viewportWidth: proxy.size.width
                                )
                                .id(target)
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.vertical, theme.metrics.rowGap)
                    }
                    .contentMargins(.horizontal, (proxy.size.width - width) / 2, for: .scrollContent)
                    .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
                    .scrollPosition(id: $scrollTarget, anchor: .center)
                    .scrollIndicators(.hidden)
                    // Let the card shadows fade into the shared page background.
                    .scrollClipDisabled()
                    .coordinateSpace(name: "wallpaper-scroll")
                )
                .onChange(of: position, initial: true) { _, target in
                    if scrollTarget != target { scrollTarget = target }
                }
                .task(id: scrollTarget) {
                    // View-aligned scrolling can publish its final target after the idle phase.
                    // Reconcile that late value as well, so an unpaid fling never stays past the gate.
                    guard !settings.hasFullAccess else { return }
                    try? await Task.sleep(for: .milliseconds(80))
                    guard !Task.isCancelled, !isScrolling, scrollTarget != position else { return }
                    finishScrolling()
                    clearUserScrollLater()
                }
                .accessibilityElement(children: duoLayout != nil || !settings.hasFullAccess ? .contain : .ignore)
                .accessibilityLabel(locale.calendarText("壁纸预览，\(layout.title(locale: locale))，内容 \(items[selectedIndex].id)", "Wallpaper preview, \(layout.title(locale: locale)), content \(items[selectedIndex].id)"))
                .accessibilityValue(locale.calendarText("第 \(selectedIndex + 1) 张，共 \(items.count) 张", "\(selectedIndex + 1) of \(items.count)"))
                .accessibilityHint(locale.calendarText("向上或向下轻扫切换壁纸", "Swipe up or down to change wallpapers"))
                .accessibilityAdjustableAction { direction in
                    moveCarousel(to: position + (direction == .increment ? 1 : -1))
                }
                .accessibilityAction(named: Text(locale.calendarText("上一张壁纸", "Previous wallpaper"))) {
                    moveCarousel(to: position - 1)
                }
                .accessibilityAction(named: Text(locale.calendarText("下一张壁纸", "Next wallpaper"))) {
                    moveCarousel(to: position + 1)
                }
            }
            .frame(minHeight: 240)
            // Keep overflowing previews inside the carousel, away from tablet navigation.
            // The existing vertical inset preserves room for the card shadows.
            .clipped()
        }
    }

    private var scrollPositions: Range<Int> {
        // Both access states use the same continuous track. The lock only affects cards and settling.
        (-items.count)..<(items.count * 2)
    }

    @ViewBuilder
    private func trackScrollActivity<Content: View>(_ content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollPhaseChange { _, phase in
                if phase == .tracking || phase == .interacting {
                    userScrollPending = true
                    userScrollRevision += 1
                }
                isScrolling = phase != .idle
                if phase == .idle {
                    finishScrolling()
                    clearUserScrollLater()
                }
            }
        } else {
            // iOS 17 exposes no scroll phases. Observe alignment and touch state only;
            // native ScrollView continues to own all movement and deceleration.
            content
                .simultaneousGesture(DragGesture(minimumDistance: 0)
                    .updating($isDragging) { _, dragging, _ in dragging = true }
                    .onChanged { _ in
                        if !isScrolling {
                            isScrolling = true
                            userScrollPending = true
                            userScrollRevision += 1
                        }
                    })
                .task(id: isDragging ? nil : centeredTarget) {
                    guard let target = centeredTarget, !isDragging else { return }
                    do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                    guard !isDragging, centeredTarget == target else { return }
                    finishScrolling()
                    clearUserScrollLater()
                }
        }
    }

    private func clearUserScrollLater() {
        let revision = userScrollRevision
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            if !isScrolling, userScrollRevision == revision { userScrollPending = false }
        }
    }

    @ViewBuilder
    private func trackAlignment<Content: View>(_ content: Content, target: Int, viewportWidth: CGFloat) -> some View {
        if #available(iOS 18, *) {
            content
        } else {
            content.onGeometryChange(for: Bool.self) { proxy in
                abs(proxy.frame(in: .named("wallpaper-scroll")).midX - viewportWidth / 2) < 1
            } action: { centered in
                if centered { centeredTarget = target }
                else if centeredTarget == target { centeredTarget = nil }
            }
        }
    }

    private func wrappedIndex(_ index: Int) -> Int {
        (index % items.count + items.count) % items.count
    }

    private func isPreviewUnlocked(at target: Int) -> Bool {
        settings.hasFullAccess || Self.freePreviewRange.contains(target)
    }

    @ViewBuilder
    private func carouselCard(at target: Int, relativeIndex: Int) -> some View {
        let unlocked = isPreviewUnlocked(at: target)
        let card = WallpaperPreview(page: items[wrappedIndex(target)], layout: layout, isActive: isActive,
                                    locked: !unlocked,
                                    neighbors: [target - 1, target + 1].map { items[wrappedIndex($0)] })
            .equatable()
        if unlocked {
            if duoLayout != nil, target != position {
                Button { moveCarousel(to: target) } label: { card }
                    .buttonStyle(SunTzuKeyStyle(.content))
                    .accessibilityLabel(target < position ? locale.calendarText("将左侧壁纸移到中央", "Move the left wallpaper to the center") : locale.calendarText("将右侧壁纸移到中央", "Move the right wallpaper to the center"))
            } else {
                card
            }
        } else {
            card.modifier(SunTzuLockedPreview(cornerRadius: theme.wallpaper.radius))
                .contentShape(RoundedRectangle(cornerRadius: theme.wallpaper.radius))
                .onTapGesture { openLockedPreview(at: target) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(lockedPreviewLabel(relativeIndex))
                .accessibilityHint(settings.text("打开解锁选项", "Opens unlock options"))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { openLockedPreview(at: target) }
        }
    }

    private func openLockedPreview(at target: Int) {
        let selected = min(Self.freeBoundaryRange.upperBound, max(Self.freeBoundaryRange.lowerBound, target))
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            position = selected
            scrollTarget = selected
        }
        requestPaywall(.preview(position: target))
    }

    private func lockedPreviewLabel(_ relativeIndex: Int) -> String {
        switch relativeIndex {
        case ..<0: settings.text("左侧壁纸，已锁定", "Left wallpaper, locked")
        case 0: settings.text("当前壁纸，已锁定", "Current wallpaper, locked")
        default: settings.text("右侧壁纸，已锁定", "Right wallpaper, locked")
        }
    }

    private func moveCarousel(to target: Int) {
        guard !showsPaywall, !isChangingLayout, scrollPositions.contains(target) else { return }
        guard scrollTarget != target else {
            position = target
            return
        }
        isScrolling = true
        userScrollPending = true
        userScrollRevision += 1
        withAnimation(reduceMotion ? nil : .smooth(duration: theme.motion.carouselDuration)) {
            scrollTarget = target
        }
        if reduceMotion {
            finishScrolling()
            clearUserScrollLater()
        }
    }

    private func finishScrolling() {
        guard let target = scrollTarget else { return }
        let origin = position
        let destination = settings.hasFullAccess
            ? target
            : min(Self.freeBoundaryRange.upperBound, max(Self.freeBoundaryRange.lowerBound, target))
        if userScrollPending, !items.isEmpty, wrappedIndex(origin) != wrappedIndex(destination) {
            CalendarEvent.preview.log()
        }
        isScrolling = false
        if !settings.hasFullAccess {
            let settled = min(Self.freeBoundaryRange.upperBound, max(Self.freeBoundaryRange.lowerBound, target))
            if settled != target {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    position = settled
                    scrollTarget = settled
                }
            } else {
                position = settled
            }
            let enteredLockedBoundary = Self.freePreviewRange.contains(origin) && !Self.freePreviewRange.contains(settled)
            let pushedPastLockedBoundary = userScrollPending && !Self.freePreviewRange.contains(origin) && target != settled
            if (enteredLockedBoundary || pushedPastLockedBoundary), pendingAction == nil {
                requestPaywall(.preview(position: settled))
            }
            return
        }
        position = target
        if target <= -items.count + 2 || target >= items.count * 2 - 3 {
            // Recenter equivalent content only at the distant cycle boundary, after scrolling stops.
            let equivalent = wrappedIndex(target)
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                position = equivalent
                scrollTarget = equivalent
            }
        }
    }

    private var paywall: some View {
        let entry: SunTzuEntry = switch pendingAction {
        case .layout: .layout
        case .export: .export
        case .preview, nil: .preview
        }
        return LifetimePaywallView(entry: entry)
    }

    private func requestPaywall(_ action: Action) {
        guard !showsPaywall, !isScrolling else { return }
        pendingAction = action
        showsPaywall = true
    }

    private func finishPaywall() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        if settings.hasFullAccess {
            switch action {
            case .layout(let candidate):
                selectLayout(candidate)
                if CalendarReviewPolicy.hasPendingDelightMoment { reviewTrigger += 1 }
            case .export(let page, let layout):
                performExport(page, layout: layout)
            case .preview(let target):
                moveCarousel(to: target)
                if CalendarReviewPolicy.hasPendingDelightMoment { reviewTrigger += 1 }
            }
        }
    }

    private func selectLayout(_ candidate: WallpaperLayout) {
        guard candidate != layout else { return }
        CalendarEvent.layout.log(["layout": candidate.analyticsName])
        layoutAnimationRevision += 1
        let revision = layoutAnimationRevision
        guard !reduceMotion else {
            layout = candidate
            isChangingLayout = false
            return
        }
        isChangingLayout = true
        withAnimation(.easeOut(duration: theme.motion.selectionDuration), completionCriteria: .removed) {
            layout = candidate
        } completion: {
            if layoutAnimationRevision == revision { isChangingLayout = false }
        }
    }

    private var layoutPicker: some View {
        HStack(spacing: theme.metrics.inset) {
            ForEach(WallpaperLayout.allCases) { candidate in
                Button {
                    selectLayout(candidate)
                } label: {
                    Text(candidate.title(locale: locale)).frame(maxWidth: .infinity)
                }
                .buttonStyle(SunTzuKeyStyle(selected: candidate == layout))
            }
        }
        .padding(.horizontal, theme.metrics.padding)
        .frame(maxWidth: theme.metrics.maxCardWidth)
    }
}

enum WallpaperLayout: String, CaseIterable, Identifiable {
    case original, artworkOnly
    var analyticsName: String { self == .original ? "original" : "artwork_only" }
    var id: String { rawValue }
    func title(locale: Locale) -> String { self == .original ? locale.calendarText("原稿排版", "Original Layout") : locale.calendarText("仅插画", "Artwork Only") }
}

private struct WallpaperPreview: View, Equatable {
    @Environment(\.locale) private var locale
    @Environment(\.displayScale) private var displayScale
    static var screenAspectRatio: CGFloat {
        let size = WallpaperExporter.outputPixelSize
        return size.width / size.height
    }
    let page: ArtworkPage
    let layout: WallpaperLayout
    let isActive: Bool
    let locked: Bool
    let neighbors: [ArtworkPage]

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.page.id == rhs.page.id && lhs.layout == rhs.layout && lhs.isActive == rhs.isActive
            && lhs.locked == rhs.locked && lhs.neighbors.elementsEqual(rhs.neighbors) { $0.id == $1.id }
    }

    var body: some View {
        GeometryReader { area in
            let scale = locked ? 1 : displayScale
            let unavailable = locale.calendarText("壁纸未能加载", "Unable to load wallpaper")
            if let request = page.previewRequest(size: area.size, scale: scale) {
                let nearby = neighbors.compactMap { $0.previewRequest(size: area.size, scale: scale) }
                ArtworkImageView(request, neighbors: nearby, isActive: isActive, failureMessage: unavailable) { bitmap in
                    ArtworkWallpaperCanvas(page: page, image: bitmap?.image, showsQuote: layout == .original)
                }
            } else {
                SunTzuStatusView(.error, message: unavailable)
            }
        }
        .aspectRatio(Self.screenAspectRatio, contentMode: .fit)
        .sunTzuWallpaperFrame()
    }
}

struct CatalogDetailOverlay: View {
    let item: CatalogItem
    let close: () -> Void
    @Environment(\.sunTzuTheme) private var theme

    var body: some View {
        ZStack {
            theme.colors.paper.ignoresSafeArea()
                .onTapGesture(perform: close)
            ReadingDetail(item: item, close: close)
                .frame(maxWidth: theme.metrics.maxCardWidth)
                .padding(theme.metrics.margin)
        }
        .accessibilityAddTraits(.isModal)
    }
}

/// Observe the window's public hinge signal; ordinary phones never opt into the spread.
@available(iOS 27.1, *)
struct DuoHingeObserver: UIViewRepresentable {
    var update: (Bool) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.addInteraction(UIHingeInteraction { _, change in
            let status = change.hinge?.status
            let isOpen = status == .fullyOpen || status == .partiallyOpen
            DispatchQueue.main.async { update(isOpen) }
        })
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
