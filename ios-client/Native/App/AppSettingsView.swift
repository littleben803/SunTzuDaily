import SunTzuDailyCore
import Combine
import SwiftUI
import WebKit
import WidgetKit
import StoreKit
import UIKit

@MainActor
final class AppSettingsLibrary: ObservableObject {
    fileprivate let legalPages = LocalLegalPageCache()
    private static let fullAccessProductID = "com.ideaboxapps.suntzudaily.fullaccess"

    @Published private(set) var fullAccessProduct: Product?
    @Published private(set) var isFullAccessProductUnavailable = false
    @Published private(set) var isStoreOperationInProgress = false
    @Published private(set) var isRestoringFullAccess = false
    @Published private(set) var verifiedFullAccess: Bool?
    private var isLoadingFullAccessProduct = false
    private var transactionListener: Task<Void, Never>?
    private var entitlementRefresh: Task<Bool, Never>?
    private var restoreRequest: Task<Void, Never>?
    private var restoreWaitTimeout: Task<Void, Never>?
    private var restoreWaitID: UUID?
    private var restoreWaiter: CheckedContinuation<FullAccessResult, Never>?

    #if DEBUG
    // The widget shares these overrides until the app starts a new Debug session.
    @Published var debugLanguage: ContentLanguagePreference? {
        didSet { refreshWidgetSettings() }
    }
    @Published var mockIAP = false {
        didSet {
            refreshWidgetSettings()
        }
    }
    @Published var alwaysShowsOnboarding = UserDefaults.standard.bool(forKey: "debug.onboarding.always") {
        didSet { UserDefaults.standard.set(alwaysShowsOnboarding, forKey: "debug.onboarding.always") }
    }
    #endif

    init() {
        refreshWidgetSettings()
    }

    deinit {
        transactionListener?.cancel()
    }

    func startStoreKit() {
        guard transactionListener == nil else { return }
        transactionListener = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard let self else { return }
                _ = await self.processFullAccessTransaction(result)
            }
        }
    }

    @discardableResult
    func refreshFullAccess() async -> Bool {
        // Queue reads so a scan started before a transaction update cannot overwrite a newer result.
        let previous = entitlementRefresh
        let refresh = Task { [weak self] in
            _ = await previous?.value
            guard let self else { return false }
            var ownsFullAccess = false
            for await result in StoreKit.Transaction.currentEntitlements {
                if case .verified(let transaction) = result,
                   Self.isFullAccess(transaction), transaction.revocationDate == nil {
                    ownsFullAccess = true
                    break
                }
            }
            if self.verifiedFullAccess != ownsFullAccess {
                self.verifiedFullAccess = ownsFullAccess
                self.refreshWidgetSettings()
            }
            return ownsFullAccess
        }
        entitlementRefresh = refresh
        return await refresh.value
    }

    func loadFullAccessProduct() async {
        guard fullAccessProduct == nil, !isLoadingFullAccessProduct else { return }
        isLoadingFullAccessProduct = true
        isFullAccessProductUnavailable = false
        defer { isLoadingFullAccessProduct = false }
        do {
            fullAccessProduct = try await Product.products(for: [Self.fullAccessProductID])
                .first { $0.id == Self.fullAccessProductID && $0.type == .nonConsumable }
        } catch is CancellationError {
            return
        } catch {
            isFullAccessProductUnavailable = true
            return
        }
        isFullAccessProductUnavailable = fullAccessProduct == nil
    }

    func purchaseFullAccess(entry: SunTzuEntry) async -> FullAccessResult {
        guard !isRestoringFullAccess else { return .restorePending }
        guard !isStoreOperationInProgress, let fullAccessProduct else { return .cancelled }
        isStoreOperationInProgress = true
        defer { isStoreOperationInProgress = false }
        if await refreshFullAccess() {
            return .unlocked
        }
        PaywallEvent.purchaseStarted.log(source: entry)
        func finish(_ result: FullAccessResult, _ event: PaywallEvent) -> FullAccessResult {
            event.log(source: entry)
            return result
        }
        do {
            switch try await fullAccessProduct.purchase() {
            case .success(let result):
                let unlocked = await processFullAccessTransaction(result)
                if unlocked { CalendarReviewPolicy.markDelightMoment() }
                return unlocked ? finish(.unlocked, .purchaseSucceeded) : finish(.verificationFailed, .verificationFailed)
            case .pending:
                return finish(.pending, .purchasePending)
            case .userCancelled:
                return finish(.cancelled, .purchaseCancelled)
            @unknown default:
                return finish(.purchaseFailed, .purchaseFailed)
            }
        } catch StoreKitError.userCancelled {
            return finish(.cancelled, .purchaseCancelled)
        } catch {
            return finish(.purchaseFailed, .purchaseFailed)
        }
    }

    func restoreFullAccess(entry: SunTzuEntry) async -> FullAccessResult {
        guard !isStoreOperationInProgress else { return .cancelled }
        isStoreOperationInProgress = true
        defer { isStoreOperationInProgress = false }
        let waitID = UUID()
        PaywallEvent.restoreStarted.log(source: entry)
        let outcome: FullAccessResult = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(returning: .cancelled)
                    return
                }
                restoreWaitID = waitID
                restoreWaiter = continuation
                restoreWaitTimeout = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(30)) } catch { return }
                    self?.finishRestoreWait(id: waitID, result: .restorePending)
                }
                // A retry waits on the existing Apple request, including a request whose UI timed out.
                if restoreRequest == nil {
                    isRestoringFullAccess = true
                    restoreRequest = Task {
                        let result = await performRestore()
                        isRestoringFullAccess = false
                        restoreRequest = nil
                        if let id = restoreWaitID {
                            finishRestoreWait(id: id, result: result)
                        }
                    }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.finishRestoreWait(id: waitID, result: .cancelled)
            }
        }
        let event: PaywallEvent = switch outcome {
        case .unlocked: .restoreSucceeded
        case .nothingToRestore: .nothingToRestore
        case .restorePending: .restorePending
        case .cancelled: .restoreCancelled
        default: .restoreFailed
        }
        event.log(source: entry)
        return outcome
    }

    private func finishRestoreWait(id: UUID, result: FullAccessResult) {
        guard restoreWaitID == id else { return }
        let waiter = restoreWaiter
        restoreWaiter = nil
        restoreWaitID = nil
        restoreWaitTimeout?.cancel()
        restoreWaitTimeout = nil
        waiter?.resume(returning: result)
    }

    private func performRestore() async -> FullAccessResult {
        do {
            try await AppStore.sync()
            let unlocked = await refreshFullAccess()
            return unlocked ? .unlocked : .nothingToRestore
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            return .restoreFailed
        }
    }

    private func processFullAccessTransaction(_ result: VerificationResult<StoreKit.Transaction>) async -> Bool {
        guard case .verified(let transaction) = result, Self.isFullAccess(transaction) else { return false }
        let ownsFullAccess = await refreshFullAccess()
        if ownsFullAccess || transaction.revocationDate != nil {
            if ownsFullAccess && transaction.revocationDate == nil {
                CalendarAnalytics.logTransaction(transaction)
            }
            await transaction.finish()
        }
        return ownsFullAccess
    }

    private static func isFullAccess(_ transaction: StoreKit.Transaction) -> Bool {
        transaction.productID == fullAccessProductID && transaction.productType == .nonConsumable
    }

    var languageCode: String {
        #if DEBUG
        if let debugLanguage { return debugLanguage.resolvedLanguage() }
        #endif
        return ContentLanguagePreference.system.resolvedLanguage()
    }

    var hasFullAccess: Bool {
        #if DEBUG
        if mockIAP { return true }
        #endif
        return verifiedFullAccess == true
    }

    var isChinese: Bool { languageCode.lowercased().hasPrefix("zh") }

    func text(_ chinese: String, _ english: String) -> String {
        Locale(identifier: languageCode).calendarText(chinese, english)
    }

    var favoritesTitle: String { text("我的收藏", "My Favorites") }

    // Refresh system language after returning from Settings; ignore legacy saved preferences.
    func reload() {
        refreshWidgetSettings()
        objectWillChange.send()
    }

    private func refreshWidgetSettings() {
        guard let defaults = DesktopWidgetDisplayPreferences.sharedDefaults else { return }
        let language = ContentLanguagePreference.system.resolvedLanguage()
        var needsRefresh = false
        if defaults.string(forKey: DesktopWidgetDisplayPreferences.languageCodeKey) != language {
            defaults.set(language, forKey: DesktopWidgetDisplayPreferences.languageCodeKey)
            needsRefresh = true
        }
        if let verifiedFullAccess, DesktopWidgetDisplayPreferences.syncVerifiedAccess(verifiedFullAccess, in: defaults) {
            needsRefresh = true
        }
        #if DEBUG
        let languageOverride = debugLanguage?.resolvedLanguage()
        if defaults.string(forKey: DesktopWidgetDisplayPreferences.debugLanguageKey) != languageOverride {
            defaults.set(languageOverride, forKey: DesktopWidgetDisplayPreferences.debugLanguageKey)
            WidgetCenter.shared.reloadTimelines(ofKind: DesktopWidgetDisplayPreferences.lockScreenWidgetKind)
            needsRefresh = true
        }
        if defaults.bool(forKey: DesktopWidgetDisplayPreferences.mockFullAccessKey) != mockIAP {
            if mockIAP && !defaults.bool(forKey: DesktopWidgetDisplayPreferences.verifiedFullAccessKey) {
                defaults.set(true, forKey: DesktopWidgetDisplayPreferences.dailyArtworkKey)
            }
            defaults.set(mockIAP, forKey: DesktopWidgetDisplayPreferences.mockFullAccessKey)
            needsRefresh = true
        }
        #endif
        if needsRefresh {
            WidgetCenter.shared.reloadTimelines(ofKind: DesktopWidgetDisplayPreferences.widgetKind)
        }
    }
}

private struct UnlockEmphasis: ViewModifier {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @State private var start = Date()
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled && !theme.reduceMotion && scenePhase == .active {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                // Two gentle breaths per pass. Keep the row's layout and hit area fixed.
                let elapsed = max(0, timeline.date.timeIntervalSince(start))
                let cycle = elapsed.truncatingRemainder(dividingBy: 4.8)
                let pulse = (1 - cos(cycle * 2 * .pi / 2.4)) / 2
                content
                    .overlay {
                        if (0.45...1.95).contains(cycle) {
                            sheen(progress: (cycle - 0.45) / 1.5)
                        }
                    }
                    .shadow(color: theme.colors.premium.opacity(0.23 * pulse), radius: 9, y: 2)
                    .scaleEffect(1 + 0.016 * pulse)
            }
            .onAppear { start = Date() }
        } else {
            content
        }
    }

    private func sheen(progress: CGFloat) -> some View {
        GeometryReader { geometry in
            let size = geometry.size
            let band = min(size.width * 0.34, size.height * 1.7)
            LinearGradient(colors: [.clear, .white.opacity(0.12), .white.opacity(0.32),
                                    .white.opacity(0.12), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: band, height: size.height * 2)
                .rotationEffect(.degrees(20))
                .position(x: (size.width + 2 * band) * progress - band, y: size.height / 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: theme.metrics.keyRadius, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct AppSettingsView: View {
    enum Destination: Hashable { case favorites }

    let savedCards: Binding<SavedCards>
    let todayAccess: TodayCardAccess
    let cardLayout: ArtworkCardLayout

    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview
    #if DEBUG
    @State private var showsThemePreview = false
    @State private var showsOnboardingPreview = false
    #endif

    @EnvironmentObject private var settings: AppSettingsLibrary
    @State private var showsPaywall = false
    @State private var pendingWidgetChange: (() -> Void)?
    @State private var reviewTrigger = 0
    @AppStorage(DesktopWidgetDisplayPreferences.dailyArtworkKey, store: DesktopWidgetDisplayPreferences.sharedDefaults)
    private var usesDailyArtwork = true
    @AppStorage(DesktopWidgetDisplayPreferences.showsDateKey, store: DesktopWidgetDisplayPreferences.sharedDefaults)
    private var showsWidgetDate = true
    @AppStorage(DesktopWidgetDisplayPreferences.showsLunarDateKey, store: DesktopWidgetDisplayPreferences.sharedDefaults)
    private var showsWidgetLunarDate = DesktopWidgetDisplayPreferences.defaultShowsLunarDate
    @AppStorage(DesktopWidgetDisplayPreferences.showsQuoteKey, store: DesktopWidgetDisplayPreferences.sharedDefaults)
    private var showsWidgetQuote = true

    var body: some View {
        VStack(spacing: 0) {
            ScreenTitle(title: settings.text("设置", "Settings"))
            settingsList
        }
        .background(theme.colors.paper)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: Destination.self) { destination in
            switch destination {
            case .favorites:
                FavoritesView(saved: savedCards, access: todayAccess, cardLayout: cardLayout)
                    .calendarScreen("favorites")
            }
        }
        #if DEBUG
        .fullScreenCover(isPresented: $showsThemePreview) {
            ThemeArtworkPreview(theme: theme, close: { showsThemePreview = false })
                .environment(\.locale, Locale(identifier: settings.languageCode))
        }
        .fullScreenCover(isPresented: $showsOnboardingPreview) {
            OnboardingView(onPresented: {}, onFinished: { showsOnboardingPreview = false })
                .interactiveDismissDisabled()
        }
        #endif
        .fullScreenCover(isPresented: $showsPaywall, onDismiss: finishWidgetChange) {
            NavigationStack { paywall }
        }
        .task(id: reviewTrigger) {
            guard reviewTrigger > 0,
                  !showsPaywall,
                  UIDevice.current.userInterfaceIdiom == .phone else { return }
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled, !showsPaywall else { return }
            if CalendarReviewPolicy.claimDelightRequest() {
                requestReview()
            }
        }
        .task(id: settings.languageCode) {
            await Task.yield()
            guard !Task.isCancelled else { return }
            settings.legalPages.prepare(language: settings.languageCode)
        }
        .tint(theme.colors.accent)
    }

    @ViewBuilder
    private var paywall: some View {
        LifetimePaywallView(entry: pendingWidgetChange == nil ? .settings : .widget)
    }

    private var settingsList: some View {
        let margin = theme.controls.shadowMargin
        return List {
            Section {
                Button { showsPaywall = true } label: {
                    Label(settings.hasFullAccess ? settings.text("已永久解锁", "Full Access Unlocked") : settings.text("永久解锁", "Unlock Full Access"),
                          systemImage: settings.hasFullAccess ? theme.icons.unlocked : theme.icons.crown)
                        .font(theme.type.subtitle)
                        .frame(maxWidth: .infinity, minHeight: theme.metrics.tabHeight)
                }
                .buttonStyle(SunTzuKeyStyle(settings.hasFullAccess ? .standard : .primary))
                .modifier(UnlockEmphasis(enabled: !settings.hasFullAccess && !showsPaywall))
                .accessibilityIdentifier("settings.unlock")
                .listRowInsets(EdgeInsets(top: margin, leading: margin, bottom: margin, trailing: margin))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            widgetSettingsSection.sunTzuListRows()

            Section {
                Button {
                    guard let url = URL(string: "https://apps.apple.com/app/id6847990068?action=write-review") else { return }
                    openURL(url) { accepted in
                        if accepted { CalendarEvent.reviewStoreOpenAccepted.log() }
                    }
                } label: {
                    SunTzuListRow(settings.text("去 App Store 评分", "Rate on the App Store"), icon: "star")
                }
                .accessibilityIdentifier("settings.rate")

                NavigationLink(value: Destination.favorites) {
                    SunTzuListRow(settings.favoritesTitle, icon: theme.icons.favorite)
                }
                .accessibilityIdentifier("settings.favorites")

                ForEach(LegalDocument.allCases) { document in
                    NavigationLink {
                        LegalDocumentPage(document: document)
                    } label: {
                        SunTzuListRow(document.title(settings), icon: document.icon(theme.icons))
                    }
                }
                NavigationLink {
                    LegalDocumentPage(document: nil)
                } label: {
                    SunTzuListRow(settings.text("苹果标准许可协议（EULA）", "Apple Standard EULA"), icon: theme.icons.legal)
                }
                SunTzuListRow(settings.text("版本号", "Version"), icon: theme.icons.version, value: version)
                    .accessibilityElement(children: .combine)
            } header: {
                SunTzuListHeader(settings.text("信息", "Info"))
            }.sunTzuListRows()

            #if DEBUG
            Section {
                Button { showsThemePreview = true } label: {
                    SunTzuListRow(settings.text("SwiftUI 状态预览", "SwiftUI State Preview"), icon: theme.icons.gallery)
                }
                .accessibilityIdentifier("debug.themePreview")
                Toggle(isOn: $settings.alwaysShowsOnboarding) {
                    SunTzuListRow(settings.text("始终显示首次引导", "Always Show Onboarding"), icon: theme.icons.intro)
                }
                .accessibilityIdentifier("debug.alwaysShowOnboarding")
                NavigationLink {
                    WidgetPreviewGallery()
                } label: {
                    SunTzuListRow(settings.text("Widget 全类型预览", "All Widget Previews"), icon: theme.icons.widgetGallery)
                }
                .accessibilityIdentifier("debug.widgetPreviews")
                languagePicker
                Button { showsOnboardingPreview = true } label: {
                    SunTzuListRow(settings.text("预览引导页", "Preview Onboarding"), icon: theme.icons.intro)
                }
                .accessibilityIdentifier("debug.onboardingPreview")
                Toggle(isOn: $settings.mockIAP) {
                    SunTzuListRow(settings.text("模拟 IAP 已支付", "Mock IAP Purchase"), icon: theme.icons.purchase)
                }
                .accessibilityIdentifier("debug.mockPurchase")
                Button { requestReview() } label: {
                    SunTzuListRow(settings.text("测试系统评分弹窗", "Trigger System Review Prompt"), icon: "star.bubble")
                }
            } header: {
                SunTzuListHeader(settings.text("调试", "Debug"))
            }.sunTzuListRows()
            #endif
        }
        .sunTzuList()
        .contentMargins(.top, 0, for: .scrollContent)
    }

    #if DEBUG
    private var currentLanguageName: String {
        switch settings.languageCode {
        case "zh-Hans": "简体中文"
        case "zh-Hant": "繁體中文"
        default: "English"
        }
    }

    private var languagePicker: some View {
        let title = settings.text("语言", "Language")
        let resolvedPreference: ContentLanguagePreference = switch settings.languageCode {
        case "zh-Hans": .chinese
        case "zh-Hant": .traditionalChinese
        default: .english
        }
        let language = Binding<ContentLanguagePreference>(
            get: { settings.debugLanguage ?? resolvedPreference },
            set: { settings.debugLanguage = $0 }
        )
        return HStack {
            SunTzuListRow(title, icon: theme.icons.language)
            Spacer()
            Menu {
                Picker(title, selection: language) {
                    Label("简体中文", systemImage: theme.icons.chinese)
                        .font(theme.type.font(.text, face: .chinese)).tag(ContentLanguagePreference.chinese)
                    Label("繁體中文", systemImage: theme.icons.chinese)
                        .font(theme.type.font(.text, face: .chinese)).tag(ContentLanguagePreference.traditionalChinese)
                    Label("English", systemImage: theme.icons.english)
                        .font(theme.type.font(.text, face: .english)).tag(ContentLanguagePreference.english)
                }
            } label: {
                Label(currentLanguageName, systemImage: theme.icons.close)
                    .font(theme.type.action)
                    .foregroundStyle(theme.controls.standard.foreground ?? theme.colors.ink)
                    .padding(.horizontal, theme.metrics.gap)
                    .frame(minWidth: theme.metrics.hit, minHeight: theme.metrics.hit)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Keep the raised surface outside the menu's clipped dismissal animation.
            .background {
                let k = theme.controls
                let shade = theme.highContrast ? k.contrastShade : k.shade.opacity(k.shadowOpacity)
                RoundedRectangle(cornerRadius: theme.metrics.keyRadius, style: .continuous)
                    .fill(k.standard.background ?? theme.colors.paper)
                    .shadow(color: theme.flat ? .clear : theme.colors.highlight.opacity(k.lightOpacity),
                            radius: k.blur, x: -k.lift, y: -k.lift)
                    .shadow(color: theme.flat ? .clear : shade, radius: k.blur, x: k.lift, y: k.lift)
            }
            .accessibilityLabel(title)
            .accessibilityValue(currentLanguageName)
            .accessibilityIdentifier("debug.language")
        }
    }
    #endif

    private var version: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(version) (\(build))"
    }

    private var widgetSettingsSection: some View {
        Section {
            widgetDisplayToggles
            widgetGuideLink(.homeScreen(locale: Locale(identifier: settings.languageCode), icons: theme.icons))
            widgetGuideLink(.lockScreen(locale: Locale(identifier: settings.languageCode), icons: theme.icons))
        } header: {
            SunTzuListHeader(settings.text("桌面小组件", "Home Screen Widgets"))
        } footer: {
            SunTzuNote(settings.hasFullAccess
                ? settings.text("自由定制桌面小组件每日插画、日期、农历与金句展示。",
                                "Customize daily artwork, date, and quote display on your Home Screen widgets.")
                : settings.text("免费版小组件使用固定插画。永久解锁后，桌面小组件每日自动换新插画，并自由搭配农历与金句。",
                                "Free widgets show a fixed illustration. Unlock for life for fresh daily artwork and full display customization."))
        }
    }

    private var widgetDisplaySettings: some View {
        List {
            Section {
                widgetDisplayToggles.sunTzuListRows()
            } header: {
                SunTzuListHeader(settings.text("桌面小组件", "Home Screen Widgets"))
            } footer: {
                SunTzuNote(settings.text("选择桌面小组件中要显示的内容。", "Choose what your Home Screen widgets show."))
            }
        }
        .sunTzuList()
        .sunTzuInlineNavigation(title: settings.text("显示设置", "Display Settings"))
        .toolbar(.visible, for: .navigationBar)
    }

    private func widgetGuideLink(_ guide: WidgetSetupGuide) -> some View {
        NavigationLink {
            WidgetSetupGuideView(guide: guide)
                .calendarScreen("widget_guide")
        } label: {
            SunTzuListRow(settings.text(guide.title, guide.englishTitle), icon: guide.icon)
        }
    }

    @ViewBuilder
    private var widgetDisplayToggles: some View {
        widgetDisplayToggle("每日换插画", "Daily Artwork", preference: "daily_artwork", isOn: $usesDailyArtwork, freeValue: false)
        widgetDisplayToggle("显示日期", "Show Date", preference: "date", isOn: $showsWidgetDate, freeValue: true)
        if settings.isChinese {
            widgetDisplayToggle("显示农历", "Show Lunar Date", preference: "lunar_date", isOn: $showsWidgetLunarDate, freeValue: false)
        }
        widgetDisplayToggle("显示每日金句", "Show Daily Quote", preference: "daily_quote", isOn: $showsWidgetQuote, freeValue: true)
    }

    private var canCustomizeWidgets: Bool {
        settings.hasFullAccess
    }

    private func widgetDisplayToggle(_ chinese: String, _ english: String, preference: String, isOn: Binding<Bool>, freeValue: Bool) -> some View {
        let highlight = !canCustomizeWidgets && (preference == "daily_artwork" || preference == "lunar_date")
        return Toggle(isOn: Binding(
            get: { canCustomizeWidgets ? isOn.wrappedValue : freeValue },
            set: { value in
                let apply = {
                    guard isOn.wrappedValue != value else { return }
                    CalendarEvent.preference.log(["display_option": preference])
                    isOn.wrappedValue = value
                    WidgetCenter.shared.reloadTimelines(ofKind: DesktopWidgetDisplayPreferences.widgetKind)
                }
                if canCustomizeWidgets {
                    apply()
                } else if value != freeValue {
                    pendingWidgetChange = apply
                    showsPaywall = true
                }
            }
        )) {
            HStack(spacing: 8) {
                Text(settings.text(chinese, english))
                    .foregroundStyle(theme.colors.ink)
                if highlight {
                    Text(settings.text("永久解锁", "Full Access"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(theme.colors.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(theme.colors.accent.opacity(0.12), in: Capsule())
                }
            }
        }
    }

    private func finishWidgetChange() {
        let change = pendingWidgetChange
        pendingWidgetChange = nil
        if settings.hasFullAccess { change?() }
        if CalendarReviewPolicy.hasPendingDelightMoment {
            reviewTrigger += 1
        }
    }
}

@MainActor
private struct WidgetSetupGuide {
    private static var deviceName: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

    struct Step {
        let icon: String
        let title: String
        let detail: String

        init(_ icon: String, _ title: String, _ detail: String) {
            self.icon = icon
            self.title = title
            self.detail = detail
        }
    }

    let title: String
    let englishTitle: String
    let icon: String
    let heading: String
    let introduction: String
    let steps: [Step]

    static func homeScreen(locale: Locale, icons: SunTzuTheme.Icons) -> Self { Self(
        title: "桌面小组件",
        englishTitle: "Home Screen Widgets",
        icon: icons.homeWidget,
        heading: locale.calendarText("将日历添加到主屏幕", "Add the Calendar to Your Home Screen"),
        introduction: locale.calendarText("在桌面查看手绘插画、当天日期和金句。", "See artwork, today’s date, and a daily quote on your Home Screen."),
        steps: [
            .init(icons.tap, locale.calendarText("进入编辑模式", "Enter Edit Mode"), locale.calendarText("回到 \(deviceName) 主屏幕，长按空白处，直到 App 图标开始晃动。", "On your \(deviceName) Home Screen, touch and hold an empty area until the app icons jiggle.")),
            .init(icons.add, locale.calendarText("打开小组件列表", "Open the Widget Gallery"), locale.calendarText("轻点左上角的「编辑」，再选「添加小组件」。如果左上角直接显示「＋」，轻点「＋」即可。", "Tap Edit at the top left, then Add Widget. If you see a + button instead, tap it.")),
            .init(icons.search, locale.calendarText("找到孙子兵法日历", "Find Sun Tzu Daily"), locale.calendarText("在小组件列表中搜索「孙子兵法日历」，或向下滚动找到它并轻点打开。", "Search for Sun Tzu Daily in the widget gallery, or scroll down and tap it.")),
            .init(icons.resize, locale.calendarText("选择尺寸并添加", "Choose a Size and Add"), locale.calendarText("左右滑动浏览「孙子兵法日历」的尺寸预览，选好后轻点「添加小组件」。", "Swipe through the Sun Tzu Daily sizes, then tap Add Widget.")),
            .init(icons.finish, locale.calendarText("调整位置并完成", "Position It and Finish"), locale.calendarText("将小组件拖到想放的位置，再轻点「完成」。", "Drag the widget to your preferred position, then tap Done."))
        ]
    ) }

    static func lockScreen(locale: Locale, icons: SunTzuTheme.Icons) -> Self { Self(
        title: "锁屏小组件",
        englishTitle: "Lock Screen Widgets",
        icon: icons.lockWidget,
        heading: locale.calendarText("将日历添加到锁屏", "Add the Calendar to Your Lock Screen"),
        introduction: locale.calendarText("点亮屏幕，就能看到当天的日历内容。", "Wake your screen to see today’s calendar."),
        steps: [
            .init(icons.tap, locale.calendarText("打开锁屏编辑", "Edit Your Lock Screen"), locale.calendarText("点亮 \(deviceName)，在锁屏上长按空白处。系统要求验证时，使用面容 ID、触控 ID 或密码。", "Wake your \(deviceName), then touch and hold an empty area on the Lock Screen. Authenticate with Face ID, Touch ID, or your passcode if asked.")),
            .init(icons.display, locale.calendarText("自定义锁屏", "Customize the Lock Screen"), locale.calendarText("找到想编辑的锁屏，轻点下方的「自定义」。如果出现「锁屏」和「主屏幕」两个选项，选择「锁屏」。", "Find the Lock Screen you want to edit and tap Customize. If asked to choose between Lock Screen and Home Screen, choose Lock Screen.")),
            .init(icons.add, locale.calendarText("选择小组件区域", "Choose a Widget Area"),
                  UIDevice.current.userInterfaceIdiom == .pad
                  ? locale.calendarText("轻点锁屏上的「添加小组件」或现有小组件区域，选择想要的样式。", "Tap Add Widgets or an existing widget area on the Lock Screen and choose a style.")
                  : locale.calendarText("轻点时钟下方的「添加小组件」或现有小组件区域，可选圆形或矩形样式。要添加单行样式，轻点时钟上方的日期区域。", "Tap Add Widgets or the existing widget area below the clock for circular or rectangular styles. For an inline widget, tap the date above the clock.")),
            .init(icons.search, locale.calendarText("找到并添加孙子兵法日历", "Find and Add Sun Tzu Daily"), locale.calendarText("在列表中找到「孙子兵法日历」，轻点可用的「日历锁屏」样式。如果空间不足，可先移除一个现有小组件。", "Find Sun Tzu Daily in the list and tap a Lock Screen Calendar style. Remove an existing widget first if there is not enough room.")),
            .init(icons.finish, locale.calendarText("保存锁屏", "Save Your Lock Screen"), locale.calendarText("关闭小组件选择面板，轻点右上角的「完成」，再轻点刚编辑的锁屏返回。", "Close the widget picker, tap Done at the top right, then tap your edited Lock Screen to return."))
        ]
    ) }
}

private struct WidgetSetupGuideView: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary
    let guide: WidgetSetupGuide

    var body: some View {
        ScrollView {
            VStack(spacing: theme.metrics.gap) {
                VStack(spacing: theme.metrics.gap) {
                    Image(systemName: guide.icon)
                        .symbolRenderingMode(.monochrome)
                        .font(theme.type.symbol(size: theme.list.guideIcon, weight: .medium))
                        .foregroundStyle(theme.colors.emphasis)
                        .accessibilityHidden(true)
                    Text(guide.heading)
                        .font(theme.type.heading)
                        .foregroundStyle(theme.colors.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(guide.introduction)
                        .font(theme.type.text)
                        .foregroundStyle(theme.colors.emphasis.opacity(theme.list.guideOpacity))
                }
                .multilineTextAlignment(.center)
                .padding(.vertical, theme.metrics.gap)

                ForEach(guide.steps.indices, id: \.self) { index in
                    let step = guide.steps[index]
                    SunTzuStepCard(number: index + 1, icon: step.icon, title: step.title, detail: step.detail)
                }
            }
            .frame(maxWidth: theme.metrics.contentWidth)
            .padding(.horizontal, theme.metrics.margin)
            .padding(.vertical, theme.metrics.inset)
            .frame(maxWidth: .infinity)
        }
        .background(theme.colors.paper.ignoresSafeArea())
        .sunTzuInlineNavigation(title: settings.text(guide.title, guide.englishTitle))
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }
}

enum FullAccessResult: String, Identifiable {
    case unlocked, pending, cancelled, nothingToRestore, verificationFailed, purchaseFailed, restoreFailed, restorePending

    var id: Self { self }
}

struct LifetimePaywallView: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettingsLibrary
    @State private var storeFeedback: FullAccessResult?
    @State private var restoreWaitTask: Task<Void, Never>?
    @State private var hasOpenHinge = false
    // Keep the opening source even if a date link changes the tab behind this cover.
    @State private var entry: SunTzuEntry

    init(entry: SunTzuEntry) {
        _entry = State(initialValue: entry)
    }

    var body: some View {
        FullAccessPaywallContent(
            entry: entry, hasOpenHinge: hasOpenHinge, canPurchase: canUsePurchaseButton,
            purchase: usePurchaseButton, restore: restorePurchases,
            continueFree: { dismiss() }
        )
        .background {
            if #available(iOS 27.1, *) {
                DuoHingeObserver { hasOpenHinge = $0 }
                    .allowsHitTesting(false)
            }
        }
        .background(theme.colors.paper.ignoresSafeArea())
        .navigationTitle("")
        .sunTzuInlineNavigation(title: "")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { dismiss() } label: {
                    Image(systemName: theme.icons.dismiss)
                        .font(theme.type.symbol(size: theme.metrics.icon, weight: .regular))
                        .foregroundStyle(theme.colors.secondary)
                        .frame(width: theme.metrics.hit, height: theme.metrics.hit)
                }
                .buttonStyle(SunTzuKeyStyle())
                .accessibilityLabel(settings.text("关闭付费墙", "Close Paywall"))
                .disabled(preventsClosingPaywall)
            }
            .keyBackgroundOnly()
        }
        .tint(theme.colors.secondary)
        .onDisappear {
            restoreWaitTask?.cancel()
            restoreWaitTask = nil
        }
        .onChange(of: settings.hasFullAccess, initial: true) { _, ownsFullAccess in
            if ownsFullAccess {
                storeFeedback = nil
            } else {
                Task { await settings.loadFullAccessProduct() }
            }
        }
        .alert(item: $storeFeedback) { result in
            Alert(title: Text(feedbackTitle(for: result)),
                  dismissButton: .default(Text(settings.text("好", "OK"))))
        }
    }

    private var isStoreBusy: Bool {
        settings.isStoreOperationInProgress
    }

    private var preventsClosingPaywall: Bool {
        isStoreBusy && !settings.isRestoringFullAccess
    }

    private var canUsePurchaseButton: Bool {
        if isStoreBusy { return false }
        if settings.isRestoringFullAccess { return settings.hasFullAccess }
        return settings.hasFullAccess || settings.isFullAccessProductUnavailable ||
            (settings.verifiedFullAccess != nil && settings.fullAccessProduct != nil)
    }

    private func usePurchaseButton() {
        if settings.hasFullAccess {
            dismiss()
            return
        }
        Task {
            if settings.fullAccessProduct == nil {
                await settings.loadFullAccessProduct()
            } else {
                handleStoreResult(await settings.purchaseFullAccess(entry: entry))
            }
        }
    }

    private func restorePurchases() {
        guard restoreWaitTask == nil else { return }
        restoreWaitTask = Task {
            let result = await settings.restoreFullAccess(entry: entry)
            guard !Task.isCancelled else { return }
            restoreWaitTask = nil
            handleStoreResult(result)
        }
    }

    private func handleStoreResult(_ result: FullAccessResult) {
        switch result {
        case .unlocked: dismiss()
        case .cancelled: break
        default: storeFeedback = result
        }
    }

    private func feedbackTitle(for result: FullAccessResult) -> String {
        switch result {
        case .pending:
            settings.text("购买待批准，完成后将自动解锁。", "Purchase pending. Full Access unlocks once approved.")
        case .nothingToRestore:
            settings.text("未找到可恢复的购买。", "No purchase was found to restore.")
        case .verificationFailed:
            settings.text("暂时无法确认购买权益。", "Your purchase could not be verified.")
        case .purchaseFailed:
            settings.text("购买未能完成，请重试。", "The purchase could not be completed. Please try again.")
        case .restoreFailed:
            settings.text("恢复购买失败，请重试。", "Purchases could not be restored. Please try again.")
        case .restorePending:
            settings.text("Apple 仍在同步购买记录。你可以先关闭此页，完成后会自动更新解锁状态。",
                          "Apple is still syncing purchases. You can close this page. Full Access will update when the sync completes.")
        case .unlocked, .cancelled:
            ""
        }
    }
}

private extension ToolbarContent {
    @ToolbarContentBuilder
    func keyBackgroundOnly() -> some ToolbarContent {
        if #available(iOS 26, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}

struct PaywallPurchaseButton: View {
    @Environment(\.sunTzuTheme) private var theme
    let title: String
    let unlocked: Bool
    var isProcessing = false
    let emphasized: Bool
    let animateUnlock: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.metrics.inset) {
                if isProcessing { SunTzuProgress() }
                Text(title)
                PaywallPurchaseIndicator(unlocked: unlocked, emphasized: animateUnlock)
            }
            .font(theme.type.navigation)
            .frame(maxWidth: .infinity, minHeight: theme.metrics.tabHeight)
        }
        .buttonStyle(SunTzuKeyStyle(emphasized ? .primary : .standard))
        .modifier(UnlockEmphasis(enabled: animateUnlock))
    }
}

private struct PaywallPurchaseIndicator: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.sunTzuKeyPressed) private var isPressed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var cycleStart = Date()
    let unlocked: Bool
    let emphasized: Bool

    private var animates: Bool {
        emphasized && visible && scenePhase == .active && !reduceMotion && !theme.reduceMotion && !isPressed
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: theme.motion.arrowInterval, paused: !animates)) { timeline in
            let breath = animates ? theme.motion.arrowProgress(elapsed: timeline.date.timeIntervalSince(cycleStart)) : 0
            Image(systemName: unlocked ? theme.icons.check : theme.icons.next)
                .offset(x: unlocked ? 0 : theme.motion.arrowTravel * breath)
                .scaleEffect(unlocked ? 1 : 1 + theme.motion.arrowScale * breath)
                .accessibilityHidden(true)
        }
        .onAppear {
            cycleStart = Date()
            visible = true
        }
        .onDisappear { visible = false }
        .onChange(of: animates) { _, enabled in
            if enabled { cycleStart = Date() }
        }
    }
}

enum LegalDocument: String, CaseIterable, Identifiable {
    case privacy, terms, purchase
    var id: String { rawValue }
    @MainActor func title(_ settings: AppSettingsLibrary) -> String {
        switch self {
        case .privacy: settings.text("隐私政策", "Privacy Policy")
        case .terms: settings.text("用户协议", "Terms of Use")
        case .purchase: settings.text("购买协议", "Purchase Terms")
        }
    }
    func icon(_ icons: SunTzuTheme.Icons) -> String {
        switch self {
        case .privacy: icons.privacy
        case .terms: icons.terms
        case .purchase: icons.purchase
        }
    }
}

struct LegalDocumentPage: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary
    let document: LegalDocument?

    var body: some View {
        Group {
            if let document {
                if let url = Bundle.main.url(forResource: "\(document.rawValue)-\(settings.languageCode)", withExtension: "html", subdirectory: "Legal") {
                    switch settings.legalPages.page(for: url) {
                    case .paragraphs(let paragraphs):
                        ScrollView {
                            VStack(alignment: .leading, spacing: theme.metrics.gap) {
                                ForEach(paragraphs.indices, id: \.self) { index in
                                    let paragraph = paragraphs[index]
                                    Text(verbatim: paragraph.text)
                                        .font(paragraph.heading ? theme.type.navigation : theme.type.text)
                                        .accessibilityAddTraits(paragraph.heading ? .isHeader : [])
                                        .padding(.top, paragraph.heading && index > 0 ? theme.metrics.inset : 0)
                                }
                            }
                            .lineSpacing(theme.metrics.lineSpacing)
                            .textSelection(.enabled)
                            .frame(maxWidth: theme.list.documentWidth, alignment: .leading)
                            .padding(theme.metrics.padding)
                            .frame(maxWidth: .infinity)
                        }
                        .background(theme.colors.paper.ignoresSafeArea())
                    case .web(let session):
                        SettingsBrowser(session: session)
                    }
                } else {
                    SunTzuStatusView(.error, message: settings.text("文档暂不可用", "Document Unavailable"))
                }
            } else {
                RemoteLegalBrowser()
            }
        }
        .sunTzuInlineNavigation(title: document?.title(settings) ?? settings.text("苹果标准许可协议", "Apple Standard EULA"))

    }
}

// Cache only the three bundled documents in the current language, for this app session.
@MainActor
private final class LocalLegalPageCache {
    enum Page {
        case paragraphs([(heading: Bool, text: String)])
        case web(SettingsWebSession)
    }

    private var pages: [URL: Page] = [:]

    // Only the bundled plain h2/p template is safe to typeset natively.
    // Any other markup or entity keeps the complete original WebKit rendering.
    private func typeset(_ url: URL) -> Page? {
        guard let html = try? String(contentsOf: url, encoding: .utf8),
              let start = html.range(of: "<body>")?.upperBound,
              let end = html.range(of: "</body>")?.lowerBound, start < end else { return nil }
        var paragraphs: [(Bool, String)] = []
        for line in html[start..<end].split(whereSeparator: \.isNewline) {
            if line == "<section>" || line == "</section>" { continue }
            guard let match = line.wholeMatch(of: /<(h2|p)>([^<>&]+)<\/\1>/) else { return nil }
            paragraphs.append((match.1 == "h2", String(match.2)))
        }
        return paragraphs.isEmpty ? nil : .paragraphs(paragraphs)
    }

    func prepare(language: String) {
        let urls = LegalDocument.allCases.compactMap {
            Bundle.main.url(forResource: "\($0.rawValue)-\(language)", withExtension: "html", subdirectory: "Legal")
        }
        pages = pages.filter { urls.contains($0.key) }
        for url in urls { _ = page(for: url) }
    }

    func page(for url: URL) -> Page {
        precondition(url.isFileURL)
        if let existing = pages[url] { return existing }
        let page = typeset(url) ?? .web(SettingsWebSession(url: url))
        pages[url] = page
        return page
    }
}

@MainActor
private final class SettingsWebSession: ObservableObject {
    let navigation: SettingsWebNavigation
    let view: WKWebView

    init(url: URL) {
        navigation = SettingsWebNavigation(source: url)
        view = makeSettingsWebView(url: url, delegate: navigation)
    }

    func retry() {
        navigation.failed = false
        navigation.isLoading = true
        let url = navigation.source
        if url.isFileURL {
            view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            view.load(URLRequest(url: url))
        }
    }
}

private struct RemoteLegalBrowser: View {
    @StateObject private var session = SettingsWebSession(
        url: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    )
    var body: some View { SettingsBrowser(session: session) }
}

private struct SettingsBrowser: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary
    @ObservedObject private var navigation: SettingsWebNavigation
    let session: SettingsWebSession

    init(session: SettingsWebSession) {
        self.session = session
        _navigation = ObservedObject(wrappedValue: session.navigation)
    }

    var body: some View {
        ZStack {
            SettingsWebView(session: session)
            if navigation.isLoading && !navigation.source.isFileURL {
                SunTzuProgress(settings.text("正在加载", "Loading"))
            }
            if navigation.failed {
                VStack(spacing: theme.metrics.inset) {
                    Label(settings.text("页面加载失败", "Unable to Load Page"),
                          systemImage: navigation.source.isFileURL ? theme.icons.documentError : theme.icons.networkError)
                    Button(settings.text("重试", "Try Again")) { session.retry() }
                        .buttonStyle(SunTzuKeyStyle(horizontalInset: theme.metrics.gap))
                }
                .font(theme.type.text)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.colors.paper)
            }
        }
    }
}

// Local documents may only navigate within their own resource directory.
// EULA requests are limited to Apple's HTTPS site; scripts and popups are disabled.
@MainActor
private final class SettingsWebNavigation: NSObject, ObservableObject, WKNavigationDelegate {
    @Published var isLoading = true
    @Published var failed = false
    let source: URL
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { isLoading = false }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        failed = true
        isLoading = false
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        failed = true
        isLoading = false
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        failed = true
        isLoading = false
    }
    init(source: URL) { self.source = source }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard let destination = navigationAction.request.url else { decisionHandler(.cancel); return }
        if source.isFileURL {
            decisionHandler(destination.isFileURL && destination.standardizedFileURL.path.hasPrefix(source.deletingLastPathComponent().standardizedFileURL.path + "/") ? .allow : .cancel)
        } else {
            decisionHandler(destination.scheme == "https" && destination.host == "www.apple.com" ? .allow : .cancel)
        }
    }
}

@MainActor
private func makeSettingsWebView(url: URL, delegate: SettingsWebNavigation) -> WKWebView {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.defaultWebpagePreferences.allowsContentJavaScript = false
    let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: configuration)
    if url.isFileURL {
        view.isOpaque = false
    }
    view.navigationDelegate = delegate
    if url.isFileURL {
        view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    } else {
        view.load(URLRequest(url: url))
    }
    return view
}

private struct SettingsWebView: UIViewRepresentable {
    let session: SettingsWebSession
    func makeUIView(context: Context) -> WKWebView { session.view }
    func updateUIView(_ view: WKWebView, context: Context) {
        guard session.navigation.source.isFileURL else { return }
        let paper = UIColor(context.environment.sunTzuTheme.colors.paper)
        view.backgroundColor = paper
        view.scrollView.backgroundColor = paper
        view.underPageBackgroundColor = paper
    }
}

#if DEBUG && os(iOS)
private struct WidgetPreviewSpec: Identifiable {
    let id: String
    let title: String
    let family: WidgetFamily
    let size: CGSize
    var lockScreen = false
    var standby = false

    static func all(locale: Locale) -> [Self] {
        var result: [Self] = [
            .init(id: "small", title: locale.calendarText("桌面 · 小号", "Home Screen · Small"), family: .systemSmall, size: .init(width: 170, height: 170)),
            .init(id: "medium", title: locale.calendarText("桌面 · 中号", "Home Screen · Medium"), family: .systemMedium, size: .init(width: 364, height: 170)),
            .init(id: "large", title: locale.calendarText("桌面 · 大号", "Home Screen · Large"), family: .systemLarge, size: .init(width: 364, height: 382)),
            .init(id: "extra-large", title: locale.calendarText("桌面 · 横向超大", "Home Screen · Extra Large"), family: .systemExtraLarge, size: .init(width: 720, height: 350))
        ]
        if #available(iOS 27.0, *) {
            result.append(.init(id: "duo-portrait", title: locale.calendarText("Duo · 竖向超大", "Duo · Extra Large Portrait"), family: .systemExtraLargePortrait,
                                size: .init(width: 364, height: 622)))
        }
        result += [
            .init(id: "lock-circular", title: locale.calendarText("锁屏 · 圆形", "Lock Screen · Circular"), family: .accessoryCircular,
                  size: .init(width: 76, height: 76), lockScreen: true),
            .init(id: "lock-rectangular", title: locale.calendarText("锁屏 · 矩形", "Lock Screen · Rectangular"), family: .accessoryRectangular,
                  size: .init(width: 172, height: 76), lockScreen: true),
            .init(id: "lock-inline", title: locale.calendarText("锁屏 · 行内", "Lock Screen · Inline"), family: .accessoryInline,
                  size: .init(width: 260, height: 26), lockScreen: true),
            .init(id: "standby", title: locale.calendarText("待机 · 小号组件", "StandBy · Small Widget"), family: .systemSmall,
                  size: .init(width: 220, height: 220), standby: true)
        ]
        return result
    }

    func previewSize(compact: Bool) -> CGSize {
        guard compact else { return size }
        switch id {
        case "small": return .init(width: 141, height: 141)
        case "medium": return .init(width: 292, height: 141)
        default: return size
        }
    }
}

private struct WidgetPreviewGallery: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    // Local preview controls deliberately do not write App Group preferences.
    @State private var date = Date()
    @State private var datePresented = false
    @State private var showsDate = true
    @State private var showsLunar = true
    @State private var showsQuote = true
    private var display: DesktopWidgetDisplayPreferences {
        .init(showsDate: showsDate, showsLunarDate: showsLunar, showsQuote: showsQuote)
    }
    @State private var compact = false
    @State private var showsBackgrounds = false
    @State private var expanded: WidgetPreviewSpec?
    private let backgrounds = DailyArtworkCatalog.pages
    private var page: ArtworkPage? { DailyArtworkCatalog.page(for: calendarDate) }
    private var calendarDate: CalendarDate {
        (try? CalendarDate.localDate(at: date)) ?? (try! CalendarDate(year: 2026, month: 11, day: 11))
    }
    private var index: Int { backgrounds.firstIndex { $0.id == page?.id } ?? 0 }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: theme.list.galleryGap) {
                controls
                if let page {
                    ForEach(WidgetPreviewSpec.all(locale: locale)) { spec in
                        VStack(alignment: .leading, spacing: theme.metrics.regular) {
                            HStack {
                                Text(spec.title).font(theme.type.navigation)
                                Spacer()
                                Button { expanded = spec } label: {
                                    Text(locale.calendarText("原尺寸", "Actual Size")).font(theme.type.note)
                                }
                                .buttonStyle(SunTzuKeyStyle(horizontalInset: theme.metrics.small))
                            }
                            let size = spec.previewSize(compact: compact)
                            GeometryReader { geometry in
                                let scale = min(1, geometry.size.width / size.width)
                                preview(page: page, spec: spec)
                                    .scaleEffect(scale, anchor: .topLeading)
                                    .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
                            }
                            .frame(height: fittedHeight(size))
                            Text("\(Int(size.width)) × \(Int(size.height)) pt" + (spec.lockScreen ? locale.calendarText(" · 使用锁屏组件实际内容", " · Actual Lock Screen widget content") : spec.id == "extra-large" ? locale.calendarText(" · iPad 布局", " · iPad layout") : ""))
                                .font(theme.type.label)
                                .foregroundStyle(theme.colors.secondary)
                        }
                        .padding(theme.metrics.rowGap)
                        .background(theme.list.previewOverlay, in: RoundedRectangle(cornerRadius: theme.metrics.compactCardRadius))
                        .accessibilityIdentifier("widgetPreview.\(spec.id)")
                    }
                }
                if #unavailable(iOS 27.0) {
                    Text(locale.calendarText("Duo 竖向超大组件需在 iOS 27 或更新系统中预览。", "The Duo extra large portrait widget requires iOS 27 or later to preview."))
                        .font(theme.type.note)
                }
                Text(locale.calendarText("此页复用实际 Widget 内容；桌面开关仅影响本页预览，锁屏使用独立布局。圆角、尺寸、待机夜间着色及系统渲染效果以实际设备为准。横向超大用于其他支持设备。", "These previews use the actual widget views. The controls affect Home Screen previews here; Lock Screen widgets use a separate layout. Corner shapes, sizing, StandBy night colors, and system rendering depend on the device. Extra Large is available on supported devices."))
                    .font(theme.type.note)
                    .foregroundStyle(theme.colors.secondary)
            }
            .padding(theme.metrics.inset)
        }
        .background(theme.colors.paper.ignoresSafeArea())
        .sunTzuInlineNavigation(title: locale.calendarText("Widget 预览", "Widget Preview"))
        .toolbar(.visible, for: .navigationBar)
        .sheet(isPresented: $showsBackgrounds) { backgroundPicker }
        .sheet(item: $expanded) { spec in
            NavigationStack {
                ScrollView([.horizontal, .vertical]) {
                    if let page { preview(page: page, spec: spec).padding(theme.metrics.padding) }
                }
                .background(theme.colors.paper)
                .sunTzuInlineNavigation(title: spec.title)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(locale.calendarText("完成", "Done")) { expanded = nil }
                            .buttonStyle(SunTzuKeyStyle(horizontalInset: theme.metrics.small))
                    }
                    .keyBackgroundOnly()
                }
            }
        }
    }

    // Match the card's actual available width, including its internal padding.
    @State private var availableWidth: CGFloat = 320
    private func fittedHeight(_ size: CGSize) -> CGFloat { size.height * min(1, availableWidth / size.width) }

    private var controls: some View {
        VStack(alignment: .leading, spacing: theme.metrics.gap) {
            Text(locale.calendarText("全部 \(backgrounds.count) 张背景 · \(WidgetPreviewSpec.all(locale: locale).count) 种预览", "\(backgrounds.count) backgrounds · \(WidgetPreviewSpec.all(locale: locale).count) previews"))
                .font(theme.type.navigation)
            HStack {
                Button { move(-1) } label: { Image(systemName: theme.icons.back) }.accessibilityLabel(locale.calendarText("上一张背景", "Previous background"))
                Spacer()
                Button { showsBackgrounds = true } label: {
                    Text(locale.calendarText("选择背景 \(index + 1)/\(backgrounds.count)", "Choose Background \(index + 1)/\(backgrounds.count)"))
                }
                .accessibilityIdentifier("widgetPreview.chooseBackground")
                Spacer()
                Button { move(1) } label: { Image(systemName: theme.icons.more) }.accessibilityLabel(locale.calendarText("下一张背景", "Next background"))
            }
            .buttonStyle(SunTzuKeyStyle(horizontalInset: theme.metrics.small))
            if let page {
                Text("\(page.id) · \(page.strategy.title)").font(theme.type.note).foregroundStyle(theme.colors.secondary)
            }
            previewDate
            Toggle(locale.calendarText("显示日期与星期", "Show Date and Weekday"), isOn: $showsDate)
            Toggle(locale.calendarText("显示农历", "Show Lunar Date"), isOn: $showsLunar)
            Toggle(locale.calendarText("显示每日金句", "Show Daily Quote"), isOn: $showsQuote)
            Toggle(locale.calendarText("小号 / 中号使用紧凑尺寸", "Use Compact Small / Medium Sizes"), isOn: $compact)
        }
        .font(theme.type.action)
        .toggleStyle(SunTzuSwitchStyle())
        .padding(theme.metrics.rowGap)
        .sunTzuSurface(.raised, radius: theme.metrics.compactCardRadius)
        .background {
            GeometryReader { geometry in
                Color.clear.onAppear { availableWidth = max(1, geometry.size.width - 2 * theme.metrics.rowGap) }
                    .onChange(of: geometry.size.width) { _, width in availableWidth = max(1, width - 2 * theme.metrics.rowGap) }
            }
        }
    }

    private var previewDate: some View {
        let title = locale.calendarText("预览日期", "Preview Date")
        return HStack {
            Text(title).font(theme.type.action)
            Spacer()
            Button { datePresented = true } label: {
                theme.type.dateText(calendarDate.displayDate(locale: locale, template: "yMMMd"), role: .action)
            }
            .buttonStyle(SunTzuKeyStyle(horizontalInset: theme.metrics.small))
            .accessibilityIdentifier("widgetPreview.date")
            .sheet(isPresented: $datePresented) {
                NavigationStack {
                    ScrollView {
                        DatePicker(title, selection: $date, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                            .padding(theme.metrics.gap)
                    }
                    .background(theme.colors.paper)
                    .sunTzuInlineNavigation(title: title)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(locale.calendarText("完成", "Done")) { datePresented = false }
                                .buttonStyle(SunTzuKeyStyle(horizontalInset: theme.metrics.small))
                                .accessibilityIdentifier("widgetPreview.dateDone")
                        }
                        .keyBackgroundOnly()
                    }
                }
                .presentationDetents([.height(theme.list.dateSheetHeight), .large])
            }
        }
    }

    @ViewBuilder private func preview(page: ArtworkPage, spec: WidgetPreviewSpec) -> some View {
        let size = spec.previewSize(compact: compact)
        Group {
            if spec.lockScreen {
                ArtworkLockWidgetView(page: page, date: calendarDate, family: spec.family)
                    .foregroundStyle(theme.widget.previewInk)
                    .background(theme.widget.previewBackground)
            } else {
                ArtworkWidgetView(page: page, date: calendarDate, family: spec.family, display: display)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: spec.lockScreen ? (spec.family == .accessoryCircular ? size.height / 2 : theme.widget.lockRadius) : theme.widget.previewRadius))
        .environment(\.colorScheme, spec.lockScreen || spec.standby ? .dark : .light)
    }

    private func move(_ delta: Int) {
        guard !backgrounds.isEmpty else { return }
        let target = (index + delta + backgrounds.count) % backgrounds.count
        select(backgrounds[target])
    }

    private func select(_ page: ArtworkPage) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        var year = calendarDate.year
        if page.month == 2 && page.day == 29 {
            while !CalendarDate.isLeapYear(year) { year += 1 }
        }
        if let selected = calendar.date(from: DateComponents(year: year, month: page.month, day: page.day, hour: 12)) {
            date = selected
        }
    }

    private var backgroundPicker: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: [.init(.adaptive(minimum: 94))], spacing: theme.metrics.rowGap) {
                        ForEach(backgrounds) { item in
                            Button {
                                select(item)
                                showsBackgrounds = false
                            } label: {
                                VStack(spacing: theme.list.thumbnailGap) {
                                    WidgetPreviewThumbnail(page: item)
                                        .aspectRatio(852.0 / 1846.0, contentMode: .fit)
                                        .clipShape(RoundedRectangle(cornerRadius: theme.metrics.tight))
                                    Text(item.id).font(theme.type.label)
                                }
                                .padding(theme.metrics.small)
                            }
                            .buttonStyle(SunTzuKeyStyle(selected: item.id == page?.id))
                            .id(item.id)
                            .accessibilityLabel(locale.calendarText("背景 \(item.id)", "Background \(item.id)"))
                        }
                    }
                    .padding(theme.metrics.inset)
                }
                .onAppear { if !backgrounds.isEmpty { proxy.scrollTo(backgrounds[index].id, anchor: .center) } }
            }
            .background(theme.colors.paper.ignoresSafeArea())
            .sunTzuInlineNavigation(title: locale.calendarText("全部插画背景", "All Artwork Backgrounds"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(locale.calendarText("完成", "Done")) { showsBackgrounds = false }
                        .buttonStyle(SunTzuKeyStyle(horizontalInset: theme.metrics.small))
                }
                .keyBackgroundOnly()
            }
        }
    }
}
#endif

#if DEBUG && os(iOS)
private struct ThemeArtworkPreview: View {
    let theme: SunTzuTheme
    let close: () -> Void
    @State private var examples: [Int: UIImage] = [:]

    var body: some View {
        SunTzuThemePreview(theme: theme, onClose: close) { day in
            examples[day].map(Image.init(uiImage:)) ?? Image(systemName: theme.icons.category)
        }
        .task {
            for (day, id) in [(15, "Q118"), (16, "Q035"), (17, "Q069")] {
                guard let request = DailyArtworkCatalog.page(contentID: id)?.imageRequest(maxPixels: 1536) else { continue }
                let bitmap = await ArtworkImageStore.shared.load(request)
                guard !Task.isCancelled else { return }
                examples[day] = bitmap?.image
            }
        }
    }
}

private struct WidgetPreviewThumbnail: View {
    @Environment(\.sunTzuTheme) private var theme
    let page: ArtworkPage

    var body: some View {
        if let request = page.imageRequest(maxPixels: 200) {
            ArtworkImageView(request) { bitmap in
                if let image = bitmap?.image { Image(uiImage: image).resizable().scaledToFill().clipped() }
                else { Rectangle().fill(theme.colors.paper).overlay { SunTzuProgress() } }
            }
        }
    }
}
#endif
