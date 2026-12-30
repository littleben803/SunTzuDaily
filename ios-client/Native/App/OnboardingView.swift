import SwiftUI
import WidgetKit
import SunTzuDailyCore

private struct FullAccessBenefit: Identifiable {
    let titleZh: String
    let detailZh: String
    let titleEn: String
    let detailEn: String
    let icon: Image
    var id: String { titleEn }

    static func all(_ icons: SunTzuTheme.Icons) -> [Self] {
        [
            FullAccessBenefit(
                titleZh: "366 天手绘日历与深度详解",
                detailZh: "全年任意翻阅，古义、今读与现代案例全览",
                titleEn: "366 Illustrated Daily Strategies",
                detailEn: "Browse any date with meanings, insights & modern cases",
                icon: Image(icons.calendarAsset)
            ),
            FullAccessBenefit(
                titleZh: "六大专题锦囊与无限收藏",
                detailZh: "每个专题前 2 策免费，解锁后畅读全部详解",
                titleEn: "Full Playbook & Unlimited Saves",
                detailEn: "First 2 strategies free per topic. Unlock all six topics.",
                icon: Image(systemName: icons.playbook)
            ),
            FullAccessBenefit(
                titleZh: "49 篇原创全彩兵法漫画",
                detailZh: "2,017 格画卷，演透《孙子兵法》与《三十六计》",
                titleEn: "49 Original Full-Color Comics",
                detailEn: "2,017 panels bringing The Art of War & 36 Stratagems to life",
                icon: Image(icons.bookAsset)
            ),
            FullAccessBenefit(
                titleZh: "366 张高清壁纸与进阶日签",
                detailZh: "无限导出高清壁纸、全部日签模板并隐藏推广水印",
                titleEn: "366 HD Wallpapers & Card Styles",
                detailEn: "Unlimited HD wallpapers, all share templates & clean footer",
                icon: Image(icons.wallpaperAsset)
            ),
            FullAccessBenefit(
                titleZh: "桌面小组件每日换插画和金句",
                detailZh: "插画和金句可分别设置，固定展示或每日更换",
                titleEn: "Daily Widget Art & Quotes",
                detailEn: "Choose daily updates for artwork, quotes, or both",
                icon: Image(icons.settingsAsset)
            ),
            FullAccessBenefit(
                titleZh: "自由切换 App 图标",
                detailZh: "解锁朱砂兵符、宣纸山河、玄金兵书",
                titleEn: "Switch App Icons",
                detailEn: "Unlock Tiger Seal, Ink Peaks, and Gold Scroll",
                icon: Image(systemName: "square.grid.2x2")
            )
        ]
    }
}

import UIKit

struct OnboardingView: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary
    private var reduceMotion: Bool { theme.reduceMotion }
    private enum Step: Int, CaseIterable {
        case widget, reading, comic, wallpaper, fullAccess
        var event: String { self == .fullAccess ? "full_access" : String(describing: self) }
    }

    @State private var page: Step
    @State private var hingeIsOpen = false
    private var usesTabletPreview: Bool { UIDevice.current.userInterfaceIdiom == .pad || hingeIsOpen }
    @State private var finished = false
    private var step: String { page.event }
    @State private var detail: ArtworkPage?
    @State private var family: WidgetFamily = .systemMedium
    @State private var artworkOnly = false
    let onPresented: () -> Void
    let onFinished: () -> Void

    init(initialPage: Int = 0, onPresented: @escaping () -> Void, onFinished: @escaping () -> Void) {
        _page = State(initialValue: Step(rawValue: min(Step.fullAccess.rawValue, max(0, initialPage))) ?? .widget)
        self.onPresented = onPresented
        self.onFinished = onFinished
    }

    private var canLeave: Bool { !settings.isStoreOperationInProgress || settings.isRestoringFullAccess }
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let wide = hingeIsOpen || (usesTabletPreview && geometry.size.width >= 700)
                VStack(spacing: 0) {
                    navigation
                    if page == .fullAccess {
                        OnboardingFullAccessPage(hasOpenHinge: hingeIsOpen, onFinished: finish)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .simultaneousGesture(DragGesture(minimumDistance: 35).onEnded { value in
                                guard value.translation.width > 35,
                                      value.translation.width > abs(value.translation.height) * 1.4 else { return }
                                move(to: Step.wallpaper.rawValue)
                            })
                    } else {
                        Introduction(
                            page: page, size: geometry.size, wide: wide, tablet: usesTabletPreview,
                            detail: $detail, family: $family, artworkOnly: $artworkOnly, move: move
                        )
                        .id("\(page)-\(settings.languageCode)")
                    }
                }
                .frame(maxWidth: wide || page == .fullAccess ? theme.onboarding.pageWidth * 2 : theme.onboarding.pageWidth)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background {
                if #available(iOS 27.1, *) {
                    DuoHingeObserver { hingeIsOpen = $0 }
                        .allowsHitTesting(false)
                }
            }
            .background { OnboardingPaper() }
            .toolbar(.hidden, for: .navigationBar)
            .tint(theme.colors.emphasis)
        }
        .preferredColorScheme(theme.navigation.scheme)
        .environment(\.locale, Locale(identifier: settings.languageCode))
        .calendarScreen("onboarding", visible: page != .fullAccess)
        .onChange(of: page, initial: true) { _, _ in CalendarEvent.onboardingStep.log(["step": step]) }
        .sheet(item: $detail) { sample in
            OnboardingReading(page: sample)
                .environment(\.locale, Locale(identifier: settings.languageCode))
        }
        .onAppear(perform: onPresented)
    }

    private func finish(_ reason: String) {
        guard !finished else { return }
        finished = true
        let event: CalendarEvent = reason == "skip" ? .onboardingSkipped : .onboardingCompleted
        event.log(["step": step, "exit_reason": reason])
        onFinished()
    }

    private var navigation: some View {
        HStack {
            Button { move(to: page.rawValue - 1) } label: {
                Image(systemName: theme.icons.back).frame(width: theme.metrics.hit, height: theme.metrics.hit)
            }
            .buttonStyle(SunTzuKeyStyle())
            .opacity(page == .widget ? 0 : 1)
            .disabled(page == .widget || !canLeave)
            .accessibilityLabel(settings.text("上一页", "Previous Page"))
            .accessibilityIdentifier("onboarding.back")
            Spacer()
            if page != .fullAccess {
                Button { finish("skip") } label: {
                    Text(settings.text("跳过", "Skip"))
                        .font(theme.type.caption)
                        .foregroundStyle(theme.colors.secondary)
                        .frame(minWidth: theme.onboarding.skipWidth, minHeight: theme.metrics.hit)
                }
                .buttonStyle(SunTzuKeyStyle())
                .disabled(!canLeave)
                .accessibilityIdentifier("onboarding.skip")
            }
        }
        .foregroundStyle(theme.colors.ink)
        .padding(.horizontal, theme.metrics.gap)
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
    }

    private func move(to next: Int) {
        guard let target = Step(rawValue: next), canLeave else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: theme.motion.snapDuration)) {
            page = target
        }
    }

    private struct Introduction: View {
        @Environment(\.sunTzuTheme) private var theme
        @EnvironmentObject private var settings: AppSettingsLibrary
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize

        let page: Step
        let size: CGSize
        let wide: Bool
        let tablet: Bool
        @Binding var detail: ArtworkPage?
        @Binding var family: WidgetFamily
        @Binding var artworkOnly: Bool
        let move: (Int) -> Void

        var body: some View {
            let split = wide && size.width > size.height && !dynamicTypeSize.isAccessibilitySize
            let heading = Heading(page: page)
            let preview = Preview(page: page, tablet: tablet, detail: $detail, family: family,
                                  artworkOnly: artworkOnly, move: move)
            let controls = Controls(page: page, family: $family, artworkOnly: $artworkOnly)
            return VStack(spacing: theme.metrics.gap) {
                // Keep the gesture area out of the scroll view at normal text sizes.
                if dynamicTypeSize.isAccessibilitySize || size.height < 520 {
                    ScrollView {
                        VStack(spacing: theme.metrics.margin) {
                            heading
                            preview.frame(height: min(size.width * 1.35, 430))
                            controls
                        }
                        .padding(.vertical, theme.metrics.small)
                    }
                } else {
                    if split {
                        HStack(spacing: theme.metrics.padding) {
                            heading.frame(maxWidth: 340)
                            preview
                        }
                    } else {
                        heading
                        preview
                    }
                    controls
                }
                SunTzuPageIndicator(page: page.rawValue, count: Step.allCases.count)
                Button { move(page.rawValue + 1) } label: {
                    Text(settings.text("继续", "Continue"))
                        .font(theme.type.subtitle)
                        .foregroundStyle(theme.colors.onPrimary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .padding(.vertical, 2)
                        .background(theme.colors.emphasis, in: RoundedRectangle(cornerRadius: theme.metrics.compactCardRadius))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.next")
                .frame(maxWidth: theme.onboarding.footerWidth)
                .padding(.horizontal, theme.metrics.gap)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, wide ? theme.onboarding.wideInset : theme.metrics.gap)
            .padding(.bottom, theme.metrics.gap)
            .foregroundStyle(theme.colors.ink)
        }
    }

    private struct Heading: View {
        @Environment(\.sunTzuTheme) private var theme
        @EnvironmentObject private var settings: AppSettingsLibrary
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize
        let page: Step

        var body: some View {
            let copy: (String, String) = switch page {
            case .widget:
                (settings.text("桌面小组件", "Home Screen Widgets"),
                 settings.text("永久解锁后，插画和金句每日自动更换", "Unlock daily artwork and quotes for your widgets."))
            case .reading:
                (settings.text("今日卡片", "Today’s Card"),
                 settings.text("读懂古义，看兵法如何用在今天", "See how an ancient strategy applies today."))
            case .comic:
                (settings.text("原创漫画", "Original Comics"),
                 settings.text("49 篇全彩漫画，看计谋如何破局", "Explore 49 full-color stories of strategy."))
            case .wallpaper:
                (settings.text("壁纸", "Wallpapers"),
                 settings.text("366 幅手绘，挑一幅做壁纸", "Choose from 366 hand-drawn illustrations."))
            case .fullAccess: ("", "")
            }
            return VStack(spacing: theme.metrics.small) {
                Text(copy.0).font(theme.type.display)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("onboarding.heading")
                HStack(spacing: 8) {
                    if !dynamicTypeSize.isAccessibilitySize { rule }
                    Text(copy.1).font(theme.type.text)
                    if !dynamicTypeSize.isAccessibilitySize { rule }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }

        private var rule: some View {
            Rectangle().fill(theme.colors.emphasis).frame(width: 20, height: 1)
        }
    }

    private struct Preview: View {
        let page: Step
        let tablet: Bool
        @Binding var detail: ArtworkPage?
        let family: WidgetFamily
        let artworkOnly: Bool
        let move: (Int) -> Void

        var body: some View {
            Group {
                if page == .reading {
                    // Horizontal drags here belong exclusively to the cards.
                    OnboardingTodayCards(detail: $detail)
                } else {
                    Group {
                        switch page {
                        case .widget: WidgetIntroduction(family: family)
                        case .comic: ComicIntroduction()
                        case .wallpaper: WallpaperIntroduction(artworkOnly: artworkOnly, tablet: tablet)
                        default: EmptyView()
                        }
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(DragGesture(minimumDistance: 35).onEnded { value in
                        let delta = value.translation
                        guard abs(delta.width) > abs(delta.height) * 1.4 else { return }
                        move(page.rawValue + (delta.width < 0 ? 1 : -1))
                    })
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private struct Controls: View {
        @Environment(\.sunTzuTheme) private var theme
        @EnvironmentObject private var settings: AppSettingsLibrary
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize
        let page: Step
        @Binding var family: WidgetFamily
        @Binding var artworkOnly: Bool

        var body: some View {
            Group {
                switch page {
                case .widget:
                    selector {
                        choice(settings.text("小", "Small"), family == .systemSmall, "small") { family = .systemSmall }
                        choice(settings.text("中", "Medium"), family == .systemMedium, "medium") { family = .systemMedium }
                        choice(settings.text("大", "Large"), family == .systemLarge, "large") { family = .systemLarge }
                    }
                case .reading:
                    Text(settings.text("左右滑动换卡，上拉查看详情", "Swipe left or right to change cards.\nSwipe up for details."))
                case .comic:
                    Text(settings.text("2000+ 格原创漫画，带你读懂兵法", "Explore strategy in 2,000+ original panels."))
                        .multilineTextAlignment(.center)
                case .wallpaper:
                    selector {
                        choice(settings.text("原稿排版", "Original Layout"), !artworkOnly, "originalLayout") { artworkOnly = false }
                        choice(settings.text("仅插画", "Artwork Only"), artworkOnly, "artworkOnly") { artworkOnly = true }
                    }
                case .fullAccess: EmptyView()
                }
            }
            .font(theme.type.action)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: theme.onboarding.footerWidth, minHeight: theme.metrics.hit)
        }

        private func selector<Content: View>(@ViewBuilder content: () -> Content) -> some View {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
            return layout { content() }
                .padding(3)
                .background(theme.colors.highlight.opacity(0.25), in: RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(theme.colors.edge.opacity(0.55)))
                .frame(maxWidth: 350)
        }

        private func choice(_ label: String, _ selected: Bool, _ id: String, action: @escaping () -> Void) -> some View {
            Button {
                withAnimation(theme.reduceMotion ? nil : .easeInOut(duration: theme.motion.selectionDuration), action)
            } label: {
                Text(label).padding(.horizontal, 3)
                    .frame(maxWidth: .infinity, minHeight: theme.metrics.hit)
                    .foregroundStyle(selected ? theme.colors.onPrimary : theme.colors.ink)
                    .background(selected ? theme.colors.emphasis : .clear, in: Capsule())
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("onboarding.\(id)")
        }
    }
}

private struct OnboardingCardFrame: ViewModifier {
    @Environment(\.sunTzuTheme) private var theme
    let front: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.metrics.cardRadius)
        content
            .clipShape(shape)
            .overlay(shape.strokeBorder(theme.colors.highlight, lineWidth: 2))
            .shadow(color: theme.colors.contact, radius: front ? 8 : 4, y: front ? 7 : 3)
    }
}

private struct WallpaperIntroduction: View {
    @Environment(\.displayScale) private var scale
    let artworkOnly: Bool
    let tablet: Bool

    var body: some View {
        Color.clear.aspectRatio(tablet ? 0.75 : 0.52, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    if let page = DailyArtworkCatalog.page(contentID: artworkOnly ? "Q006" : "Q358"),
                       let request = page.previewRequest(size: proxy.size, scale: scale) {
                        ArtworkImageView(request) { bitmap in
                            ArtworkWallpaperCanvas(page: page, image: bitmap?.image, showsQuote: !artworkOnly)
                        }
                    }
                }
            }
            .modifier(OnboardingCardFrame(front: true))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct WidgetIntroduction: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @State private var beach: UIImage?
    let family: WidgetFamily

    private var art: SunTzuTheme.Illustration { theme.onboarding.illustration }

    var body: some View {
        // The 601 × 1300 transparent shell has a 546 px wide opening.
        ZStack {
            RoundedRectangle(cornerRadius: 94, style: .continuous)
                .fill(art.dark)
                .frame(width: 574, height: 1270)
            OnboardingDesktop(family: family, beach: beach)
                .frame(width: 390, height: 878)
                .clipShape(RoundedRectangle(cornerRadius: 58, style: .continuous))
                .scaleEffect(546.0 / 390)
            Image(art.shell).resizable().frame(width: 601, height: 1300)
        }
        .frame(width: 601, height: 1300)
        .modifier(OnboardingScale(width: 601, height: 1300))
        .sunTzuShadow(art.phoneShadow, color: art.dark)
        .task {
            if beach == nil, let asset = NSDataAsset(name: "IntroBeach") {
                beach = UIImage(data: asset.data)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(locale.calendarText("桌面小组件预览", "Home Screen widget preview"))
    }
}

private struct OnboardingDesktop: View {
    @Environment(\.sunTzuTheme) private var theme
    let family: WidgetFamily
    let beach: UIImage?

    private var art: SunTzuTheme.Illustration { theme.onboarding.illustration }

    // All sizes use the same four-column Home Screen grid. Two cells span a square widget.
    private let cell: CGFloat = 70
    private let gap: CGFloat = 18
    private var square: CGFloat { cell * 2 + gap }
    private var row: CGFloat { square * 2 + gap }

    var body: some View {
        VStack(spacing: 0) {
            statusBar.padding(.top, 12)
            VStack(spacing: 36) {
                icons([.photos, .camera, .weather, .calendar])
                if family == .systemLarge {
                    sample("Q181", .systemLarge, row, 350)
                } else {
                    if family == .systemMedium {
                        sample("Q010", .systemMedium, row, square)
                    }
                    HStack(spacing: gap) {
                        if family == .systemMedium {
                            sample("Q155", .systemSmall, square, square)
                        }
                        VStack(spacing: square - 120) {
                            icons([.mail, .maps])
                            icons([.notes, .clock])
                        }
                        if family == .systemSmall {
                            sample("Q168", .systemSmall, square, square)
                        }
                    }
                }
            }
            .padding(.top, 46)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(0..<3) { index in
                    Circle().fill(art.light.opacity(index == 0 ? 1 : 0.5)).frame(width: 7, height: 7)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(art.dark.opacity(0.17), in: Capsule())
            .padding(.bottom, 20)
            icons([.phone, .safari, .messages, .music])
                .frame(width: 358, height: 94)
                .background(art.dock, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
            Capsule().fill(art.dark.opacity(0.8))
                .frame(width: 130, height: 5)
                .padding(.top, 15).padding(.bottom, 9)
        }
        .frame(width: 390, height: 878)
        .background {
            if let beach {
                Image(uiImage: beach).resizable().scaledToFill()
            } else {
                theme.colors.shadow
            }
        }
    }

    private var statusBar: some View {
        HStack {
            Text(verbatim: "9:41").font(theme.type.canvasNumber(size: art.statusTime))
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: art.cellular)
                Image(systemName: art.wifi)
                Image(systemName: art.battery)
            }
            .font(theme.type.symbol(size: art.statusIcon, weight: .semibold))
        }
        .foregroundStyle(art.light)
        .frame(width: 304, height: 34)
        .overlay(Capsule().fill(art.dark).frame(width: 116, height: 34))
    }

    private func icons(_ icons: [HomeIcon]) -> some View {
        HStack(spacing: gap) {
            ForEach(icons, id: \.self) { icon in
                HomeIconFace(icon: icon).frame(width: cell)
            }
        }
    }

    private func sample(_ id: String, _ family: WidgetFamily, _ w: CGFloat, _ h: CGFloat) -> some View {
        OnboardingWidgetSample(id: id, family: family, width: w, height: h)
    }
}

private struct OnboardingWidgetSample: View {
    @Environment(\.sunTzuTheme) private var theme
    let id: String
    let family: WidgetFamily
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        if let page = DailyArtworkCatalog.page(contentID: id),
           let date = try? CalendarDate(year: 2026, month: page.month, day: page.day) {
            ArtworkWidgetView(page: page, date: date, family: family,
                              display: .init(usesDailyQuote: family != .systemMedium,
                                             usesDailyArtwork: family != .systemMedium))
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: theme.onboarding.widgetRadius))
                .overlay(RoundedRectangle(cornerRadius: theme.onboarding.widgetRadius).strokeBorder(theme.colors.highlight, lineWidth: 2))
                .sunTzuShadow(theme.onboarding.illustration.widgetShadow, color: theme.colors.ink)
        }
    }
}

private struct ComicIntroduction: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @State private var images: [String: UIImage] = [:]
    private let panels = ["s121", "s122", "s123"]

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width, max(0, proxy.size.height - 16) * 2 / 3)
            VStack(spacing: 8) {
                ForEach(panels, id: \.self) { id in
                    ZStack {
                        theme.colors.paper
                        if let image = images[id] {
                            Image(uiImage: image).resizable().scaledToFit()
                        }
                    }
                    .frame(width: width, height: width / 2)
                    .overlay(Rectangle().strokeBorder(theme.colors.ink, lineWidth: 1.5))
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isImage)
                    .accessibilityLabel(caption(id))
                    .accessibilityIdentifier("onboarding.comic.\(id)")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            for id in panels where images[id] == nil {
                guard !Task.isCancelled else { return }
                images[id] = StrategyComics.artwork(id)
                await Task.yield()
            }
        }
    }

    private func caption(_ id: String) -> String {
        switch id {
        case "s121": locale.calendarText("月下探营", "Scouting by moonlight")
        case "s122": locale.calendarText("奇兵突降", "A surprise attack")
        default: locale.calendarText("帐中谋划", "Planning the route")
        }
    }
}

private enum HomeIcon: String {
    case mail = "Mail", calendar = "Calendar", photos = "Photos", camera = "Camera"
    case maps = "Maps", clock = "Clock", weather = "Weather", notes = "Notes"
    case phone = "Phone", safari = "Safari", messages = "Messages", music = "Music"
}

private struct HomeIconFace: View {
    private var art: SunTzuTheme.Illustration { theme.onboarding.illustration }
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    let icon: HomeIcon

    var body: some View {
        ZStack {
            switch icon {
            case .mail:
                gradient(art.blue, art.cyan)
                Image(systemName: art.envelope).font(theme.type.symbol(size: art.appGlyph)).foregroundStyle(art.light)
            case .calendar:
                art.light
                VStack(spacing: -2) {
                    Text(locale.calendarIsChinese ? "星期三" : "WED").font(theme.type.canvas(size: art.dayLabel)).foregroundStyle(art.red)
                    Text(verbatim: "4").font(theme.type.canvasNumber(size: art.dayNumber)).foregroundStyle(art.dark)
                }
            case .photos:
                art.light
                let petals = art.petals
                ForEach(petals.indices, id: \.self) { i in
                    Capsule().fill(petals[i].opacity(art.petalOpacity)).frame(width: 13, height: 23)
                        .offset(y: -13).rotationEffect(.degrees(Double(i) * 45))
                }
            case .camera:
                gradient(art.cameraTop, art.cameraBottom)
                Image(systemName: art.camera).font(theme.type.symbol(size: art.cameraGlyph)).foregroundStyle(art.dark)
                Circle().fill(art.lens).frame(width: 13, height: 13).offset(y: 1)
                Circle().fill(art.pupil).frame(width: 9, height: 9).offset(y: 1)
            case .maps:
                art.map
                Rectangle().fill(art.cyan).frame(width: 18).rotationEffect(.degrees(-28)).offset(x: 15)
                Rectangle().fill(art.light).frame(height: 9).rotationEffect(.degrees(-33))
                Rectangle().fill(art.yellow).frame(height: 5).rotationEffect(.degrees(-33))
                Circle().fill(art.light).frame(width: 30, height: 30)
                Image(systemName: art.location).font(theme.type.symbol(size: art.locationGlyph)).foregroundStyle(art.blue)
            case .clock:
                art.dark
                Circle().fill(art.light).frame(width: 52, height: 52)
                ForEach(1...12, id: \.self) { h in
                    let angle = Double(h) * .pi / 6
                    Text(verbatim: String(h)).font(theme.type.canvasNumber(size: art.dialNumber)).foregroundStyle(art.dark)
                        .offset(x: 21 * sin(angle), y: -21 * cos(angle))
                }
                hand(art.dark, length: 13, degrees: 290)
                hand(art.dark, length: 18, degrees: 244)
                hand(art.orange, length: 20, degrees: 20)
            case .weather:
                gradient(art.blue, art.cyan)
                Circle().fill(art.yellow).frame(width: 24, height: 24).offset(x: 8, y: -6)
                Image(systemName: art.cloud).font(theme.type.symbol(size: art.weatherGlyph)).foregroundStyle(art.light).offset(x: -3, y: 3)
            case .notes:
                art.light
                VStack(spacing: 0) {
                    gradient(art.yellow, art.orange).frame(height: 18)
                    ForEach(0..<4) { _ in art.rule.frame(height: 1).padding(.top, 7) }
                    Spacer(minLength: 0)
                }
            case .safari:
                art.light
                Circle().fill(LinearGradient(colors: [art.cyan, art.blue], startPoint: .top, endPoint: .bottom))
                    .frame(width: 52, height: 52)
                ForEach(0..<36) { i in
                    Rectangle().fill(art.light).frame(width: 0.9, height: i.isMultiple(of: 3) ? 4 : 2)
                        .offset(y: -23).rotationEffect(.degrees(Double(i) * 10))
                }
                Canvas { context, size in
                    for (tip, color) in [(CGPoint(x: 25, y: 0), art.red), (CGPoint(x: 0, y: 35), art.light)] {
                        var pointer = Path()
                        pointer.move(to: tip); pointer.addLine(to: CGPoint(x: 9, y: 15))
                        pointer.addLine(to: CGPoint(x: 16, y: 20)); pointer.closeSubpath()
                        context.fill(pointer, with: .color(color))
                    }
                }.frame(width: 25, height: 35)
            case .phone, .messages:
                gradient(art.phoneTop, art.phoneBottom)
                Image(systemName: icon == .phone ? art.phone : art.message)
                    .font(theme.type.symbol(size: art.appGlyph)).foregroundStyle(art.light)
            case .music:
                gradient(art.musicTop, art.musicBottom)
                Path { note in
                    note.move(to: CGPoint(x: 20, y: 17))
                    note.addLine(to: CGPoint(x: 44, y: 11))
                    note.addLine(to: CGPoint(x: 44, y: 38))
                    note.addLine(to: CGPoint(x: 40, y: 39))
                    note.addLine(to: CGPoint(x: 40, y: 20))
                    note.addLine(to: CGPoint(x: 24, y: 24))
                    note.addLine(to: CGPoint(x: 24, y: 43))
                    note.addLine(to: CGPoint(x: 20, y: 44))
                    note.closeSubpath()
                    note.addEllipse(in: CGRect(x: 11, y: 38, width: 13, height: 10))
                    note.addEllipse(in: CGRect(x: 31, y: 33, width: 13, height: 10))
                }
                .fill(art.light)
                .frame(width: 60, height: 60)
            }
        }
        .frame(width: 60, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: art.iconRadius, style: .continuous))
    }

    private func gradient(_ top: Color, _ bottom: Color) -> LinearGradient {
        LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }

    private func hand(_ color: Color, length: CGFloat, degrees: Double) -> some View {
        Capsule().fill(color).frame(width: color == art.orange ? 1 : 1.8, height: length)
            .offset(y: -length / 2).rotationEffect(.degrees(degrees))
    }
}

// Lay out the real UI at its native point size, then fit the complete preview layer.
private struct OnboardingScale: ViewModifier {
    let width: CGFloat
    let height: CGFloat

    func body(content: Content) -> some View {
        Color.clear.aspectRatio(width / height, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    content.frame(width: width, height: height)
                        .scaleEffect(proxy.size.width / width, anchor: .topLeading)
                }
            }
    }
}

private struct OnboardingTodayCards: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.displayScale) private var scale
    @State private var current = 1
    @GestureState private var drag = CGSize.zero
    @Binding var detail: ArtworkPage?
    private let ids = ["Q007", "Q050", "Q333"]

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width * 0.69, proxy.size.height * 0.52)
            let height = width * 1.8
            // Narrower side previews keep the subjects visible beside the front card.
            let sideWidth = width * 0.56
            let shift = min(width * 0.5, (proxy.size.width - sideWidth * 0.8) / 2 - height * 0.03)
            ZStack {
                ForEach(ids.indices, id: \.self) { index in
                    if let page = DailyArtworkCatalog.page(contentID: ids[index]) {
                        let side = (index - current + ids.count + 1) % ids.count - 1
                        let front = side == 0
                        let x = front && !theme.reduceMotion ? drag.width * 0.42 : 0
                        let y = front && !theme.reduceMotion ? max(-30, min(0, drag.height * 0.3)) : 0
                        card(page, size: CGSize(width: front ? width : sideWidth, height: height), front: front)
                            .scaleEffect(front ? 1 : 0.80)
                            .rotationEffect(.degrees(theme.reduceMotion ? 0 : Double(side) * 4))
                            .offset(x: CGFloat(side) * shift + x, y: y)
                            .zIndex(front ? 1 : 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(swipe(width: width))
            .onTapGesture { point in
                let x = point.x - proxy.size.width / 2
                if abs(x) <= width / 2 { expand() }
                else { change(x < 0 ? .previous : .next) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DailyArtworkCatalog.page(contentID: ids[current])?.strategy.localizedQuote(locale) ?? "")
            .accessibilityValue("\(current + 1) / \(ids.count)")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(locale.calendarText("查看详情", "Read details"))
            .accessibilityAction { expand() }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: change(.next)
                case .decrement: change(.previous)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("onboarding.today.detail")
        }
    }

    private func card(_ page: ArtworkPage, size: CGSize, front: Bool) -> some View {
        ZStack {
            theme.colors.paper
            if let request = page.previewRequest(size: size, scale: scale) {
                ArtworkImageView(request) { bitmap in
                    ArtworkWallpaperCanvas(page: page, image: bitmap?.image, showsQuote: front)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .top) {
            if front {
                LinearGradient(colors: [theme.colors.paper.opacity(0.75), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: size.height * 0.25)
            }
        }
        .overlay(alignment: .topLeading) {
            if front, let date = try? CalendarDate(year: 2026, month: page.month, day: page.day) {
                HStack(spacing: size.width * 0.04) {
                    Text(verbatim: String(format: "%02d", page.day))
                        .font(theme.type.canvasNumber(size: size.width * theme.onboarding.dateRatio))
                    Text(verbatim: date.displayDate(locale: locale, template: "MMMM"))
                        .font(theme.type.canvas(size: size.width * 0.075))
                }
                .foregroundStyle(theme.colors.date)
                .sunTzuTextHalo(theme.onboarding.illustration.dateHalo, color: theme.colors.highlight)
                .padding(size.width * 0.06)
            }
        }
        .modifier(OnboardingCardFrame(front: front))
    }

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: theme.motion.lockDistance)
            .updating($drag) { value, state, _ in
                if abs(value.translation.width) > abs(value.translation.height) {
                    state = CGSize(width: value.translation.width, height: 0)
                } else {
                    state = CGSize(width: 0, height: value.translation.height)
                }
            }
            .onEnded { value in
                let motion = theme.motion
                switch motion.result(axis: motion.axis(for: value.translation), delta: value.translation,
                                     velocityX: value.velocity.width, width: width) {
                case .change(let direction): change(direction)
                case .expand: expand()
                case .returnToStack: break
                }
            }
    }

    private func change(_ direction: SunTzuInteraction.Direction) {
        withAnimation(theme.reduceMotion ? nil : .easeInOut(duration: theme.motion.carouselDuration)) {
            current = (current + direction.rawValue + ids.count) % ids.count
        }
    }

    private func expand() {
        detail = DailyArtworkCatalog.page(contentID: ids[current])
    }
}

// These previews are independent of the date-limited full readings.
private struct OnboardingReading: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    let page: ArtworkPage

    private var sample: (meaning: String, today: String, example: String) {
        switch page.id {
        case "Q007":
            (locale.calendarText("用兵要隐藏真实意图，让对手难以判断。", "Conceal your intentions so the other side cannot anticipate your move."),
             locale.calendarText("别急着亮出底牌，先听听对方最在意什么。", "Before revealing your position, listen for what matters to the other side."),
             locale.calendarText("谈合作时，先问清对方的交付期限，再商量报价。", "When negotiating a project, ask about the deadline before quoting a price."))
        case "Q050":
            (locale.calendarText("用兵的上策，是在对手的计划得逞之前就将它化解。", "The best strategy is to thwart an opponent’s plan before it succeeds."),
             locale.calendarText("遇到竞争，先想想怎样改变局面，再决定要不要正面交锋。", "Consider how to change the situation before taking a rival head-on."),
             locale.calendarText("对街新店降价揽客，老店发现午休时间短，便推出提前点单、到店即取的服务。", "A new café cuts prices. Its neighbor wins over busy lunch customers by taking orders ahead for quick pickup."))
        case "Q333":
            (locale.calendarText("损失难免时，舍弃次要的部分，保住更重要的目标。", "When a loss is unavoidable, give up the lesser part to protect what matters most."),
             locale.calendarText("时间有限，先确定最值得做好的那件事。", "When time is short, decide what most deserves your attention."),
             locale.calendarText("临近发布，团队暂缓新主题，集中精力修复会导致数据丢失的问题。", "With release day approaching, the team postpones a new theme to fix a bug that could lose user data."))
        default: ("", "", "")
        }
    }

    private func block(_ section: SunTzuReadingSection, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: theme.metrics.small) {
            Text(section.title(locale)).font(theme.type.subtitle).foregroundStyle(theme.colors.emphasis)
            Text(text).font(theme.type.text)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.metrics.margin) {
                    Text(page.strategy.localizedQuote(locale)).font(theme.type.heading)
                    Text(page.strategy.localizedSource(locale)).font(theme.type.action).foregroundStyle(theme.colors.secondary)
                    let text = sample
                    block(.meaning, text.meaning)
                    block(.modern, text.today)
                    block(.example, text.example)
                }
                .foregroundStyle(theme.colors.ink)
                .frame(maxWidth: 560, alignment: .leading)
                .padding(theme.metrics.padding)
            }
            .background(theme.colors.paper)
            .navigationTitle(locale.calendarText("卡片详解", "Card Details"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(locale.calendarText("完成", "Done")) { dismiss() } }
        }
    }
}

private struct OnboardingEntrance: ViewModifier {
    @Environment(\.sunTzuTheme) private var theme
    let delay: Double
    var initialX: CGFloat = 0
    private var reduceMotion: Bool { theme.reduceMotion }
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
        .opacity(appeared ? 1 : 0)
        .offset(x: appeared || reduceMotion ? 0 : initialX, y: appeared || reduceMotion ? 0 : theme.motion.entranceOffset)
        .scaleEffect(appeared || reduceMotion ? 1 : theme.motion.entranceScale)
        .task {
            if !reduceMotion {
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: reduceMotion ? theme.motion.fadeDuration : theme.motion.entranceDuration)) { appeared = true }
        }
    }
}

private struct OnboardingFullAccessPage: View {
    @EnvironmentObject private var settings: AppSettingsLibrary
    @State private var feedback: FullAccessResult?
    @State private var operation: Task<Void, Never>?
    let hasOpenHinge: Bool
    let onFinished: (String) -> Void

    var body: some View {
        FullAccessPaywallContent(
            entry: .onboarding, hasOpenHinge: hasOpenHinge,
            canPurchase: !settings.isStoreOperationInProgress &&
                (settings.hasFullAccess || settings.fullAccessProduct != nil || settings.isFullAccessProductUnavailable),
            purchase: purchase, restore: restore,
            continueFree: { onFinished("continue_free") }
        )
        .task { await settings.loadFullAccessProduct() }
        .onChange(of: settings.hasFullAccess) { _, owns in
            if owns { onFinished("unlocked") }
        }
        .onDisappear {
            operation?.cancel()
            operation = nil
        }
        .alert(item: $feedback) { result in
            Alert(title: Text(result.onboardingMessage(settings)), dismissButton: .default(Text(settings.text("好", "OK"))))
        }
    }

    private func purchase() {
        guard operation == nil, !settings.isStoreOperationInProgress else { return }
        if settings.hasFullAccess { onFinished("unlocked"); return }
        operation = Task {
            if settings.fullAccessProduct == nil {
                await settings.loadFullAccessProduct()
            } else {
                handle(await settings.purchaseFullAccess(entry: .onboarding))
            }
            operation = nil
        }
    }

    private func restore() {
        guard operation == nil, !settings.isStoreOperationInProgress else { return }
        operation = Task {
            let result = await settings.restoreFullAccess(entry: .onboarding)
            guard !Task.isCancelled else { return }
            operation = nil
            handle(result)
        }
    }

    private func handle(_ result: FullAccessResult) {
        switch result {
        case .unlocked: onFinished("unlocked")
        case .cancelled: break
        default: feedback = result
        }
    }
}

// The presenting view owns StoreKit operations and what happens after dismissal.
struct FullAccessPaywallContent: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject private var settings: AppSettingsLibrary

    @State private var reportedEntry: SunTzuEntry?
    let entry: SunTzuEntry
    let hasOpenHinge: Bool
    let canPurchase: Bool
    let purchase: () -> Void
    let restore: () -> Void
    let continueFree: () -> Void

    var body: some View {
        GeometryReader { viewport in
            let size = viewport.size
            let split = !dynamicTypeSize.isAccessibilitySize &&
                ((size.width >= 570 && size.height < 606) || (hasOpenHinge && size.width >= 800))
            let width = min(theme.onboarding.pageWidth, split ? size.width / 2 : size.width)
            let points = min(26, max(15, min(width / 19, size.height / (split ? 19 : 38))))
            let compact = size.height < (split ? 460 : 650)
            let benefits = PaywallBenefits(points: points, compact: compact)
            let purchaseArea = PaywallPurchaseArea(
                entry: entry, compact: compact, split: split, canPurchase: canPurchase,
                purchase: purchase, restore: restore, continueFree: continueFree
            )
            ScrollView {
                if split {
                    HStack(spacing: 0) {
                        benefits
                            .frame(width: width)
                            .frame(minHeight: size.height)
                        purchaseArea
                            .frame(width: width)
                    }
                } else {
                    VStack(spacing: 0) {
                        benefits
                        purchaseArea
                    }
                    .frame(width: width)
                    .frame(minHeight: size.height)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity)
        }
        .calendarScreen("paywall")
        .onChange(of: entry, initial: true) { _, source in
            guard reportedEntry != source else { return }
            reportedEntry = source
            // Settings also opens this page to show an existing unlock.
            guard !settings.hasFullAccess else { return }
            PaywallEvent.viewed.log(source: source)
        }
    }
}

// Build each section in its own body to limit temporary view values on the main stack.
private struct PaywallBenefits: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    let points: CGFloat
    let compact: Bool

    var body: some View {
        let gap = compact ? theme.metrics.fine : theme.metrics.small
        let icon = points * 1.20
        let isChinese = settings.isChinese
        let titleSize = (isChinese ? points * 0.85 : points * 0.82) * textScale
        let detailSize = (isChinese ? points * 0.64 : points * 0.65) * textScale
        return VStack(spacing: 0) {
            (Text(settings.text("解锁", "Unlock ")).foregroundColor(theme.colors.ink)
             + Text(settings.text("全部兵法典藏", "Full Access")).foregroundColor(theme.colors.premium))
                .font(theme.type.canvas(size: points * 1.48 * textScale, title: true))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, gap)
                .accessibilityAddTraits(.isHeader)
                .modifier(OnboardingEntrance(delay: 0))
            PaywallMetrics()
                .padding(.top, compact ? theme.metrics.small : theme.metrics.gap)
            Spacer(minLength: compact ? theme.metrics.small : theme.metrics.gap)
            VStack(alignment: .leading, spacing: compact ? theme.metrics.small : theme.metrics.gap) {
                ForEach(Array(FullAccessBenefit.all(theme.icons).enumerated()), id: \.element.id) { index, item in
                    HStack(alignment: .top, spacing: theme.metrics.gap) {
                        item.icon.renderingMode(.template).resizable().scaledToFit()
                            .font(theme.type.symbol(size: icon, weight: .light))
                            .frame(width: icon, height: icon)
                            .foregroundStyle(theme.colors.premium)
                            .padding(.top, theme.metrics.tiny)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(settings.text(item.titleZh, item.titleEn))
                                .font(theme.type.canvas(size: titleSize, title: true))
                                .foregroundStyle(theme.colors.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(settings.text(item.detailZh, item.detailEn))
                                .font(theme.type.canvas(size: detailSize))
                                .foregroundStyle(theme.colors.accent)
                                .lineSpacing(1.5)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                    .modifier(OnboardingEntrance(delay: theme.motion.benefitDelay * Double(index)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: compact ? theme.metrics.small : theme.metrics.gap)
        }
        .padding(.horizontal, compact ? theme.metrics.margin : theme.metrics.padding)
    }
}

private struct PaywallMetrics: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary

    var body: some View {
        HStack(spacing: theme.metrics.small) {
            metricPill(settings.text("366 幅手绘", "366 Artworks"))
            metricPill(settings.text("2,017 格漫画", "2,017 Panels"))
            metricPill(settings.text("366 篇实战精读", "366 Deep Reads"))
        }
    }

    private func metricPill(_ label: String) -> some View {
        Text(label)
            .font(theme.type.label)
            .foregroundStyle(theme.colors.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(theme.colors.accent.opacity(0.09), in: Capsule())
    }
}

private struct PaywallPurchaseArea: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary

    let entry: SunTzuEntry
    let compact: Bool
    let split: Bool
    let canPurchase: Bool
    let purchase: () -> Void
    let restore: () -> Void
    let continueFree: () -> Void

    private var identifier: String { entry == .onboarding ? "onboarding" : "paywall" }
    private var canLeave: Bool { !settings.isStoreOperationInProgress || settings.isRestoringFullAccess }

    private var perStrategyCaption: String {
        guard let product = settings.fullAccessProduct else {
            return settings.text("一次买断 · 绝无订阅", "Pay once · No subscription")
        }
        let unitPrice = product.price / Decimal(366)
        let formatted = unitPrice.formatted(product.priceFormatStyle)
        return settings.text("一次买断 · 每策约 \(formatted) · 绝无订阅",
                             "Pay once · ~\(formatted) per strategy · No subscription")
    }

    var body: some View {
        let showsPrice = !settings.hasFullAccess && settings.fullAccessProduct != nil
        let prompt = settings.hasFullAccess ? nil : entry.scenePrompt(settings: settings)
        return VStack(spacing: compact ? theme.metrics.fine : theme.metrics.small) {
            if let prompt {
                Text(prompt)
                    .font(theme.type.caption)
                    .foregroundStyle(theme.colors.accent)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(theme.colors.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            if showsPrice {
                Text(perStrategyCaption)
                    .font(theme.type.caption)
                    .foregroundStyle(theme.colors.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(price)
                .font(theme.type.price(showingAmount: showsPrice))
                .foregroundStyle(theme.colors.ink)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier(identifier + ".price")
            PaywallPurchaseButton(
                title: purchaseTitle, unlocked: settings.hasFullAccess,
                isProcessing: settings.isStoreOperationInProgress,
                emphasized: !settings.hasFullAccess && canPurchase,
                animateUnlock: showsPrice && canPurchase,
                action: purchase
            )
            .disabled(!canPurchase)
            .accessibilityIdentifier(identifier + ".purchase")
            if !settings.hasFullAccess {
                Text(settings.text("无广告 · 支持家人共享", "Ad-free · Family Sharing"))
                    .font(theme.type.label)
                    .foregroundStyle(theme.colors.secondary)
                    .multilineTextAlignment(.center)
                Button(action: continueFree) {
                    Text(entry == .onboarding
                         ? settings.text("先免费体验", "Continue for Free")
                         : settings.text("暂不解锁", "Not Now"))
                        .font(theme.type.action)
                        .foregroundStyle(theme.colors.secondary)
                        .frame(minHeight: 36)
                        .padding(.horizontal, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canLeave)
                .accessibilityIdentifier(identifier + ".free")
            }
            PaywallLinks(compact: compact, identifier: identifier, restore: restore)
        }
        .padding(.horizontal, split ? theme.metrics.inset : theme.metrics.padding)
        .padding(.bottom, compact ? 0 : theme.metrics.small)
    }

    private var price: String {
        if settings.hasFullAccess { return settings.text("已永久解锁", "Full Access Unlocked") }
        if let product = settings.fullAccessProduct { return product.displayPrice }
        return settings.text(settings.isFullAccessProductUnavailable ? "暂时无法获取价格" : "正在获取价格…",
                             settings.isFullAccessProductUnavailable ? "Price unavailable" : "Loading price…")
    }

    private var purchaseTitle: String {
        if settings.hasFullAccess { return settings.text("开始使用", "Get Started") }
        if settings.isStoreOperationInProgress {
            return settings.text(settings.isRestoringFullAccess ? "正在恢复购买…" : "正在处理…",
                                 settings.isRestoringFullAccess ? "Restoring…" : "Processing…")
        }
        if settings.isFullAccessProductUnavailable { return settings.text("重试", "Retry") }
        return settings.text("立即永久解锁", "Unlock Lifetime Access")
    }
}

private struct PaywallLinks: View {
    @Environment(\.sunTzuTheme) private var theme
    @EnvironmentObject private var settings: AppSettingsLibrary

    let compact: Bool
    let identifier: String
    let restore: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: compact ? theme.metrics.small : theme.metrics.gap) { links }
                .fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 0) {
                if !settings.hasFullAccess { restoreLink }
                termsLink
                privacyLink
            }
        }
        .font(theme.type.label)
        .buttonStyle(.plain)
        .foregroundStyle(theme.colors.secondary)
    }

    @ViewBuilder private var links: some View {
        if !settings.hasFullAccess {
            restoreLink
            separator
        }
        termsLink
        separator
        privacyLink
    }

    private var separator: some View {
        Text("|").opacity(0.55).accessibilityHidden(true)
    }

    private func linkLabel(_ text: String) -> some View {
        Text(text)
            .frame(minWidth: theme.metrics.hit, minHeight: theme.metrics.hit)
            .padding(.horizontal, theme.metrics.fine)
            .contentShape(Rectangle())
    }

    private var restoreLink: some View {
        Button(action: restore) { linkLabel(settings.text("恢复购买", "Restore")) }
            .accessibilityLabel(settings.text("恢复购买", "Restore Purchases"))
            .disabled(settings.isStoreOperationInProgress)
            .accessibilityIdentifier(identifier + ".restore")
    }

    private var termsLink: some View {
        NavigationLink {
            LegalDocumentPage(document: .purchase).toolbar(.visible, for: .navigationBar)
        } label: { linkLabel(settings.text("购买协议", "Terms")) }
        .accessibilityLabel(settings.text("购买协议", "Purchase Terms"))
    }

    private var privacyLink: some View {
        NavigationLink {
            LegalDocumentPage(document: .privacy).toolbar(.visible, for: .navigationBar)
        } label: { linkLabel(settings.text("隐私政策", "Privacy")) }
        .accessibilityLabel(settings.text("隐私政策", "Privacy Policy"))
    }
}

private extension FullAccessResult {
    @MainActor
    func onboardingMessage(_ settings: AppSettingsLibrary) -> String {
        switch self {
        case .pending: settings.text("购买待批准，完成后将自动解锁。", "Purchase pending. Full Access unlocks once approved.")
        case .nothingToRestore: settings.text("未找到可恢复的购买。", "No purchase was found to restore.")
        case .verificationFailed: settings.text("暂时无法确认购买权益。", "Your purchase could not be verified.")
        case .purchaseFailed: settings.text("购买未能完成，请重试。", "The purchase could not be completed. Please try again.")
        case .restoreFailed: settings.text("恢复购买失败，请重试。", "Purchases could not be restored. Please try again.")
        case .restorePending: settings.text("Apple 仍在同步购买记录。你可以先进入 App，权益将在完成后更新。", "Apple is still syncing purchases. You can continue to the app while it finishes.")
        case .unlocked, .cancelled: ""
        }
    }
}

private struct OnboardingPaper: View {
    @Environment(\.sunTzuTheme) private var theme

    var body: some View {
        theme.colors.paper
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}


