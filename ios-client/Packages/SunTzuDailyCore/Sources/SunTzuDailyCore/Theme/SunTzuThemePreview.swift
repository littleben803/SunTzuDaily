#if os(iOS) && DEBUG
import SwiftUI

/// The gallery owns its theme and sample data. No purchases, exports or settings writes.
@available(iOS 17, *)
public struct SunTzuThemePreview: View {
    private enum Panel: String, CaseIterable { case states, type, pages, tune }
    @State private var panel: Panel = .states
    @State private var manager: SunTzuThemeManager
    private let baseline: SunTzuTheme
    private let onClose: (() -> Void)?
    @State private var tab: SunTzuTab
    @State private var day = 16
    @State private var saved: Set<Int> = [15, 17]
    @State private var detail: Int?
    @State private var section: SunTzuReadingSection = .meaning
    @State private var showsSource = false
    @State private var enabled = true
    @State private var lunar = false
    @State private var layoutOnly = false
    @State private var demoSection: SunTzuReadingSection = .meaning
    @State private var demoTab: SunTzuTab = .today
    @State private var digits = 16
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicType
    private let artwork: (Int) -> Image
    public init(tab: SunTzuTab = .today, expanded: Bool = false, theme: SunTzuTheme = .init(),
                onClose: (() -> Void)? = nil,
                artwork: ((Int) -> Image)? = nil) {
        baseline = theme
        _manager = State(initialValue: SunTzuThemeManager(theme))
        self.onClose = onClose
        _tab = State(initialValue: tab)
        _detail = State(initialValue: expanded ? 16 : nil)
        self.artwork = artwork ?? { _ in Image(systemName: theme.icons.sample) }
    }

    private var theme: SunTzuTheme {
        var value = manager.theme
        value.type = value.type.resolved(locale: locale, size: dynamicType)
        return value
    }
    private var m: SunTzuTheme.Metrics { theme.metrics }
    private func text(_ zh: String, _ en: String) -> String { locale.calendarText(zh, en) }

    public var body: some View {
        VStack(spacing: m.small) {
            if let onClose {
                header(close: onClose)
            }
            if onClose == nil || panel == .pages {
                pages
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("preview.pageExamples")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: m.padding) {
                        switch panel {
                        case .states: states
                        case .type: typography
                        case .tune: tuning
                        case .pages: EmptyView()
                        }
                    }
                    .padding(m.margin)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(panel)
            }
        }
        .frame(maxWidth: m.maxCardWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.paper.ignoresSafeArea())
        .sunTzuTheme(theme)
    }

    private var pages: some View {
        VStack(spacing: m.small) {
            Group {
                if let detail {
                    reader(detail)
                } else {
                    switch tab {
                    case .today: stack
                    case .library: shelf([15, 16, 17])
                    case .yearbook: shelf([15, 16, 17])
                    case .wallpaper: wallpaper
                    case .settings: settingsSample
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            SunTzuTabBar(selection: $tab)
                .onChange(of: tab) { _, _ in detail = nil }
        }
        .padding(.horizontal, m.margin).padding(.vertical, m.gap)
    }

    private func sample(_ d: Int) -> SunTzuCardContent {
        let quote = [
            text("不战而屈人之兵，\n善之善者也。", "The highest skill wins without fighting."),
            text("知彼知己，\n百战不殆。", "Know the other side and know yourself."),
            text("其疾如风，\n其徐如林。", "Swift as wind, steady as a forest.")
        ][d - 15]
        let category = [text("化解分歧", "Agreement"), text("形势判断", "Assessment"), text("把握节奏", "Timing")]
        return SunTzuCardContent(
            date: try! CalendarDate(year: 2026, month: 12, day: d),
            themeTitle: category[d - 15], number: text("第 \(334 + d) 策", "No. \(334 + d)"),
            quote: quote, source: d == 17 ? text("孙子兵法 · 军争篇", "The Art of War · VII")
                : text("孙子兵法 · 谋攻篇", "The Art of War · III"), illustration: artwork(d))
    }

    private func open(_ d: Int, source: Bool = false) {
        section = .meaning
        showsSource = source
        detail = d
    }

    private func card(_ d: Int) -> SunTzuTodayCard {
        SunTzuTodayCard(sample(d), saved: Binding(get: { saved.contains(d) }, set: { value in
            if value { saved.insert(d) } else { saved.remove(d) }
        }), onExpand: { open(d) }, onSource: { open(d, source: true) })
    }

    private var stack: some View {
        SunTzuCardStack(onChange: { day += $0.rawValue }, onExpand: { open(day) }) {
            card(day)
        } neighbor: { direction in
            let d = day + direction.rawValue
            return (15...17).contains(d) ? card(d) : nil
        }
    }

    private func reader(_ d: Int) -> some View {
        SunTzuDetailCard(sample(d), selection: $section, onClose: { detail = nil }, onSource: {
            showsSource = section != .meaning || !showsSource
            section = .meaning
        }) { part in
            let strings = reading(d, part)
            VStack(alignment: .leading, spacing: m.gap) {
                Text(strings.0).font(theme.type.subtitle)
                Text(strings.1)
                if showsSource && part == .meaning {
                    Text([text("是故百战百胜，非善之善者也；不战而屈人之兵，善之善者也。", "Chapter III · Excellence"),
                          text("故曰：知彼知己，百战不殆；不知彼而知己，一胜一负；不知彼不知己，每战必殆。", "Chapter III · Understanding"),
                          text("故其疾如风，其徐如林，侵掠如火，不动如山，难知如阴，动如雷震。", "Chapter VII · Timing")][d - 15])
                        .font(theme.type.caption).foregroundStyle(theme.colors.secondary)
                }
                Button(part == .meaning ? text("下一节 · 今读", "Read today's interpretation")
                       : part == .modern ? text("下一节 · 案例", "Read example") : text("收起", "Close")) {
                    switch part {
                    case .meaning: section = .modern
                    case .modern: section = .example
                    case .example: detail = nil
                    }
                }.buttonStyle(SunTzuKeyStyle(horizontalInset: m.gap))
            }
        }
    }

    private func reading(_ d: Int, _ part: SunTzuReadingSection) -> (String, String) {
        switch part {
        case .meaning:
            return (d == 16 ? text("“殆”是什么意思？", "What does “dài” mean?") : sample(d).themeTitle,
                    [text("“善之善者”指高明之中的最高境界。", "An example of the highest skill."),
                     text("“彼”指对方，“己”指自己，“殆”是危险。全句说，既了解对方，也了解自己，纵使多次交锋，也不至于陷入险境。",
                          "The word means danger. The passage asks us to understand both sides."),
                     text("“疾”是迅速，“徐”是舒缓。", "The line contrasts speed with composure.")][d - 15])
        case .modern:
            return (part.title(locale), [text("先找共同的目标。", "Identify a shared goal."),
                                          text("把双方的条件写清楚，留出时间核实猜测。", "Check your assumptions about both sides."),
                                          text("先分清哪一步需要快。", "Decide which step is urgent.")][d - 15])
        case .example:
            return (part.title(locale), [text("两个社团把活动错开到上下午，共用同一个大厅。", "Two groups share a hall at different times."),
                                          text("客户周五要做演示。团队先交演示版，测试完成后再正式上线。", "A team shares a demo before the tested release."),
                                          text("采购当天回复邮件，核对清单后再确认报价。", "A buyer replies first and confirms the price after checking.")][d - 15])
        }
    }

    private func shelf(_ days: [Int]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: m.padding) {
                Text(tab.pageTitle(locale)).font(theme.type.heading)
                if days.isEmpty {
                    SunTzuStatusView(.empty, message: text("还没有收藏。轻点今日卡片上的书签即可收藏。",
                                                          "Use the bookmark on today's card to save it."))
                }
                ForEach(days, id: \.self) { d in
                    SunTzuReadingRow(sample(d)) { open(d) }
                }
            }.padding(m.gap).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func panelName(_ panel: Panel) -> String {
        switch panel {
        case .states: text("控件", "Controls")
        case .type: text("字体", "Type")
        case .pages: text("页面", "Pages")
        case .tune: text("微调", "Tune")
        }
    }

    @ViewBuilder private func header(close: @escaping () -> Void) -> some View {
        let closeKey = Button(action: close) {
            Image(systemName: theme.icons.dismiss).frame(width: m.hit, height: m.hit)
        }
        .accessibilityLabel(text("关闭", "Close"))
        .buttonStyle(SunTzuKeyStyle())
        .accessibilityIdentifier("preview.close")
        VStack(spacing: m.gap) {
            if panel != .pages {
                HStack {
                    Text(text("SwiftUI 状态预览", "SwiftUI State Preview")).font(theme.type.subtitle)
                    Spacer()
                    Button(text("重置", "Reset"), action: reset)
                        .buttonStyle(SunTzuKeyStyle(horizontalInset: m.small))
                        .accessibilityIdentifier("preview.reset")
                    closeKey
                }
            }
            HStack(spacing: m.small) {
                let columns = dynamicType.isAccessibilitySize ? 2 : Panel.allCases.count
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: m.gap), count: columns), spacing: m.gap) {
                    ForEach(Panel.allCases, id: \.self) { item in
                        Button { panel = item } label: {
                            Text(panelName(item)).minimumScaleFactor(0.75).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SunTzuKeyStyle(selected: item == panel))
                        .accessibilityIdentifier("preview.\(item.rawValue)")
                    }
                }
                if panel == .pages { closeKey }
            }
        }
        .padding(.horizontal, m.margin)
        .padding(.vertical, m.small)
    }

    private func reset() {
        manager.theme = baseline
        day = 16
        detail = nil
        saved = [15, 17]
        enabled = true
        lunar = false
        layoutOnly = false
        demoSection = .meaning
        demoTab = .today
        digits = 16
        tab = .today
    }

    private func title(_ zh: String, _ en: String) -> some View {
        Text(text(zh, en)).font(theme.type.subtitle).accessibilityAddTraits(.isHeader)
    }

    private func purchase(_ pressed: Bool = false, hover: Bool = false) -> some View {
        Label(text("永久解锁", "Full Access"), systemImage: theme.icons.crown)
            .font(theme.type.subtitle)
            .frame(maxWidth: .infinity, minHeight: m.tabHeight)
            .modifier(SunTzuKeyFace(previewHover: hover, pressed: pressed, selected: false, variant: .primary))
            .allowsHitTesting(false)
    }

    @ViewBuilder private var states: some View {
        let names = [text("默认", "Normal"), text("悬停", "Hover"), text("按下", "Pressed"), text("选中", "Selected")]
        let columns = dynamicType.isAccessibilitySize ? 2 : names.count
        title("按键与开关", "Keys and switches")
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: m.gap), count: columns), spacing: m.gap) {
            ForEach(names.indices, id: \.self) { i in
                let face = SunTzuKeyFace(previewHover: i == 1, pressed: i == 2, selected: i == 3)
                VStack(spacing: m.gap) {
                    Text(names[i]).font(theme.type.caption).foregroundStyle(theme.colors.secondary)
                    VStack(spacing: m.fine) {
                        Image(systemName: theme.icons.settings).font(theme.type.symbol(size: m.icon))
                        Text(SunTzuTab.settings.title(locale)).font(theme.type.label)
                    }
                    .frame(maxWidth: .infinity, minHeight: m.tabHeight).modifier(face)
                    Text(SunTzuReadingSection.meaning.title(locale)).frame(maxWidth: .infinity).modifier(face)
                }
            }
        }
        .allowsHitTesting(false)
        switches
        title("付费引导", "Purchase buttons")
        purchase()
        HStack(spacing: m.inset) {
            VStack(spacing: m.gap) {
                Text(names[1]).font(theme.type.caption)
                purchase(hover: true)
            }
            VStack(spacing: m.gap) {
                Text(names[2]).font(theme.type.caption)
                purchase(true)
            }
        }
        Text(text("仅预览外观，不会发起购买。", "Visual samples only. No purchase is initiated."))
            .font(theme.type.caption).foregroundStyle(theme.colors.secondary)
        title("分段与导航", "Sections and navigation")
        SunTzuReadingPicker(selection: $demoSection)
        SunTzuTabBar(selection: $demoTab)
        title("日期与旋钮", "Date and dial")
        HStack {
            SunTzuDayDigits(day: digits)
            Spacer()
            SunTzuDial(text("日期", "Day"), value: $digits, in: 1...31)
        }
        componentSamples
        title("内容状态", "Content states")
        SunTzuStatusView(.empty, message: text("还没有收藏", "Nothing saved"))
        SunTzuStatusView(.loading, message: text("正在加载", "Loading"))
        SunTzuStatusView(.locked, message: text("内容已锁定", "Content locked"))
        SunTzuStatusView(.error, message: text("加载失败", "Unable to load"))
        Button(text("暂不可用", "Unavailable")) { }
            .buttonStyle(SunTzuKeyStyle()).disabled(true)
    }

    @ViewBuilder private var componentSamples: some View {
        title("列表与说明", "Lists and instructions")
        VStack(alignment: .leading, spacing: m.gap) {
            SunTzuListHeader(text("小组件", "Widgets"))
            SunTzuListRow(text("显示设置", "Display Settings"), icon: theme.icons.display)
            SunTzuDivider()
            SunTzuListRow(text("版本号", "Version"), icon: theme.icons.version, value: "1.0")
        }
        SunTzuStepCard(number: 1, icon: theme.icons.tap, title: text("进入编辑模式", "Edit Mode"),
                       detail: text("长按主屏幕空白处。", "Touch and hold the Home Screen."))
        title("权益与分页", "Benefits and pages")
        SunTzuBenefitRow(text("所有壁纸自由浏览", "Browse all wallpapers"), asset: theme.icons.wallpaperAsset)
        SunTzuPageIndicator(page: 1, count: 4)
        title("壁纸与提示", "Wallpaper and feedback")
        HStack(spacing: m.gap) {
            ForEach([false, true], id: \.self) { locked in
                let image = artwork(day).resizable().scaledToFit().sunTzuWallpaperFrame()
                Group {
                    if locked { image.modifier(SunTzuLockedPreview(cornerRadius: theme.wallpaper.radius)) }
                    else { image }
                }
                .sunTzuWallpaperShadow()
            }
        }
        SunTzuToast(text("正在生成高清壁纸", "Generating wallpaper"))
            .accessibilityIdentifier("preview.toast")
    }

    private var switches: some View {
        VStack(spacing: m.small) {
            Toggle(text("显示日期", "Show date"), isOn: $enabled)
                .accessibilityIdentifier("preview.date")
            Toggle(text("显示农历", "Show lunar date"), isOn: $lunar)
                .accessibilityIdentifier("preview.lunar")
        }.toggleStyle(SunTzuSwitchStyle())
    }

    @ViewBuilder private var typography: some View {
        let type = theme.type
        Text(text("永久解锁", "Full Access")).font(type.display)
        Text(text("设置", "Settings")).font(type.heading)
        Text(text("显示设置", "Display settings")).font(type.subtitle)
        HStack(spacing: m.gap) {
            SunTzuDayDigits(day: digits)
            VStack(alignment: .leading, spacing: m.fine) {
                type.dateText(sample(day).date.displayDate(locale: locale, template: "yMMMM"), role: .action)
                    .foregroundStyle(theme.colors.date)
                Text(text("日期数字", "Date digits")).font(type.caption)
            }
        }
        HStack(spacing: m.gap) {
            Text(verbatim: text("¥18.00", "$2.99")).font(type.price(showingAmount: true))
            Text(text("示例价格", "Sample price")).font(type.caption)
        }
        Text(text("正在获取价格…", "Loading price…")).font(type.price(showingAmount: false))
        Divider()
        Text(sample(day).quote).font(type.quote(compact: false)).lineSpacing(m.lineSpacing)
        Text(sample(day).quote.replacingOccurrences(of: "\n", with: " "))
            .font(type.quote(compact: true))
        Text(sample(day).source).font(type.caption).foregroundStyle(theme.colors.secondary)
        Text(reading(day, .meaning).1).font(type.text).lineSpacing(m.lineSpacing)
        SunTzuReadingPicker(selection: $demoSection)
        purchase()
        SunTzuTabBar(selection: $demoTab)
    }

    private func adjust(_ label: String, _ value: Binding<CGFloat>, _ range: ClosedRange<CGFloat>, step: CGFloat = 0.5) -> some View {
        VStack(spacing: m.fine) {
            HStack {
                Text(label).font(theme.type.action)
                Spacer()
                Text(value.wrappedValue, format: .number.precision(.fractionLength(0...2)))
                    .font(theme.type.caption)
            }
            SunTzuTuningSlider(value: value, range: range, label: label, step: step)
        }
    }

    @ViewBuilder private var tuning: some View {
        Text(text("调整仅在本次预览内生效，关闭后恢复。", "Changes apply only to this preview and reset on close."))
            .font(theme.type.caption).foregroundStyle(theme.colors.secondary)
        SunTzuReadingPicker(selection: $demoSection)
        adjust(text("按键圆角", "Key radius"), $manager.theme.metrics.keyRadius, 6...22)
        purchase()
        adjust(text("白影强度", "Light intensity"), $manager.theme.controls.lightOpacity, 0...1, step: 0.05)
        adjust(text("暗影强度", "Shadow intensity"), $manager.theme.controls.shadowOpacity, 0...1, step: 0.05)
        adjust(text("凸起高度", "Lift"), $manager.theme.controls.lift, 1...8)
        adjust(text("外阴影模糊", "Shadow blur"), $manager.theme.controls.blur, 1...10)
        adjust(text("内凹深度", "Inset"), $manager.theme.controls.inset, 1...7)
        SunTzuPageIndicator(page: 1, count: 4)
        adjust(text("分页指示点大小", "Page dot size"), $manager.theme.onboarding.dot, 4...14)
        artwork(day).resizable().scaledToFit()
            .sunTzuWallpaperFrame()
            .modifier(SunTzuLockedPreview(cornerRadius: theme.wallpaper.radius))
            .sunTzuWallpaperShadow()
        adjust(text("壁纸圆角", "Wallpaper radius"), $manager.theme.wallpaper.radius, 4...32)
        adjust(text("锁定模糊", "Lock blur"), $manager.theme.card.lockBlur, 0...8)
        Text(sample(day).quote).font(theme.type.quote(compact: false)).lineSpacing(m.lineSpacing)
        adjust(text("今日摘句字号", "Quote size"), $manager.theme.type.quoteSize, 22...42)
        adjust(text("紧凑摘句字号", "Compact quote size"), $manager.theme.type.detailSize, 16...28)
        adjust(text("正文行距", "Line spacing"), $manager.theme.metrics.lineSpacing, 0...12)
        VStack {
            Toggle(text("增强对比度", "Increase contrast"), isOn: $manager.theme.highContrast)
            Toggle(text("减少动态效果", "Reduce motion"), isOn: $manager.theme.reduceMotion)
            Toggle(text("平面模式", "Flat surfaces"), isOn: $manager.theme.flat)
        }.toggleStyle(SunTzuSwitchStyle())
    }

    private var settingsSample: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: m.padding) {
                Text(tab.title(locale)).font(theme.type.heading)
                purchase()
                title("显示设置", "Display settings")
                switches
            }.padding(m.inset)
        }
    }

    private var wallpaper: some View {
        VStack(spacing: m.inset) {
            HStack(spacing: m.gap) {
                ForEach([false, true], id: \.self) { art in
                    Button { layoutOnly = art } label: {
                        Text(art ? text("仅插画", "Art only") : text("原稿排版", "Original"))
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(SunTzuKeyStyle(selected: art == layoutOnly))
                }
            }
            VStack {
                if !layoutOnly { Text(sample(day).quote).font(theme.type.quote(compact: true)) }
                artwork(day).resizable().scaledToFit()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .sunTzuSurface(.paper, radius: m.cardRadius)
            Button(text("导出高清壁纸", "Export HD wallpaper")) { }
                .buttonStyle(SunTzuKeyStyle()).disabled(true)
        }
    }
}

@available(iOS 17, *)
#Preview("今日 · 主题预览") {
    SunTzuThemePreview().environment(\.locale, Locale(identifier: "zh-Hans"))
}

@available(iOS 17, *)
#Preview("Controls") {
    SunTzuThemePreview(tab: .settings).environment(\.locale, Locale(identifier: "en"))
}
#endif
