import StoreKit
import SwiftUI
import Accessibility
import SunTzuDailyCore
import UIKit

extension EnvironmentValues {
    @Entry var dailyReminderOffer: Binding<Bool> = .constant(false)
}

struct RootTabView: View {
    var reportsTab = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.requestReview) private var requestReview
    @State private var selection: SunTzuTab = .today
    @State private var pressedTab: SunTzuTab?
    @State private var showsYearbook = false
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
    @State private var showsReminderOffer = false
    @State private var todayPaywallSource: SunTzuEntry = .today
    @State private var pendingTodayDate: Date?
    @State private var pendingSaveItem: CatalogItem?
    @State private var todayReviewSignal = 0
    @State private var comicReviewSignal = 0
    @State private var unlockToast: String?
    @State private var unlockToastRevision = 0
    @EnvironmentObject private var settings: AppSettingsLibrary

    private var canBrowseAllTodayCards: Bool {
        return settings.hasFullAccess
    }

    // The reader handles both the comic library and links inside reading details.
    private var comicPaywallSource: SunTzuEntry {
        switch selection {
        case .today: .todayComic
        case .playbook: showsYearbook ? .yearbookComic : .playbookComic
        case .settings: .favoritesComic
        default: .comicLibrary
        }
    }

    private var tabScreen: String {
        if selection == .library { return "comics" }
        if selection == .playbook && showsYearbook { return "yearbook" }
        return selection.rawValue
    }

    var body: some View {
        Group {
            GeometryReader { geometry in
                if hingeIsOpen {
                    duoNavigation(size: geometry.size)
                } else {
                    adaptiveTabs
                }
            }
            .background {
                if #available(iOS 27.1, *) {
                    DuoHingeObserver { hingeIsOpen = $0 }
                        .allowsHitTesting(false)
                }
            }
        }
        .environment(\.dailyReminderOffer, $showsReminderOffer)
        .alert(settings.text("开启每日一策提醒？", "Get a daily strategy reminder?"),
               isPresented: $showsReminderOffer) {
            Button(settings.text("开启提醒", "Enable Reminders")) {
                let time = ReadingProgressStore.reminderTime()
                Task {
                    _ = await DailyReminderManager.shared.enableReminder(
                        hour: time.hour, minute: time.minute, languageCode: settings.languageCode
                    )
                }
            }
            Button(settings.text("暂不开启", "Not Now"), role: .cancel) {}
        } message: {
            let time = ReadingProgressStore.reminderTime()
            let clock = String(format: "%02d:%02d", time.hour, time.minute)
            Text(settings.text("每天 \(clock) 收到一则兵法金句，轻点通知直达今日卡片。可在设置中调整时间。",
                               "Get a quote at \(clock) every day. Tap the notification to open today’s card. You can change the time in Settings."))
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
        .calendarScreen(tabScreen, visible: reportsTab)
        .onChange(of: selection) { _, tab in
            if tab != .playbook { showsYearbook = false }
        }
        .onOpenURL(perform: openRoute)
        .onReceive(NotificationCenter.default.publisher(for: .sunTzuOpenRouteURL)) { note in
            if let url = note.object as? URL { openRoute(url) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sunTzuFullAccessUnlocked)) { _ in
            unlockToast = settings.text("全本兵法已启封 · 366 策与 49 篇漫画永久归你所有",
                                        "Full Access Unlocked · All 366 strategies & 49 comics are yours forever")
            unlockToastRevision += 1
        }
        .overlay(alignment: .top) {
            if let unlockToast {
                SunTzuToast(unlockToast)
                    .padding(.horizontal, theme.metrics.padding)
                    .padding(.top, theme.metrics.padding)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .task(id: unlockToastRevision) {
            guard unlockToast != nil else { return }
            do { try await Task.sleep(for: .seconds(3.2)) } catch { return }
            withAnimation(theme.reduceMotion ? nil : .easeOut(duration: theme.motion.fadeDuration)) { unlockToast = nil }
        }
        .task(id: comicReviewSignal) {
            guard comicReviewSignal > 0, scenePhase == .active else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, scenePhase == .active, !showsReminderOffer else { return }
            if CalendarReviewPolicy.claimDelightRequest() {
                requestReview()
            }
        }
        .comicReader(
            hasFullAccess: { [settings] in settings.hasFullAccess },
            onChapterCompleted: { _ in
                CalendarReviewPolicy.markPostPurchaseExperienceCompleted()
                CalendarReviewPolicy.markDelightMoment()
                comicReviewSignal += 1
            }
        ) {
            NavigationStack { LifetimePaywallView(entry: comicPaywallSource) }
        }
        .fullScreenCover(isPresented: $showsTodayPaywall, onDismiss: finishTodayPaywall) {
            NavigationStack { todayPaywall }
        }
        .environmentObject(settings)
        .environment(\.locale, Locale(identifier: settings.languageCode))
        .preferredColorScheme(theme.navigation.scheme)
    }

    private var adaptiveTabs: some View {
        let sidebar = horizontalSizeClass == .regular
        let layout = sidebar
            ? AnyLayout(HStackLayout(spacing: theme.metrics.gap))
            : AnyLayout(VStackLayout(spacing: theme.metrics.small))
        // Keep the presenting pages alive when rotation moves the tab bar.
        return layout {
            if sidebar { capsuleTabs }
            tabPages(expandsPreview: sidebar)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !sidebar {
                SunTzuTabBar(selection: $selection, pressedTab: $pressedTab)
                    .padding(.horizontal, theme.metrics.margin)
                    .padding(.bottom, theme.metrics.small)
            }
        }
        .padding(.leading, sidebar ? theme.metrics.inset : 0)
        .background(theme.colors.paper.ignoresSafeArea())
    }

    private var capsuleTabs: some View {
        ScrollView {
            SunTzuTabBar(selection: $selection, vertical: true, pressedTab: $pressedTab)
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
            tabPages(expandsPreview: size.height > size.width)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(theme.colors.paper.ignoresSafeArea())
        .accessibilityHidden(duoDetailItem != nil)
        .allowsHitTesting(duoDetailItem == nil)
        .overlay {
            if let item = duoDetailItem {
                CatalogDetailOverlay(
                    item: item,
                    saved: savedCards,
                    onSaveLimit: requestSaveLimitPaywall,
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

    // Keep the same five tab identities in both the bottom-bar and sidebar layouts.
    // Mount each expensive subtree on its first selection, then let TabView manage visibility.
    private func tabPages(expandsPreview: Bool) -> some View {
        let motion = theme.motion
        let reduceMotion = theme.reduceMotion
        let recess = !reduceMotion && pressedTab != nil && pressedTab != selection
        let depthAnimation = recess ? Animation.easeOut(duration: motion.keyDownDuration)
                                    : .smooth(duration: motion.tabReturnDuration)
        return TabView(selection: $selection) {
            todayPage()
                .tag(SunTzuTab.today).toolbar(.hidden, for: .tabBar)
            LazyTabPage(active: selection == .library) { ComicShelf() }
                .tag(SunTzuTab.library).toolbar(.hidden, for: .tabBar)
            LazyTabPage(active: selection == .playbook) {
                PlaybookView(showsYearbook: $showsYearbook, isActive: selection == .playbook,
                             savedCards: savedCards, todayAccess: todayAccess, onSaveLimit: requestSaveLimitPaywall,
                             duoDetail: hingeIsOpen ? $duoDetailItem : nil)
            }
            .tag(SunTzuTab.playbook).toolbar(.hidden, for: .tabBar)
            LazyTabPage(active: selection == .wallpaper) {
                WallpaperWorkshopView(position: $wallpaperPosition,
                                      duoLayout: hingeIsOpen ? $duoWallpaperLayout : nil,
                                      isActive: selection == .wallpaper, expandsPreview: expandsPreview)
            }
            .tag(SunTzuTab.wallpaper).toolbar(.hidden, for: .tabBar)
            LazyTabPage(active: selection == .settings) { settingsPage }
                .tag(SunTzuTab.settings).toolbar(.hidden, for: .tabBar)
        }
        // Only transform the viewport. Never animate a child's navigation or scroll state.
        .animation(reduceMotion ? nil : depthAnimation) { page in
            page.scaleEffect(recess ? motion.tabPressedScale : 1)
                .opacity(recess ? motion.tabPressedOpacity : 1)
        }
        .keyframeAnimator(initialValue: 0.0, trigger: selection) { page, phase in
            page.opacity(reduceMotion ? 1 : 1 - phase * (1 - motion.tabEntryOpacity))
        } keyframes: { _ in
            MoveKeyframe(1.0)
            LinearKeyframe(0.0, duration: motion.tabReturnDuration, timingCurve: .easeOut)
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
                  onSaveLimit: requestSaveLimitPaywall,
                  reviewTriggerSignal: todayReviewSignal)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.paper.ignoresSafeArea())
    }

    private var todayPaywall: some View {
        LifetimePaywallView(entry: todayPaywallSource)
    }

    private func requestSaveLimitPaywall(for item: CatalogItem) {
        if !showsTodayPaywall { todayPaywallSource = .favoritesLimit }
        pendingSaveItem = item
        showsTodayPaywall = true
    }

    private func requestTodayPaywall(for date: Date, source: SunTzuEntry) {
        if !showsTodayPaywall { todayPaywallSource = source }
        pendingTodayDate = date
        showsTodayPaywall = true
    }

    private func finishTodayPaywall() {
        let destination = pendingTodayDate
        let saveItem = pendingSaveItem
        pendingTodayDate = nil
        pendingSaveItem = nil
        if settings.hasFullAccess {
            if let destination {
                showTodayDate(destination)
            }
            if let saveItem {
                savedCards.wrappedValue.set(true, id: saveItem.page.id, year: saveItem.date.year)
            }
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

private struct LazyTabPage<Content: View>: View {
    let active: Bool
    @ViewBuilder let content: () -> Content
    @State private var visited = false

    var body: some View {
        if active || visited {
            content().onAppear { visited = true }
        } else {
            Color.clear
        }
    }
}

struct CatalogItem: Identifiable, Sendable {
    let date: CalendarDate
    let page: ArtworkPage
    var id: String { "\(date.year)-\(date.month)-\(date.day)-\(page.id)" }
}

@MainActor
enum AppCatalog {
    private static var lastYear: (year: Int, items: [CatalogItem])?

    private static var wallpaperDeck: (day: CalendarDate, pages: [ArtworkPage])?

    static var wallpaperPages: [ArtworkPage] {
        let pages = DailyArtworkCatalog.pages
        guard let day = try? CalendarDate.localDate() else { return pages }
        if let wallpaperDeck, wallpaperDeck.day == day { return wallpaperDeck.pages }
        guard let start = pages.firstIndex(where: { $0.month == day.month && $0.day == day.day }) else { return pages }
        let ordered = Array(pages[start...] + pages[..<start])
        wallpaperDeck = (day, ordered)
        return ordered
    }

    static func items(year: Int) -> [CatalogItem] {
        if let lastYear, lastYear.year == year { return lastYear.items }
        let items = DailyArtworkCatalog.pages.compactMap { page -> CatalogItem? in
            guard let date = try? CalendarDate(year: year, month: page.month, day: page.day) else { return nil }
            return CatalogItem(date: date, page: page)
        }
        lastYear = (year, items)
        return items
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

private struct PlaybookView: View {
    @Environment(\.dailyReminderOffer) private var reminderOffer
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Binding var showsYearbook: Bool
    let isActive: Bool
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.requestReview) private var requestReview
    private enum Action {
        case chooseYear
        case showMonth(Int)
        case openDetail(CatalogItem)
    }

    let savedCards: Binding<SavedCards>
    let todayAccess: TodayCardAccess
    let onSaveLimit: (CatalogItem) -> Void
    var duoDetail: Binding<CatalogItem?>? = nil
    @EnvironmentObject private var settings: AppSettingsLibrary
    @Environment(\.scenePhase) private var scenePhase
    @State private var currentDate = try! CalendarDate.localDate()
    @State private var selectedYear: Int?
    @State private var selectedMonth: Int?
    @State private var selectedItem: CatalogItem?
    @State private var showsYearPicker = false
    @State private var showsFavorites = false
    @State private var showsPaywall = false
    @State private var pendingAction: Action?
    @State private var reviewTrigger = 0
    @State private var readCardIDs: Set<String> = []

    private var year: Int { (settings.hasFullAccess ? selectedYear : nil) ?? currentDate.year }
    private var month: Int { (settings.hasFullAccess ? selectedMonth : nil) ?? currentDate.month }

    var body: some View {
        GeometryReader { viewport in
            page(viewport: viewport.size)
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
        .onReceive(NotificationCenter.default.publisher(for: .sunTzuReadingProgressDidChange)) { _ in
            readCardIDs = ReadingProgressStore.readCardIDs()
        }
        .onAppear {
            readCardIDs = ReadingProgressStore.readCardIDs()
        }
        .task(id: reviewTrigger) {
            guard reviewTrigger > 0,
                  selectedItem == nil,
                  !showsFavorites,
                  !showsPaywall else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, selectedItem == nil, !showsFavorites, !showsPaywall, !reminderOffer.wrappedValue else { return }
            if CalendarReviewPolicy.claimIfEligible() {
                requestReview()
            }
        }
    }

    private func sectionButton(_ yearbook: Bool) -> some View {
        let active = yearbook == showsYearbook
        let name = yearbook ? locale.calendarText("年度册", "Yearbook") : SunTzuTab.playbook.title(locale)
        return Button {
            guard !active else { return }
            showsYearbook = yearbook
            CalendarEvent.playbookSection.log(["section": yearbook ? "yearbook" : "playbook"])
        } label: {
            Text(name)
                .font(theme.type.heading)
                .foregroundStyle(active ? theme.colors.ink : theme.colors.secondary)
                .frame(minHeight: theme.metrics.hit)
                .overlay(alignment: .bottom) {
                    if active {
                        Capsule().fill(theme.colors.premium).frame(width: 36, height: 3)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? [.isSelected, .isHeader] : .isHeader)
        .accessibilityIdentifier(yearbook ? "playbook.yearbook" : "playbook.home")
    }

    private func page(viewport: CGSize) -> some View {
        let favoritesLayout = ArtworkCardLayout(viewport: viewport, regular: horizontalSizeClass == .regular,
                                                theme: theme, landscapeColumns: duoDetail == nil ? 4 : 3)
        return ZStack {
            theme.colors.paper.ignoresSafeArea()
            VStack(spacing: theme.metrics.gap) {
                ZStack {
                    HStack(spacing: theme.metrics.margin * 2) {
                        sectionButton(false)
                        sectionButton(true)
                    }
                    HStack {
                        Spacer()
                        Button { showsFavorites = true } label: {
                            Image(systemName: savedCards.wrappedValue.entries.isEmpty ? theme.icons.favorite : theme.icons.saved)
                                .font(theme.type.symbol(size: 18, weight: .medium))
                                .foregroundStyle(savedCards.wrappedValue.entries.isEmpty ? theme.colors.ink : theme.colors.premium)
                                .frame(width: theme.metrics.hit, height: theme.metrics.hit)
                        }
                        .buttonStyle(SunTzuKeyStyle())
                        .accessibilityLabel(settings.favoritesTitle)
                        .accessibilityIdentifier("playbook.favorites")
                    }
                }
                .padding(.horizontal, theme.metrics.gutter)
                .padding(.top, theme.metrics.fine)
                if showsYearbook {
                    yearbook(viewport: viewport)
                } else {
                    StrategySearchView(year: year, isActive: isActive, savedCards: savedCards,
                                       todayAccess: todayAccess, readIDs: readCardIDs,
                                       onReviewOpportunity: { reviewTrigger += 1 })
                }
            }
            if let selectedItem {
                CatalogDetailOverlay(item: selectedItem, saved: savedCards, onSaveLimit: onSaveLimit,
                                     onShared: { reviewTrigger += 1 }) {
                    self.selectedItem = nil
                    reviewTrigger += 1
                }
                    .calendarScreen("yearbook_reading_detail")
                    .transition(.opacity).zIndex(4)
            }
        }
        .sheet(isPresented: $showsFavorites, onDismiss: { reviewTrigger += 1 }) {
            NavigationStack {
                FavoritesView(saved: savedCards, access: todayAccess, cardLayout: favoritesLayout,
                              onClose: { showsFavorites = false })
                    .calendarScreen("favorites")
            }
            .environment(\.locale, Locale(identifier: settings.languageCode))
        }
        .animation(theme.reduceMotion ? nil : .easeInOut(duration: theme.motion.snapDuration), value: selectedItem?.id)
    }

    private func yearbook(viewport: CGSize) -> some View {
        let layout = ArtworkCardLayout(viewport: viewport, regular: horizontalSizeClass == .regular, theme: theme)
        let items = AppCatalog.items(year: year)
        return VStack(spacing: theme.metrics.gap) {
            picker
            yearbookProgressStrip(items)
            YearbookMonthGrid(layout: layout, items: items.filter { $0.date.month == month },
                              readCardIDs: readCardIDs, isDetailUnlocked: isDetailUnlocked) { item in
                request(.openDetail(item))
            }
            .padding(.top, -theme.metrics.gap)
            .id("\(year)-\(month)")
        }
    }

    private func yearbookProgressStrip(_ items: [CatalogItem]) -> some View {
        let readCount = items.filter { readCardIDs.contains($0.page.id) }.count
        let streak = ReadingProgressStore.currentStreak()
        return HStack(spacing: theme.metrics.gap) {
            Text(locale.calendarText("已研读 \(readCount)/\(items.count) 策", "\(readCount)/\(items.count) strategies read"))
                .font(theme.type.caption)
                .foregroundStyle(theme.colors.secondary)
            if streak > 0 {
                Text("·")
                    .font(theme.type.caption)
                    .foregroundStyle(theme.colors.secondary.opacity(0.6))
                    .accessibilityHidden(true)
                Text(locale.calendarText("连续 \(streak) 天", "\(streak)-day streak"))
                    .font(theme.type.caption)
                    .foregroundStyle(theme.colors.accent)
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .padding(.horizontal, theme.metrics.padding)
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
            Spacer(minLength: 0)
            monthStep(-1)
            Menu {
                ForEach(1...12, id: \.self) { value in
                    Button { request(.showMonth(value)) } label: {
                        if value == month {
                            Label(locale.calendarMonth(value), systemImage: theme.icons.check)
                        } else {
                            Text(locale.calendarMonth(value))
                        }
                    }
                }
            } label: {
                Text(locale.calendarMonth(month))
                    .font(theme.type.subtitle)
                    .foregroundStyle(theme.colors.ink)
                    .frame(minWidth: theme.metrics.hit, minHeight: theme.metrics.hit)
            }
            .accessibilityIdentifier("yearbook.month")
            monthStep(1)
        }
        .padding(.horizontal, theme.metrics.gutter)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func monthStep(_ delta: Int) -> some View {
        Button { request(.showMonth((month - 1 + delta + 12) % 12 + 1)) } label: {
            Image(systemName: delta < 0 ? theme.icons.back : theme.icons.more)
        }
        .buttonStyle(SunTzuKeyStyle())
        .accessibilityLabel(delta < 0 ? settings.text("上个月", "Previous month") : settings.text("下个月", "Next month"))
        .accessibilityIdentifier(delta < 0 ? "yearbook.previous" : "yearbook.next")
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

    private func isDetailUnlocked(_ item: CatalogItem) -> Bool {
        if settings.hasFullAccess { return true }
        if savedCards.wrappedValue.contains(item.page.id) { return true }
        if let foundationDate = item.date.foundationDate,
           todayAccess.allows(foundationDate, hasFullAccess: false) {
            return true
        }
        return item.date.year == currentDate.year && item.date.month == currentDate.month && item.date.day <= 2
    }

    private func request(_ action: Action) {
        refreshCurrentDate()
        switch action {
        case .showMonth(let value) where value == month:
            return
        case .openDetail(let item) where isDetailUnlocked(item):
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
            if let item = duoDetail?.wrappedValue ?? selectedItem, !isDetailUnlocked(item) {
                duoDetail?.wrappedValue = nil
                selectedItem = nil
            }
        }
    }
}

private struct YearbookMonthGrid: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    let layout: ArtworkCardLayout
    let items: [CatalogItem]
    let readCardIDs: Set<String>
    let isDetailUnlocked: (CatalogItem) -> Bool
    let openDetail: (CatalogItem) -> Void

    var body: some View {
        let m = theme.metrics
        let columns = Array(repeating: GridItem(.flexible(), spacing: m.gap, alignment: .top),
                            count: layout.columnCount)
        return ScrollView {
            LazyVGrid(columns: columns, spacing: m.inset) {
                ForEach(items) { item in
                    card(item)
                }
            }
            .padding(m.inset)
        }
    }

    private func card(_ item: CatalogItem) -> some View {
        let m = theme.metrics
        let unlocked = isDetailUnlocked(item)
        return Button { openDetail(item) } label: {
            VStack(spacing: m.fine) {
                yearbookFace(item, unlocked: unlocked)
                HStack(spacing: m.fine) {
                    if unlocked && readCardIDs.contains(item.page.id) {
                        Image(systemName: theme.icons.check)
                            .foregroundStyle(theme.colors.accent)
                            .accessibilityLabel(locale.calendarText("已读", "Read"))
                    }
                    Text(item.page.strategy.localizedTitle(locale))
                        .foregroundStyle(theme.colors.ink)
                        .lineLimit(locale.calendarIsChinese ? 1 : 2, reservesSpace: true)
                        .minimumScaleFactor(0.85)
                }
                .font(theme.type.caption)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SunTzuKeyStyle(.content))
        .accessibilityHint(unlocked ? "" : locale.calendarText("打开解锁选项", "Opens unlock options"))
        .accessibilityIdentifier("yearbook.card." + item.page.id)
    }

    private func yearbookFace(_ item: CatalogItem, unlocked: Bool) -> some View {
        let radius = theme.metrics.keyRadius
        let image = CatalogCard(item: item, locked: !unlocked, next: nil, nextLocked: false)
            .aspectRatio(layout.faceRatio, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .accessibilityHidden(!unlocked)
        return Group {
            if unlocked { image } else { image.modifier(SunTzuLockedPreview(cornerRadius: radius)) }
        }
        .shadow(color: theme.colors.contact, radius: theme.controls.blur, y: theme.controls.lift)
    }
}

struct ArtworkCardGrid: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary
    let items: [CatalogItem]
    let layout: ArtworkCardLayout
    let identifier: String
    var readIDs: Set<String> = []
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
                face.overlay(alignment: .topTrailing) {
                    if readIDs.contains(item.page.id) {
                        Text(settings.text("已读", "Read"))
                            .font(theme.type.label)
                            .foregroundStyle(theme.colors.onPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(theme.colors.accent.opacity(0.86), in: Capsule())
                            .padding(theme.metrics.small)
                    }
                }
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
    @State private var exportTask: Task<Void, Never>?
    @State private var exportError: String?
    @State private var shareRequest: ShareRequest?
    @State private var reviewTrigger = 0
    @AppStorage(ReadingProgressStore.freeWallpaperGiftUsedKey) private var freeGiftUsed = false
    private var hasFreeGift: Bool { !freeGiftUsed }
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
                VStack(spacing: theme.metrics.tight) {
                    let currentUnlocked = isPreviewUnlocked(at: position)
                    let canUseFreeGiftNow = !settings.hasFullAccess && hasFreeGift && currentUnlocked
                    let exportLabel: String = if canUseFreeGiftNow {
                        locale.calendarText("免费导出首张高清壁纸", "Export Your 1 Free HD Wallpaper")
                    } else if !settings.hasFullAccess && !currentUnlocked {
                        locale.calendarText("解锁并导出高清壁纸", "Unlock & Export HD Wallpaper")
                    } else {
                        locale.calendarText("导出高清壁纸", "Export HD Wallpaper")
                    }
                    Button(action: exportWallpaper) {
                        Group {
                            if exportTask != nil {
                                SunTzuProgress().accessibilityLabel(locale.calendarText("正在生成高清壁纸", "Generating HD wallpaper"))
                            } else {
                                Text(exportLabel)
                                    .font(theme.type.subtitle)
                            }
                        }
                        .foregroundStyle(theme.colors.accent)
                        .frame(maxWidth: .infinity, minHeight: theme.metrics.tabHeight)
                    }
                    .buttonStyle(SunTzuKeyStyle())
                    .accessibilityIdentifier("wallpaper.export")
                    if canUseFreeGiftNow {
                        Text(locale.calendarText("见面礼：免费体验导出 1 张高清壁纸，设成锁屏感受质感",
                                                 "Complimentary gift: export 1 HD wallpaper free to try on your Lock Screen"))
                            .font(theme.type.label)
                            .foregroundStyle(theme.colors.secondary)
                            .multilineTextAlignment(.center)
                    } else if !settings.hasFullAccess && hasFreeGift && !currentUnlocked {
                        Text(locale.calendarText("滑回免费预览卡片可免费导出 1 张，或直接永久解锁全部 366 张",
                                                 "Swipe back to a free preview to use your 1 free export, or unlock all 366"))
                            .font(theme.type.label)
                            .foregroundStyle(theme.colors.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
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
                  exportTask == nil else { return }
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
                CalendarReviewPolicy.markPostPurchaseExperienceCompleted()
                CalendarReviewPolicy.markDelightMoment()
                reviewTrigger += 1
            } onCompleted: { _ in
                // Only a successful system activity uses the gift, including Save to Photos.
                guard request.usesFreeWallpaperGift, let layout = request.layout,
                      !settings.hasFullAccess, ReadingProgressStore.hasFreeWallpaperGift() else { return }
                ReadingProgressStore.consumeFreeWallpaperGift()
                CalendarEvent.wallpaperFreeGiftUsed.log(["layout": layout.analyticsName])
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
        guard exportTask == nil, shareRequest == nil else {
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
        } else if hasFreeGift && isPreviewUnlocked(at: position) {
            performExport(item, layout: exportLayout, usesGift: true)
        } else {
            requestPaywall(.export(item, exportLayout))
        }
    }

    private func performExport(_ page: ArtworkPage, layout exportLayout: WallpaperLayout, usesGift: Bool = false) {
        guard exportTask == nil else { return }
        exportError = nil
        exportTask = Task { @MainActor in
            defer { exportTask = nil }
            do {
                let url = try await WallpaperExporter.export(page: page, layout: exportLayout, locale: locale, theme: theme)
                guard !Task.isCancelled else { return }
                CalendarEvent.exportReady.log(["layout": exportLayout.analyticsName])
                shareRequest = ShareRequest(activityItems: [url], layout: exportLayout, usesFreeWallpaperGift: usesGift)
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
                let step = width + theme.metrics.rowGap
                let center = proxy.size.width / 2
                let motion = theme.motion
                let still = reduceMotion
                trackScrollActivity(
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: theme.metrics.rowGap) {
                            ForEach(scrollPositions, id: \.self) { target in
                                trackAlignment(
                                    carouselCard(at: target, relativeIndex: target - position)
                                        .frame(width: width, height: height)
                                        .sunTzuWallpaperShadow()
                                        .visualEffect { card, geometry in
                                            // Only transform the rendered card. The scroll targets and
                                            // preview image requests retain their original dimensions.
                                            let x = geometry.frame(in: .named("wallpaper-scroll")).midX
                                            let distance = still ? 0 : min(1, max(-1, (x - center) / step))
                                            let depth = distance * distance * (3 - 2 * abs(distance))
                                            let scale = 1 - (1 - motion.backingScale) * depth
                                            return card
                                                .scaleEffect(scale)
                                                .rotation3DEffect(.degrees(Double(distance) * motion.swipeRotation),
                                                                  axis: (x: 0, y: 1, z: 0), perspective: 0.35)
                                                .offset(x: -distance * width * (1 - scale) / 2)
                                                .brightness(-0.045 * depth)
                                        },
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
                .sensoryFeedback(.selection, trigger: selectedIndex) { _, _ in
                    isActive && userScrollPending && isPreviewUnlocked(at: position)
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
                .buttonStyle(SunTzuKeyStyle(.interlocking, selected: candidate == layout))
            }
        }
        .padding(.horizontal, theme.metrics.padding)
        .frame(maxWidth: theme.metrics.maxCardWidth)
        .sensoryFeedback(.selection, trigger: layout)
    }
}

enum WallpaperLayout: String, CaseIterable, Identifiable {
    case original, artworkOnly
    var analyticsName: String { self == .original ? "original" : "artwork_only" }
    var id: String { rawValue }
    func title(locale: Locale) -> String { self == .original ? locale.calendarText("原稿排版", "Original Layout") : locale.calendarText("仅插画", "Artwork Only") }
}

private struct WallpaperPreview: View, Equatable {
    @Environment(\.sunTzuTheme) private var theme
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
                    ArtworkWallpaperCanvas(page: page, image: bitmap?.image, showsQuote: layout == .original,
                                           inscriptionTransition: theme.reduceMotion ? .identity :
                                            .opacity.combined(with: .offset(y: theme.metrics.gap)))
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
    var saved: Binding<SavedCards>? = nil
    var onSaveLimit: ((CatalogItem) -> Void)? = nil
    var onShared: (() -> Void)? = nil
    var freezePullOnClose = false
    let close: () -> Void
    @Environment(\.sunTzuTheme) private var theme

    var body: some View {
        ZStack {
            theme.colors.paper.ignoresSafeArea()
                .onTapGesture(perform: close)
            ReadingDetail(item: item, saved: saved, onSaveLimit: onSaveLimit, onShared: onShared,
                          onPullClose: freezePullOnClose ? close : nil, close: close)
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
