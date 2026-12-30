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
    @Published var languagePreference: ContentLanguagePreference = ReadingProgressStore.languagePreference() {
        didSet {
            guard oldValue != languagePreference else { return }
            ReadingProgressStore.setLanguagePreference(languagePreference)
            CalendarEvent.languageChanged.log(["language": languagePreference.rawValue])
            refreshWidgetSettings()
            let code = languageCode
            Task { await DailyReminderManager.shared.syncSchedule(languageCode: code) }
        }
    }
    private var isLoadingFullAccessProduct = false
    private var transactionListener: Task<Void, Never>?
    private var entitlementRefresh: Task<Bool, Never>?
    private var restoreRequest: Task<Void, Never>?
    private var restoreWaitTimeout: Task<Void, Never>?
    private var restoreWaitID: UUID?
    private var restoreWaiter: CheckedContinuation<FullAccessResult, Never>?

    #if DEBUG
    @Published var mockIAP = false {
        didSet {
            refreshWidgetSettings()
        }
    }
    @Published var alwaysShowsOnboarding = UserDefaults.standard.bool(forKey: "debug.onboarding.always") {
        didSet { UserDefaults.standard.set(alwaysShowsOnboarding, forKey: "debug.onboarding.always") }
    }
    @Published var replayReminderOffer = UserDefaults.standard.bool(forKey: "debug.reminder.replayOffer") {
        didSet { UserDefaults.standard.set(replayReminderOffer, forKey: "debug.reminder.replayOffer") }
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
                if unlocked {
                    CalendarReviewPolicy.markPostPurchaseExperiencePending()
                    NotificationCenter.default.post(name: .sunTzuFullAccessUnlocked, object: nil)
                }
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
            if unlocked {
                NotificationCenter.default.post(name: .sunTzuFullAccessUnlocked, object: nil)
            }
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

    // Avoid querying system preferences once per label during layout.
    private var systemLanguage = ContentLanguagePreference.system.resolvedLanguage()
    var languageCode: String {
        languagePreference == .system ? systemLanguage : languagePreference.rawValue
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
        let current = ContentLanguagePreference.system.resolvedLanguage()
        if current != systemLanguage {
            if languagePreference == .system { objectWillChange.send() }
            systemLanguage = current
        }
        refreshWidgetSettings()
    }

    private func refreshWidgetSettings() {
        guard let defaults = DesktopWidgetDisplayPreferences.sharedDefaults else { return }
        let language = languageCode
        var needsRefresh = false
        if defaults.string(forKey: DesktopWidgetDisplayPreferences.languageCodeKey) != language {
            defaults.set(language, forKey: DesktopWidgetDisplayPreferences.languageCodeKey)
            WidgetCenter.shared.reloadTimelines(ofKind: DesktopWidgetDisplayPreferences.lockScreenWidgetKind)
            needsRefresh = true
        }
        if let verifiedFullAccess, DesktopWidgetDisplayPreferences.syncVerifiedAccess(verifiedFullAccess, in: defaults) {
            needsRefresh = true
        }
        #if DEBUG
        if defaults.string(forKey: DesktopWidgetDisplayPreferences.debugLanguageKey) != nil {
            defaults.removeObject(forKey: DesktopWidgetDisplayPreferences.debugLanguageKey)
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
    var glowRadius: CGFloat = 9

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
                    .shadow(color: theme.colors.premium.opacity(0.23 * pulse), radius: glowRadius, y: 2)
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
    @AppStorage(ReadingProgressStore.freeWallpaperGiftUsedKey) private var freeWallpaperGiftUsed = false
    #endif

    @EnvironmentObject private var settings: AppSettingsLibrary
    @ObservedObject private var reminderManager = DailyReminderManager.shared
    @State private var showsPaywall = false
    @State private var pendingWidgetChange: (() -> Void)?
    @State private var widgetPaywallSource: SunTzuEntry?
    @State private var pendingIcon: AppearanceIcon?
    @State private var currentIconName = UIApplication.shared.alternateIconName
    @State private var changingIcon = false
    @State private var iconChangeFailed = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var reviewTrigger = 0
    @State private var reminderEnabled = ReadingProgressStore.isReminderEnabled()
    @State private var reminderTime = ReadingProgressStore.reminderTime()
    @State private var editingReminder = false
    @State private var showsNotificationDeniedAlert = false
    @AppStorage(DesktopWidgetDisplayPreferences.dailyArtworkKey, store: DesktopWidgetDisplayPreferences.sharedDefaults)
    private var usesDailyArtwork = true
    @AppStorage(DesktopWidgetDisplayPreferences.dailyQuoteKey, store: DesktopWidgetDisplayPreferences.sharedDefaults)
    private var usesDailyQuote = DesktopWidgetDisplayPreferences.defaultUsesDailyQuote

    var body: some View {
        VStack(spacing: 0) {
            ScreenTitle(title: settings.text("设置", "Settings"))
            SettingsList { settingsSections }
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
        .fullScreenCover(isPresented: $showsPaywall, onDismiss: finishSettingsChange) { [settingsPaywallSource] in
            NavigationStack { LifetimePaywallView(entry: settingsPaywallSource) }
        }
        .task(id: reviewTrigger) {
            guard reviewTrigger > 0,
                  !showsPaywall else { return }
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled, !showsPaywall else { return }
            if CalendarReviewPolicy.claimDelightRequest() {
                requestReview()
            }
        }
        .onAppear {
            currentIconName = UIApplication.shared.alternateIconName
            reminderEnabled = ReadingProgressStore.isReminderEnabled()
            resetReminderEditor()
            Task { await reminderManager.refreshAuthorizationStatus() }
        }
        .alert(settings.text("未开启通知权限", "Notifications Disabled"), isPresented: $showsNotificationDeniedAlert) {
            Button(settings.text("前往系统设置", "Open Settings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            Button(settings.text("稍后再说", "Not Now"), role: .cancel) {}
        } message: {
            Text(settings.text("请在系统设置中允许「孙子兵法日历」发送通知，以接收每日一策提醒。",
                               "Enable notifications in iOS Settings to receive your daily strategy reminder."))
        }
        .task(id: settings.languageCode) {
            await Task.yield()
            guard !Task.isCancelled else { return }
            settings.legalPages.prepare(language: settings.languageCode)
        }
        .tint(theme.colors.accent)
    }

    private var settingsPaywallSource: SunTzuEntry {
        if pendingIcon != nil { return .appIcon }
        return widgetPaywallSource ?? .settings
    }

    // Keep the theme switch's horizontal drag gesture off the scrollable row label.
    private struct SettingsSwitchStyle: ToggleStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 0) {
                Button { configuration.isOn.toggle() } label: {
                    configuration.label
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SunTzuKeyStyle(.content))

                Toggle(isOn: configuration.$isOn) { EmptyView() }
                    .toggleStyle(SunTzuSwitchStyle())
                    .fixedSize()
            }
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
                    .toggleStyle(.switch)
            }
        }
    }

    @ViewBuilder private var settingsSections: some View {
        let m = theme.metrics
        if !settings.hasFullAccess {
            Button { showsPaywall = true } label: {
                Label(settings.text("永久解锁", "Unlock Full Access"),
                      systemImage: theme.icons.crown)
                    .font(theme.type.navigation)
                    .frame(maxWidth: .infinity, minHeight: m.hit + m.small)
            }
            .buttonStyle(SunTzuKeyStyle(.primary))
            .modifier(UnlockEmphasis(enabled: !showsPaywall, glowRadius: 3))
            .accessibilityIdentifier("settings.unlock")
        }

        reminderSection
        widgetSettingsSection
        appearanceIconSection
        SettingsCard(title: settings.text("添加小组件指南", "How to Add Widgets")) {
            widgetGuideLink(.homeScreen(locale: Locale(identifier: settings.languageCode), icons: theme.icons))
            settingsDivider
            widgetGuideLink(.lockScreen(locale: Locale(identifier: settings.languageCode), icons: theme.icons))
        }
        languageSection
        informationSection
        #if DEBUG
        debugSection
        #endif
    }

    // 延迟到各自的 body 再构建内容，避免真机 Debug 下父视图的临时值占满主线程栈。
    private struct SettingsList<Content: View>: View {
        @Environment(\.sunTzuTheme) private var theme
        @ViewBuilder let content: () -> Content

        var body: some View {
            let m = theme.metrics
            return ScrollView {
                LazyVStack(spacing: m.margin, content: content)
                    .frame(maxWidth: m.contentWidth)
                    .padding(.horizontal, m.margin)
                    .padding(.top, m.gap)
                    .padding(.bottom, m.padding)
                    .frame(maxWidth: .infinity)
            }
            .font(theme.type.text)
            .toggleStyle(SettingsSwitchStyle())
        }
    }

    private struct SettingsCard<Content: View>: View {
        @Environment(\.sunTzuTheme) private var theme
        let title: String
        @ViewBuilder let content: () -> Content

        var body: some View {
            let m = theme.metrics
            return VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: m.small) {
                    Capsule()
                        .frame(width: m.fine, height: m.inset)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(theme.type.action)
                        .accessibilityAddTraits(.isHeader)
                }
                .foregroundStyle(theme.colors.accent)
                .padding(.bottom, m.small)

                content()
            }
            .buttonStyle(SunTzuKeyStyle(.content))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, m.gutter)
            .padding(.top, m.inset)
            .padding(.bottom, m.gap)
            .sunTzuSurface(.raised, radius: m.compactCardRadius)
        }
    }

    private var settingsDivider: some View {
        Rectangle()
            .fill(theme.colors.separator)
            .frame(height: theme.metrics.hairline)
            .accessibilityHidden(true)
    }

    private func settingsLinkLabel(_ title: String, icon: String) -> some View {
        HStack {
            settingsItem(title, icon: icon)
            Spacer()
            Image(systemName: theme.icons.more)
                .font(theme.type.symbol(size: 12, weight: .semibold))
                .foregroundStyle(theme.colors.secondary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    private var informationSection: some View {
        SettingsCard(title: settings.text("信息", "Info")) {
            Button {
                guard let url = URL(string: "https://apps.apple.com/app/id6847990068?action=write-review") else { return }
                openURL(url) { accepted in
                    if accepted { CalendarEvent.reviewStoreOpenAccepted.log() }
                }
            } label: {
                settingsItem(
                    settings.text("去 App Store 评分", "Rate on the App Store"),
                    icon: "star.fill",
                    subtitle: settings.text("如果每日一策曾给过你启发，欢迎写句评价支持独立创作",
                                            "If Sun Tzu Daily has helped you, a short review means a lot."),
                    highlighted: true
                )
                .padding(.vertical, theme.metrics.small)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("settings.rate")
            settingsDivider
            NavigationLink(value: Destination.favorites) {
                settingsLinkLabel(settings.favoritesTitle, icon: theme.icons.favorite)
            }
            .accessibilityIdentifier("settings.favorites")
            ForEach(LegalDocument.allCases) { document in
                settingsDivider
                NavigationLink {
                    LegalDocumentPage(document: document)
                } label: {
                    settingsLinkLabel(document.title(settings), icon: document.icon(theme.icons))
                }
            }
            settingsDivider
            NavigationLink {
                LegalDocumentPage(document: nil)
            } label: {
                settingsLinkLabel(settings.text("苹果标准许可协议（EULA）", "Apple Standard EULA"), icon: theme.icons.legal)
            }
            settingsDivider
            settingsItem(settings.text("版本号", "Version"), icon: theme.icons.version, value: version)
                .accessibilityElement(children: .combine)
        }
    }

    #if DEBUG
    private var debugSection: some View {
        SettingsCard(title: settings.text("调试", "Debug")) {
            Button { showsThemePreview = true } label: {
                settingsItem(settings.text("SwiftUI 状态预览", "SwiftUI State Preview"), icon: theme.icons.gallery)
            }
            .accessibilityIdentifier("debug.themePreview")
            settingsDivider
            Toggle(isOn: $settings.alwaysShowsOnboarding) {
                settingsItem(settings.text("始终显示首次引导", "Always Show Onboarding"), icon: theme.icons.intro)
            }
            .accessibilityIdentifier("debug.alwaysShowOnboarding")
            settingsDivider
            Toggle(isOn: $settings.replayReminderOffer) {
                settingsItem(settings.text("下次读完显示每日提醒引导", "Show Reminder Prompt After Next Read"), icon: "bell.badge")
            }
            .accessibilityIdentifier("debug.replayReminderOffer")
            settingsDivider
            Toggle(isOn: Binding(
                get: { !freeWallpaperGiftUsed },
                set: { freeWallpaperGiftUsed = !$0 }
            )) {
                settingsItem(settings.text("可免费导出一张壁纸", "One Free Wallpaper Export"), icon: theme.icons.wallpaper)
            }
            .accessibilityIdentifier("debug.freeWallpaperGift")
            settingsDivider
            NavigationLink {
                WidgetPreviewGallery()
            } label: {
                settingsLinkLabel(settings.text("Widget 全类型预览", "All Widget Previews"), icon: theme.icons.widgetGallery)
            }
            .accessibilityIdentifier("debug.widgetPreviews")
            settingsDivider
            Button { showsOnboardingPreview = true } label: {
                settingsItem(settings.text("预览引导页", "Preview Onboarding"), icon: theme.icons.intro)
            }
            .accessibilityIdentifier("debug.onboardingPreview")
            settingsDivider
            Toggle(isOn: $settings.mockIAP) {
                settingsItem(settings.text("模拟 IAP 已支付", "Mock IAP Purchase"), icon: theme.icons.purchase)
            }
            .accessibilityIdentifier("debug.mockPurchase")
            settingsDivider
            Button { requestReview() } label: {
                settingsItem(settings.text("测试系统评分弹窗", "Trigger System Review Prompt"), icon: "star.bubble")
            }
        }
    }
    #endif

    private var reminderSection: some View {
        SettingsCard(title: settings.text("每日提醒", "Daily Reminder")) {
            Toggle(isOn: Binding(
                get: { reminderEnabled },
                set: { enabled in
                    if enabled {
                        let (hour, minute) = ReadingProgressStore.reminderTime()
                        Task {
                            let ok = await reminderManager.enableReminder(hour: hour, minute: minute, languageCode: settings.languageCode)
                            reminderEnabled = ok
                            if !ok { showsNotificationDeniedAlert = true }
                        }
                    } else {
                        resetReminderEditor()
                        reminderEnabled = false
                        reminderManager.disableReminder()
                    }
                }
            )) {
                settingsItem(settings.text("每日一策提醒", "Daily Strategy Reminder"), icon: "bell.badge")
            }
            .accessibilityIdentifier("settings.dailyReminder")

            if reminderEnabled {
                settingsDivider
                reminderTimeRow
            }

            SunTzuNote(settings.text("纯本地离线推送当日兵法金句，轻点通知直达今日卡片。",
                                     "Offline daily notification with today’s quote. Tap to open today’s card."))
                .padding(.top, theme.metrics.fine)
        }
    }

    private func resetReminderEditor() {
        reminderTime = ReadingProgressStore.reminderTime()
        editingReminder = false
    }

    private func saveReminderTime() {
        let saved = ReadingProgressStore.reminderTime()
        editingReminder = false
        guard saved != reminderTime else { return }
        ReadingProgressStore.setReminderTime(hour: reminderTime.hour, minute: reminderTime.minute)
        let code = settings.languageCode
        Task { await reminderManager.syncSchedule(languageCode: code) }
    }

    private var reminderTimeRow: some View {
        let time = String(format: "%02d:%02d", reminderTime.hour, reminderTime.minute)
        return VStack(spacing: theme.metrics.gap) {
            Button {
                if editingReminder { resetReminderEditor() }
                else { editingReminder = true }
            } label: {
                HStack {
                    settingsItem(settings.text("提醒时间", "Reminder Time"), icon: "clock")
                    Spacer(minLength: theme.metrics.fine)
                    Text(verbatim: time)
                        .font(theme.type.font(.navigation, face: .number))
                        .foregroundStyle(theme.colors.accent)
                        .fixedSize()
                    Image(systemName: editingReminder ? "chevron.up" : theme.icons.close)
                        .font(theme.type.symbol(size: 12, weight: .semibold))
                        .foregroundStyle(theme.colors.secondary)
                }
                .frame(minHeight: theme.metrics.hit)
                .contentShape(Rectangle())
            }
            .buttonStyle(SunTzuKeyStyle(.content))
            .accessibilityValue(time)
            .accessibilityIdentifier("settings.dailyReminderTime")

            if editingReminder {
                HStack(alignment: .top, spacing: theme.metrics.gap) {
                    timeDial(settings.text("小时", "Hours"), id: "hour", value: $reminderTime.hour, maximum: 23)
                    timeDial(settings.text("分钟", "Minutes"), id: "minute", value: $reminderTime.minute, maximum: 59)
                }
                .padding(theme.metrics.gap)
                .sunTzuSurface(.inset, radius: theme.metrics.compactCardRadius)
                HStack(spacing: theme.metrics.gap) {
                    Button(action: resetReminderEditor) {
                        Text(settings.text("取消", "Cancel")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SunTzuKeyStyle())
                    .accessibilityIdentifier("reminder.cancel")
                    Button(action: saveReminderTime) {
                        Text(settings.text("确定", "Confirm")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SunTzuKeyStyle(.primary))
                    .accessibilityIdentifier("reminder.confirm")
                }
                .padding(.bottom, theme.metrics.small)
            }
        }
    }

    private func timeDial(_ title: String, id: String, value: Binding<Int>, maximum: Int) -> some View {
        VStack(spacing: theme.metrics.tight) {
            GeometryReader { proxy in
                SunTzuDial(title, value: value, in: 0...maximum, twoDigits: true)
                    .transformEnvironment(\.sunTzuTheme) { $0.metrics.dialSize = proxy.size.width }
                    .accessibilityIdentifier("reminder." + id)
            }
            .aspectRatio(1, contentMode: .fit)
            HStack(spacing: 0) {
                timeStep(title, id: id, value: value, delta: -1, maximum: maximum)
                Text(title).font(theme.type.action)
                    .foregroundStyle(theme.colors.ink)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity)
                timeStep(title, id: id, value: value, delta: 1, maximum: maximum)
            }
        }
        .frame(maxWidth: theme.metrics.dialSize)
    }

    private func timeStep(_ title: String, id: String, value: Binding<Int>, delta: Int, maximum: Int) -> some View {
        let next = value.wrappedValue + delta
        let symbol = delta > 0 ? "plus" : "minus"
        return Button {
            value.wrappedValue = next
        } label: {
            Image(systemName: symbol)
                .font(theme.type.symbol(size: 16))
                .frame(width: 36, height: 36)
                .sunTzuSurface(.raised, radius: 18)
                .frame(width: theme.metrics.hit, height: theme.metrics.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(SunTzuKeyStyle(.content))
        .foregroundStyle(theme.colors.accent)
        .disabled(!(0...maximum).contains(next))
        .accessibilityLabel((delta > 0 ? settings.text("增加", "Increase ") : settings.text("减少", "Decrease ")) + title)
        .accessibilityIdentifier("reminder." + id + "." + symbol)
    }

    private var currentLanguageName: String {
        switch settings.languagePreference {
        case .system: settings.text("跟随系统", "System")
        case .chinese: "简体中文"
        case .traditionalChinese: "繁體中文"
        case .english: "English"
        }
    }

    private var languageSection: some View {
        let title = settings.text("显示语言", "Display Language")
        return SettingsCard(title: settings.text("语言", "Language")) {
            HStack {
                settingsItem(title, icon: theme.icons.language)
                Spacer()
                Menu {
                    Picker(title, selection: $settings.languagePreference) {
                        Label(settings.text("跟随系统", "System"), systemImage: theme.icons.language)
                            .tag(ContentLanguagePreference.system)
                        Label("简体中文", systemImage: theme.icons.chinese)
                            .font(theme.type.font(.text, face: .chinese)).tag(ContentLanguagePreference.chinese)
                        Label("繁體中文", systemImage: theme.icons.chinese)
                            .font(theme.type.font(.text, face: .chinese)).tag(ContentLanguagePreference.traditionalChinese)
                        Label("English", systemImage: theme.icons.english)
                            .font(theme.type.font(.text, face: .english)).tag(ContentLanguagePreference.english)
                    }
                } label: {
                    HStack(spacing: theme.metrics.tight) {
                        Text(currentLanguageName).font(theme.type.caption)
                        Image(systemName: "chevron.up.chevron.down").font(theme.type.symbol(size: 12))
                    }
                    .foregroundStyle(theme.colors.secondary)
                    .frame(minWidth: theme.metrics.hit, minHeight: theme.metrics.hit)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SunTzuKeyStyle(horizontalInset: theme.metrics.gap))
                .accessibilityLabel(title)
                .accessibilityValue(currentLanguageName)
                .accessibilityIdentifier("settings.language")
            }
            .padding(.vertical, theme.metrics.small)

            SunTzuNote(settings.text("一键切换简中、繁中或英文，桌面和锁屏小组件同步生效。",
                                     "Switch languages across the app, Home Screen widgets, and Lock Screen widgets."))
        }
    }

    private var version: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "\(version) (\(build))"
    }

    private var widgetSettingsSection: some View {
        SettingsCard(title: settings.text("桌面小组件", "Home Screen Widgets")) {
            if !settings.hasFullAccess {
                widgetComparisonCard
                    .padding(.bottom, theme.metrics.small)
                settingsDivider
            }
            widgetDisplayToggle("每日换插画", "Daily Artwork", icon: "photo.on.rectangle", preference: "daily_artwork", isOn: $usesDailyArtwork)
            settingsDivider
            widgetDisplayToggle("每日换金句", "Daily Quote", icon: "quote.bubble", preference: "daily_quote", isOn: $usesDailyQuote)
            if !settings.hasFullAccess {
                widgetUnlockBanner
            }
        }
    }

    private func requestWidgetUnlock(apply: (() -> Void)? = nil) {
        widgetPaywallSource = .widget
        pendingWidgetChange = apply
        showsPaywall = true
    }

    private var widgetUnlockBanner: some View {
        Button { requestWidgetUnlock() } label: {
            HStack(spacing: theme.metrics.small) {
                Image(systemName: theme.icons.crown).font(theme.type.symbol(size: 15))
                VStack(alignment: .leading, spacing: theme.metrics.fine) {
                    Text(settings.text("免费版仅显示固定插画和金句", "Free widgets show a fixed illustration and quote."))
                        .foregroundStyle(theme.colors.secondary)
                    Text(settings.text("永久解锁，每日自动换插画和对应金句",
                                       "Unlock for life to get new artwork and its matching quote every day."))
                        .fontWeight(.semibold)
                }
                .font(theme.type.note)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: theme.icons.more).font(theme.type.symbol(size: 12, weight: .semibold))
            }
            .foregroundStyle(theme.colors.accent)
            .padding(.vertical, theme.metrics.tight)
            .contentShape(Rectangle())
        }
        .buttonStyle(SunTzuKeyStyle(.content))
        .accessibilityIdentifier("settings.widget.unlock")
    }

    private func settingsItem(
        _ title: String, icon: String, value: String? = nil, subtitle: String? = nil,
        highlighted: Bool = false, locked: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: theme.metrics.fine) {
            let row = SunTzuListRow(title, icon: icon, value: value)
                .foregroundStyle(highlighted ? theme.colors.accent : theme.colors.ink)
            if locked {
                let badge = Text(settings.text("永久解锁", "Full Access"))
                    .font(theme.type.label)
                    .foregroundStyle(theme.colors.accent)
                    .padding(.horizontal, theme.metrics.small)
                    .padding(.vertical, theme.metrics.tiny)
                    .background(theme.colors.accent.opacity(theme.list.badgeOpacity), in: Capsule())
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: theme.metrics.small) {
                        row
                        badge
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: theme.metrics.fine) {
                        row
                        badge
                    }
                    .padding(.vertical, theme.metrics.fine)
                }
            } else {
                row
            }
            if let subtitle {
                SunTzuNote(subtitle)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(minHeight: theme.metrics.hit + theme.metrics.fine)
    }

    private var widgetComparisonCard: some View {
        let locale = Locale(identifier: settings.languageCode)
        let todayDate = (try? CalendarDate.localDate()) ?? (try! CalendarDate(year: 2026, month: 1, day: 1))
        let page = DailyArtworkCatalog.page(for: todayDate) ?? DailyArtworkCatalog.pages.first
        return Button { requestWidgetUnlock() } label: {
            HStack(spacing: theme.metrics.gap) {
                if let page {
                    widgetCompareTile(
                        page: page,
                        date: todayDate,
                        display: .init().resolved(hasFullAccess: false, languageCode: settings.languageCode),
                        caption: settings.text("免费 · 固定图文", "Free · Fixed Art & Quote"),
                        highlighted: false
                    )
                    widgetCompareTile(
                        page: page,
                        date: todayDate,
                        display: .init().resolved(hasFullAccess: true, languageCode: settings.languageCode),
                        caption: settings.text("永久解锁 · 每日换图文", "Full · Daily Art & Quote"),
                        highlighted: true
                    )
                }
            }
            .padding(.vertical, theme.metrics.fine)
            .environment(\.locale, locale)
        }
        .buttonStyle(SunTzuKeyStyle(.content))
        .accessibilityIdentifier("settings.widget.compare")
        .accessibilityLabel(settings.text("对比免费版固定的《美人计》插画和金句与永久解锁后每日更换的插画和金句", "Compare the fixed Beauty Stratagem artwork and quote with daily artwork and quotes after unlocking"))
    }

    private func widgetCompareTile(
        page: ArtworkPage,
        date: CalendarDate,
        display: DesktopWidgetDisplayPreferences,
        caption: String,
        highlighted: Bool
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.metrics.keyRadius, style: .continuous)
        return VStack(spacing: theme.metrics.tight) {
            ArtworkWidgetView(page: page, date: date, family: .systemSmall, display: display,
                              previewArtwork: highlighted ? DailyArtworkCatalog.page(contentID: "Q135") : nil)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(shape)
                .overlay {
                    if !highlighted {
                        shape.strokeBorder(theme.colors.separator, lineWidth: theme.metrics.hairline)
                    }
                }
            Text(caption)
                .font(theme.type.label)
                .foregroundStyle(highlighted ? theme.colors.accent : theme.colors.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
    }

    private func widgetGuideLink(_ guide: WidgetSetupGuide) -> some View {
        NavigationLink {
            WidgetSetupGuideView(guide: guide)
                .calendarScreen("widget_guide")
        } label: {
            settingsLinkLabel(settings.text(guide.title, guide.englishTitle), icon: guide.icon)
        }
    }

    private func widgetDisplayToggle(_ chinese: String, _ english: String, icon: String, preference: String, isOn: Binding<Bool>) -> some View {
        return Toggle(isOn: Binding(
            get: { settings.hasFullAccess && isOn.wrappedValue },
            set: { value in
                let apply = {
                    isOn.wrappedValue = value
                    WidgetCenter.shared.reloadTimelines(ofKind: DesktopWidgetDisplayPreferences.widgetKind)
                    CalendarEvent.preference.log(["display_option": preference, "enabled": value ? "yes" : "no"])
                }
                if settings.hasFullAccess {
                    apply()
                } else if value {
                    requestWidgetUnlock(apply: apply)
                }
            }
        )) {
            settingsItem(settings.text(chinese, english), icon: icon, locked: !settings.hasFullAccess)
        }
        .accessibilityIdentifier("settings.widget." + preference)
    }

    private enum AppearanceIcon: String, CaseIterable {
        case classic = "Chinese", tiger = "Tiger", landscape = "Landscape", bamboo = "Bamboo"

        var alternateName: String? { self == .classic ? nil : "AppIcon" + rawValue }

        func title(in locale: Locale) -> String {
            switch self {
            case .classic: locale.calendarText("经典朱红", "Classic")
            case .tiger: locale.calendarText("朱砂兵符", "Tiger Seal")
            case .landscape: locale.calendarText("宣纸山河", "Ink Peaks")
            case .bamboo: locale.calendarText("玄金兵书", "Gold Scroll")
            }
        }
    }

    private var appearanceIconSection: some View {
        let supported = UIApplication.shared.supportsAlternateIcons
        let columns = dynamicTypeSize.isAccessibilitySize ? 2 : 4
        return SettingsCard(title: settings.text("外观图标", "App Icons")) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: theme.metrics.fine, alignment: .top), count: columns), spacing: theme.metrics.inset) {
                ForEach(AppearanceIcon.allCases, id: \.self) { icon in
                    iconButton(icon)
                }
            }
            .disabled(!supported || changingIcon)
            .padding(.vertical, theme.metrics.regular)
            .alert(settings.text("图标切换失败，请稍后重试。", "Couldn’t change the app icon. Please try again."),
                   isPresented: $iconChangeFailed) {
                Button(settings.text("好", "OK"), role: .cancel) {}
            }

            if !supported {
                SunTzuNote(settings.text("当前设备不支持切换图标。", "This device doesn’t support alternate app icons."))
            } else if !settings.hasFullAccess {
                SunTzuNote(settings.text("永久解锁后，可在 4 款 App 图标间自由切换。",
                                         "Unlock Full Access to switch between all four app icons."))
            }
        }
    }

    private func iconButton(_ icon: AppearanceIcon) -> some View {
        let selected = currentIconName == icon.alternateName
        let locked = icon != .classic && !settings.hasFullAccess
        let title = icon.title(in: Locale(identifier: settings.languageCode))
        let shape = RoundedRectangle(cornerRadius: theme.metrics.keyRadius, style: .continuous)
        return Button {
            if locked {
                pendingIcon = icon
                showsPaywall = true
            } else {
                applyIcon(icon)
            }
        } label: {
            VStack(spacing: theme.metrics.small) {
                Image("IconPreview" + icon.rawValue)
                    .resizable()
                    .frame(width: 50, height: 50)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(theme.colors.selected, lineWidth: selected ? theme.metrics.tiny : 0))
                    .sunTzuSurface(.raised, radius: theme.metrics.keyRadius)
                    .overlay(alignment: .topTrailing) {
                        if selected || locked {
                            Image(systemName: selected ? theme.icons.check : theme.icons.locked)
                                .font(theme.type.symbol(size: 10, weight: .bold))
                                .foregroundStyle(theme.colors.onPrimary)
                                .frame(width: theme.metrics.gutter, height: theme.metrics.gutter)
                                .background(selected ? theme.colors.selected : theme.colors.accent.opacity(0.88), in: Circle())
                                .offset(x: theme.metrics.fine, y: -theme.metrics.fine)
                        }
                    }
                Text(title)
                    .font(theme.type.label)
                    .foregroundStyle(selected ? theme.colors.selected : theme.colors.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(SunTzuKeyStyle(.content))
        .accessibilityLabel(title)
        .accessibilityValue(locked ? settings.text("需永久解锁", "Requires Full Access") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settings.icon." + icon.rawValue)
    }

    private func applyIcon(_ icon: AppearanceIcon) {
        let app = UIApplication.shared
        guard !changingIcon, app.supportsAlternateIcons, icon == .classic || settings.hasFullAccess,
              app.alternateIconName != icon.alternateName else { return }
        changingIcon = true
        Task { @MainActor in
            defer {
                currentIconName = app.alternateIconName
                changingIcon = false
            }
            do {
                try await app.setAlternateIconName(icon.alternateName)
            } catch {
                iconChangeFailed = true
            }
        }
    }

    private func finishSettingsChange() {
        let icon = pendingIcon
        pendingIcon = nil
        if let icon, settings.hasFullAccess { applyIcon(icon) }
        let change = pendingWidgetChange
        pendingWidgetChange = nil
        widgetPaywallSource = nil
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
        introduction: locale.calendarText("日期每天更新。免费版固定展示《美人计》插画和金句，永久解锁后可分别设置是否每日更换。", "The date updates daily. Free widgets show The Beauty Stratagem. With Full Access, artwork and quotes can update daily, independently."),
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

// Custom keys already draw a surface. Keep the system toolbar from adding a second one.
extension ToolbarContent {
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
    @State private var usesDailyArtwork = true
    @State private var usesDailyQuote = true
    private var display: DesktopWidgetDisplayPreferences {
        .init(showsDate: showsDate, showsLunarDate: showsLunar, usesDailyQuote: usesDailyQuote,
              usesDailyArtwork: usesDailyArtwork)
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
            Toggle(locale.calendarText("每日换插画", "Daily Artwork"), isOn: $usesDailyArtwork)
            Toggle(locale.calendarText("每日换金句", "Daily Quote"), isOn: $usesDailyQuote)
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
