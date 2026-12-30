#if os(iOS)
import SwiftUI

@available(iOS 17, *)
private extension ComicChapter {
    @MainActor var volume: ComicIndex.Volume? { StrategyComics.index?.volumes[self] }
    @MainActor var pages: [ComicPage] { volume?.pages ?? [] }

    private static let chineseNumber: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "zh-Hans")
        formatter.numberStyle = .spellOut
        return formatter
    }()

    func shelfNumber(_ locale: Locale) -> String {
        guard locale.calendarIsChinese else {
            return isStratagem ? "Stratagem \(ordinal)" : "Chapter \(ordinal)"
        }
        let number = Self.chineseNumber.string(from: NSNumber(value: ordinal)) ?? String(ordinal)
        return locale.calendarChinese("第\(number)" + (isStratagem ? "计" : "篇"))
    }

    static func sectionTitle(_ page: ComicPage, number: Int, locale: Locale) -> String {
        let title = page.title(locale)
        guard locale.calendarIsChinese else { return "Chapter \(number) · \(title)" }
        let numeral = chineseNumber.string(from: NSNumber(value: number)) ?? String(number)
        return "第\(numeral)章：\(title)"
    }

    func summary(_ locale: Locale) -> String {
        switch self {
        case .assessments:
            locale.calendarText("兵凶战危，开战前如何靠五事七计先算清胜负？",
                                "Before a single soldier marches, how do you calculate victory in advance?")
        case .campaign:
            locale.calendarText("大军未动日费千金，为何久战必败、必须速战速决？",
                                "When war drains a treasury daily, why must every campaign win fast?")
        case .relievingZhao:
            locale.calendarText("邯郸危在旦夕，孙膑为何不救赵国反而直扑魏都？",
                                "With Zhao’s capital besieged, why did Sun Bin strike Wei’s undefended heartland instead?")
        case .borrowedBlade:
            locale.calendarText("郑桓公埋下一份假名单，如何借郐君之手除掉敌国良将？",
                                "How did one buried list trick a suspicious ruler into eliminating his own best men?")
        case .waiting:
            locale.calendarText("李信急进惨败，王翦为何闭营不战反倒轻松破楚？",
                                "After Li Xin’s reckless charge failed, how did Wang Jian defeat Chu simply by waiting?")
        case .opportunity:
            locale.calendarText("吴国内饥又逢精兵北上，勾践如何抓住这千载战机？",
                                "As famine struck and Wu’s army marched north, how did King Goujian seize the opening?")
        case .diversion:
            locale.calendarText("敌军五万固守，班超假传东撤消息后主力奇袭了哪里？",
                                "Outnumbered two to one, how did Ban Chao’s fake retreat leave the flank wide open?")
        case .straw:
            locale.calendarText("张巡夜放草人借箭，为何敌军看穿后反倒中了真伏击？",
                                "After straw dummies fooled the besiegers once, why did dropping their guard prove fatal?")
        case .chencang:
            locale.calendarText("汉军大张旗鼓修栈道，主力如何悄然绕袭拿下陈仓？",
                                "While thousands loudly rebuilt the mountain planks, how did Liu Bang’s army ambush Chencang?")
        case .acrossRiver:
            locale.calendarText("袁氏兄弟内斗求援，曹操为何按兵不动只管隔岸观战？",
                                "As rival brothers tore their own house apart, why did Cao Cao wait on the shore?")
        case .hiddenBlade:
            locale.calendarText("陆逊字字谦恭捧高关羽，满纸笑意背后藏着哪把利刃？",
                                "While Lu Xun’s humble letters flattered Guan Yu, what strike was quietly crossing the river?")
        case .smallOpening:
            locale.calendarText("淝水岸边前秦只想稍退几步，为何瞬间崩盘让东晋反胜？",
                                "At the Fei River, how did a slight pullback collapse an empire’s vast army?")
        case .stirGrass:
            locale.calendarText("山道一路诡异寂静，孟明视为何疏于探查终落崤山伏击？",
                                "The road fell eerily silent—what did ignoring that omen cost Meng Mingshi on return?")
        case .borrowName:
            locale.calendarText("大泽乡揭竿而起，陈胜吴广为何偏要打着他人的旗号？",
                                "Starting a rebellion from nothing, why did its leaders rally under vanished heroes’ names?")
        case .tigerMountain:
            locale.calendarText("庐江城坚难攻，孙策如何用一盒珍宝把刘勋骗出老巢？",
                                "Unable to storm Lujiang, how did a box of treasures draw its defender outside?")
        case .releaseCaptive:
            locale.calendarText("明明抓住了孟获，诸葛亮为何一再松绑非要七擒七纵？",
                                "With his rival already captured, why did Zhuge Liang free Meng Huo seven times over?")
        case .brickJade:
            locale.calendarText("十几批探报都说敌弱，刘敬为何偏断定前方藏着伏兵？",
                                "When every scout reported weakness, why did Liu Jing see a trap instead?")
        case .captureLeader:
            locale.calendarText("叛军兵临睢阳城下，张巡为何用一根草箭锁定敌军主帅？",
                                "Besieged at Suiyang, how did one reed arrow expose the enemy commander and break the siege?")
        case .removeFuel:
            locale.calendarText("袁绍大军兵力占优，曹操为何舍弃正面对决直奔乌巢？",
                                "Outnumbered at Guandu, why did Cao Cao strike the grain depot instead of the army?")
        case .troubledWater:
            locale.calendarText("一边献地一边死守，楚国如何把水搅浑逼退齐军？",
                                "One envoy offered land while a general barred the gate—how did confusion save Chu?")
        case .cicadaShell:
            locale.calendarText("城头旗满、鼓声通宵不断，宋军如何悄然撤出重围？",
                                "Flags flew and drums beat till dawn—how did a surrounded Song army vanish overnight?")
        case .closeTheGate:
            locale.calendarText("赵括率军猛进长平谷，秦军何时悄悄锁死了他的退路？",
                                "As Zhao Kuo charged into Changping Valley, how did Qin quietly seal every exit behind him?")
        case .distantAllies:
            locale.calendarText("面对六国合纵之势，秦国为何先结交远邻再猛攻近敌？",
                                "Facing six rivals at once, why did Qin court distant states while swallowing its closest neighbors?")
        case .borrowPassage:
            locale.calendarText("虞公只是收礼借出一条路，为何连自己的国家也保不住？",
                                "The Duke of Yu only lent a road for treasure—why did he lose his kingdom too?")
        case .replaceBeams:
            locale.calendarText("齐军天天变阵施压，吴起如何借示弱掩护暗中调换主力？",
                                "While Qi paraded shifting formations, how did Wu Qi quietly swap in his elite troops unseen?")
        case .indirectWarning:
            locale.calendarText("田穰苴斩了迟到的宠臣监军，这一刀真正震慑了谁？",
                                "When Tian Rangju executed a tardy royal envoy, whom was he really putting on notice?")
        case .feignedIgnorance:
            locale.calendarText("李胜亲眼见司马懿病入膏肓，为何转眼就被他反手翻盘？",
                                "Li Sheng saw Sima Yi trembling and senile—how did that performance overturn an entire regime?")
        case .removeLadder:
            locale.calendarText("刘琦请诸葛亮登楼赏景却撤走梯子，如何逼出保命良策？",
                                "Why did Liu Qi lure Zhuge Liang up a loft and remove the ladder?")
        case .flowersOnTree:
            locale.calendarText("即墨孤城兵微将寡，田单如何虚张声势让燕军溃不成军？",
                                "Pinned inside one lone city, how did Tian Dan conjure enough might to rout Yan?")
        case .guestBecomesHost:
            locale.calendarText("远征汉中本是客军，黄忠如何一步步把夏侯渊逼成被动？",
                                "Entering Hanzhong as the challenger, how did Huang Zhong turn the tables on Xiahou Yuan?")
        case .beautyStratagem:
            locale.calendarText("董卓吕布情同父子，王允如何以美人局离间二人反目？",
                                "With Lü Bu shielding Dong Zhuo, how did Diaochan turn sworn allies into mortal foes?")
        case .emptyFort:
            locale.calendarText("西城无兵可守，诸葛亮大开城门抚琴为何吓退司马懿？",
                                "With an empty city to hold, why did open gates and a calm zither halt Sima Yi?")
        case .counterEspionage:
            locale.calendarText("一箱黄金加一顿粗饭，陈平如何离间项羽逼走范增？",
                                "With whispers and a deliberately plain meal, how did Chen Ping ruin Xiang Yu’s trust?")
        case .selfInflictedWound:
            locale.calendarText("郑武公嫁女又斩谏臣，胡君为何信以为真终致亡国？",
                                "Duke Wu paid a brutal price in blood and marriage—why did Hu still fall?")
        case .linkedStratagems:
            locale.calendarText("从铁索连舟到借势火攻，赤壁这一局为何环环缺一不可？",
                                "From chained warships to wind and fire, how did interlocking moves decide Red Cliffs?")
        case .withdrawToSurvive:
            locale.calendarText("五丈原病重难支，诸葛亮如何体面撤军惊退司马懿？",
                                "Dying at Wuzhang Plains, how did Zhuge Liang pull his army out—and still rattle Sima Yi?")
        case .planningAttack:
            locale.calendarText("为何孙武说攻城是下策，真正的高手总能不战而胜？",
                                "Why does Sun Tzu rank siege warfare last—and prize winning without fighting?")
        case .disposition:
            locale.calendarText("为何顶级名将总是先立于不败，等胜算积满再出击？",
                                "Why do master strategists make themselves unbeatable first, then strike for victory?")
        case .momentum:
            locale.calendarText("千军万马如何指挥如臂，靠奇正造势一击破敌？",
                                "How do you command a vast force as one—and unleash unstoppable momentum?")
        case .weaknessAndStrength:
            locale.calendarText("如流水避石般攻其软肋，怎样才能始终牵着对手走？",
                                "Like water flowing around rock, how do you dictate every move your rival makes?")
        case .maneuvering:
            locale.calendarText("绕远路反倒抢先一步？行军争先怎样才不自乱阵脚？",
                                "How can taking the longer road win the race—without exhausting your own force?")
        case .nineVariations:
            locale.calendarText("兵法为何教人五次说“不”？将领最该警惕哪些弱点？",
                                "Why does strategy demand knowing when not to act—and which flaws doom a leader?")
        case .onTheMarch:
            locale.calendarText("飞鸟惊起、远尘高扬，行军途中如何从细节识破敌情？",
                                "Startled birds, rising dust, restless camps—how do small signs betray an enemy’s plan?")
        case .terrain:
            locale.calendarText("六种地形暗藏哪些杀机？统帅如何既懂地利又得人心？",
                                "What traps hide in six kinds of terrain—and what makes troops follow without fear?")
        case .nineGrounds:
            locale.calendarText("从家门口到背水绝境，处境变化如何瞬间重塑人心？",
                                "From safe ground to no way back, how does desperation forge unbreakable unity?")
        case .fireAttack:
            locale.calendarText("借风纵火威力惊人，孙武为何偏以“戒怒慎战”收尾？",
                                "Fire can decide a battle overnight—so why does Sun Tzu end by warning against anger?")
        case .intelligence:
            locale.calendarText("花百金就能省下百万损耗？五种间谍如何成为三军耳目？",
                                "Why can a small sum spent on intelligence save an entire campaign from ruin?")
        case .horseRace:
            locale.calendarText("三匹马全不如齐王，孙膑为何劝田忌主动先输第一局？",
                                "With slower horses across the board, why did losing the first race win the match?")
        case .crossing:
            locale.calendarText("唐太宗畏海止步，一场海边宴席如何悄然载君渡海？",
                                "When an emperor feared the open sea, how did a seaside banquet carry him across?")
        }
    }
}

@available(iOS 17, *)
public extension ComicPage {
    @MainActor var sourceText: ComicText? {
        original ?? chapter.pages.prefix { $0.id != id }.last { $0.original != nil }?.original
    }
}

@available(iOS 17, *)
private struct ComicTarget: Identifiable, Equatable, Sendable {
    let chapter: ComicChapter
    let entry: ComicEntryPoint
    var start: String? = nil
    var requiresFullChapter: Bool = false
    var shelfSource: Namespace.ID? = nil
    var id: ComicChapter { chapter }

    func accessLevel(hasFullAccess: Bool) -> ComicAccessLevel {
        entry.accessLevel(for: chapter, hasFullAccess: hasFullAccess)
    }

    func allowsReading(hasFullAccess: Bool) -> Bool {
        let level = accessLevel(hasFullAccess: hasFullAccess)
        if requiresFullChapter { return level == .full }
        return true
    }
}

@available(iOS 17, *)
private extension EnvironmentValues {
    @Entry var comicFullAccess = false
    @Entry var comicRequest: Binding<ComicTarget?> = .constant(nil)
}

@available(iOS 17, *)
public extension View {
    func comicReader<Paywall: View>(
        hasFullAccess: @escaping @MainActor () -> Bool,
        onChapterCompleted: (@MainActor (ComicChapter) -> Void)? = nil,
        @ViewBuilder paywall: @escaping () -> Paywall
    ) -> some View {
        modifier(ComicPresentation(hasFullAccess: hasFullAccess,
                                   onChapterCompleted: onChapterCompleted,
                                   paywall: paywall))
    }
}

@available(iOS 17, *)
private struct ComicPresentation<Paywall: View>: ViewModifier {
    let hasFullAccess: @MainActor () -> Bool
    let onChapterCompleted: (@MainActor (ComicChapter) -> Void)?
    let paywall: () -> Paywall
    @State private var reading: ComicTarget?
    @State private var pending: ComicTarget?
    @State private var showsPaywall = false

    func body(content: Content) -> some View {
        content
            .environment(\.comicFullAccess, hasFullAccess())
            .environment(\.comicRequest, $pending)
            .onChange(of: pending) { _, target in
                guard let target else { return }
                if target.allowsReading(hasFullAccess: hasFullAccess()) {
                    reading = target
                    pending = nil
                } else {
                    showsPaywall = true
                }
            }
            .fullScreenCover(isPresented: $showsPaywall, onDismiss: finishPaywall, content: paywall)
            .fullScreenCover(item: $reading) { target in
                let reader = StrategyReader(
                    chapter: target.chapter,
                    start: target.start,
                    hasFullAccess: hasFullAccess,
                    onChapterCompleted: onChapterCompleted,
                    paywall: paywall
                )
                if #available(iOS 18, *), let source = target.shelfSource {
                    reader.navigationTransition(.zoom(sourceID: target.chapter, in: source))
                } else {
                    reader
                }
            }
            .onChange(of: hasFullAccess()) { _, owns in
                if let reading, !reading.allowsReading(hasFullAccess: owns) { self.reading = nil }
            }
    }

    private func finishPaywall() {
        defer { pending = nil }
        // The presentation keeps its original onDismiss closure. Recheck the live entitlement.
        if hasFullAccess() { reading = pending }
    }
}

@available(iOS 17, *)
public struct ComicShelf: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    @Namespace private var covers

    @State private var book: ComicBook = .artOfWar
    @State private var completedIDs: Set<String> = []
    @Environment(\.comicFullAccess) private var hasFullAccess
    @Environment(\.comicRequest) private var request

    private func isPreviewOnly(_ chapter: ComicChapter) -> Bool {
        !ComicEntryPoint.library.allows(chapter, hasFullAccess: hasFullAccess)
    }

    public init() {}

    public var body: some View {
        let m = theme.metrics
        let chapters = book.chapters.filter { !$0.pages.isEmpty }
        VStack(spacing: m.gap) {
            HStack {
                Text(SunTzuTab.library.pageTitle(locale))
                    .font(theme.type.heading)
                    .foregroundStyle(theme.colors.ink)
                    .padding(.vertical, m.gap)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: m.small)
                if !chapters.isEmpty { libraryIndex(chapters) }
            }
            .padding(.horizontal, m.padding)
            bookPicker
            progressStrip

            if StrategyComics.index == nil {
                SunTzuProgress().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if chapters.isEmpty {
                SunTzuStatusView(.error, message: locale.calendarText("漫画未能加载", "Comics unavailable"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Move just the incoming viewport. Don't keep two illustrated shelves alive.
                let motion = theme.motion
                let fromRight = (book == .stratagems) == (layoutDirection == .leftToRight)
                let travel = fromRight ? motion.entranceOffset : -motion.entranceOffset
                ZStack {
                    shelf(chapters)
                        .id(book)
                        .transition(.asymmetric(insertion: .offset(x: travel).combined(with: .scale(scale: motion.entranceScale, anchor: .top)),
                                                removal: .identity))
                }
                .animation(theme.reduceMotion ? nil : .easeOut(duration: motion.snapDuration), value: book)
                .clipped()
            }
        }
        .background(theme.colors.paper.ignoresSafeArea())
        .task { await StrategyComics.prepare() }
        .onReceive(NotificationCenter.default.publisher(for: .sunTzuReadingProgressDidChange)) { _ in
            completedIDs = ReadingProgressStore.completedComicIDs()
        }
        .onAppear {
            completedIDs = ReadingProgressStore.completedComicIDs()
        }
    }

    private var progressStrip: some View {
        let total = ComicChapter.allCases.count
        let done = completedIDs.count
        let streak = ReadingProgressStore.currentStreak()
        return HStack(spacing: theme.metrics.gap) {
            Label(locale.calendarText("已完读 \(done)/\(total) 篇", "\(done)/\(total) comics read"),
                  systemImage: theme.icons.library)
                .font(theme.type.caption)
                .foregroundStyle(theme.colors.secondary)
            if streak > 0 {
                Text("·")
                    .font(theme.type.caption)
                    .foregroundStyle(theme.colors.secondary.opacity(0.6))
                    .accessibilityHidden(true)
                Text(locale.calendarText("连续研读 \(streak) 天", "\(streak)-day streak"))
                    .font(theme.type.caption)
                    .foregroundStyle(theme.colors.accent)
            }
            Spacer(minLength: 0)
            if !hasFullAccess {
                Text(locale.calendarText("全书可试读第 1 章", "Ch. 1 free to preview"))
                    .font(theme.type.label)
                    .foregroundStyle(theme.colors.accent)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .padding(.horizontal, theme.metrics.padding)
    }

    private var bookPicker: some View {
        let m = theme.metrics
        return HStack(spacing: m.gap) {
            ForEach(ComicBook.allCases, id: \.self) { option in
                Button {
                    guard book != option else { return }
                    book = option
                } label: {
                    Text(option.tabTitle(locale)).frame(maxWidth: .infinity)
                }
                .buttonStyle(SunTzuKeyStyle(.interlocking, selected: option == book))
                .accessibilityIdentifier("library." + option.rawValue)
            }
        }
        .frame(maxWidth: m.contentWidth)
        .padding(.horizontal, m.margin)
        .sensoryFeedback(.selection, trigger: book)
    }

    private func volume(_ chapter: ComicChapter, previewOnly: Bool) -> some View {
        let source = theme.reduceMotion ? nil : covers
        return ComicVolume(chapter: chapter, previewOnly: previewOnly, completed: completedIDs.contains(chapter.rawValue)) {
            request.wrappedValue = ComicTarget(chapter: chapter, entry: .library, shelfSource: source)
        }
        .buttonStyle(ComicVolumeStyle(chapter: chapter, source: source))
    }

    private func shelf(_ chapters: [ComicChapter]) -> some View {
        let m = theme.metrics
        return GeometryReader { viewport in
            let isPad = UIDevice.current.userInterfaceIdiom == .pad
            let wide = viewport.size.width >= 2 * (306 + m.margin) + m.padding
            let columns = isPad && wide && viewport.size.width > viewport.size.height ? 4 : 2
            ScrollView {
                ComicWaterfall(columns: columns, spacing: wide ? m.padding : m.inset) {
                    ForEach(chapters) { chapter in
                        VStack(spacing: m.inset) {
                            let previewOnly = isPreviewOnly(chapter)
                            volume(chapter, previewOnly: previewOnly)
                            if !isPad && wide { ComicDirectory(chapter: chapter, previewOnly: previewOnly) }
                        }
                    }
                }
                .frame(maxWidth: isPad ? .infinity : 1000)
                .padding(.horizontal, m.margin)
                .padding(.vertical, m.gap)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func libraryIndex(_ chapters: [ComicChapter]) -> some View {
        let groups = Dictionary(grouping: chapters, by: \.volumeGroup)
        return Menu {
            ForEach(groups.keys.sorted(), id: \.self) { group in
                if let volumes = groups[group], let first = volumes.first {
                    Section(first.volumeGroupTitle(locale)) {
                        ForEach(volumes) { chapter in
                            Button {
                                request.wrappedValue = ComicTarget(chapter: chapter, entry: .library)
                            } label: {
                                Text(chapter.shelfNumber(locale) + " · " + chapter.title(locale))
                                if completedIDs.contains(chapter.rawValue) {
                                    Image(systemName: theme.icons.check)
                                } else if isPreviewOnly(chapter) {
                                    Image(systemName: theme.icons.locked)
                                }
                            }
                            .accessibilityIdentifier("comics.jump." + chapter.id)
                        }
                    }
                }
            }
        } label: {
            Label(locale.calendarText("篇目", "Chapters"), systemImage: "list.bullet")
                .font(theme.type.action)
                .foregroundStyle(theme.colors.accent)
                .frame(minHeight: theme.metrics.hit)
        }
        .accessibilityIdentifier("comics.libraryIndex")
    }
}

/// Measure at the final column width so wrapping and reading progress determine placement.
@available(iOS 17, *)
private struct ComicWaterfall: Layout {
    let columns: Int
    let spacing: CGFloat

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        let columnWidth = max(1, (width - CGFloat(columns - 1) * spacing) / CGFloat(columns))
        let proposal = ProposedViewSize(width: columnWidth, height: nil)
        var bottoms = Array(repeating: CGFloat.zero, count: columns)
        return subviews.map { view in
            let column = bottoms.indices.min { bottoms[$0] < bottoms[$1] } ?? 0
            let frame = CGRect(x: CGFloat(column) * (columnWidth + spacing), y: bottoms[column],
                               width: columnWidth, height: view.sizeThatFits(proposal).height)
            bottoms[column] = frame.maxY + spacing
            return frame
        }
    }

    struct Cache {
        var width: CGFloat?
        var frames: [CGRect] = []
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.width ?? 360
        cache.width = width
        cache.frames = frames(width: width, subviews: subviews)
        return CGSize(width: width, height: cache.frames.lazy.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        // SwiftUI can place at a different width than the last sizing proposal.
        let positions = cache.width == bounds.width ? cache.frames : frames(width: bounds.width, subviews: subviews)
        for (view, frame) in zip(subviews, positions) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: .init(frame.size))
        }
    }
}

@available(iOS 17, *)
private struct ComicDirectory: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.comicRequest) private var request
    let chapter: ComicChapter
    let previewOnly: Bool

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(chapter.pages.enumerated()), id: \.element.id) { index, page in
                let sectionLocked = previewOnly && index > 0
                SunTzuDivider()
                Button {
                    request.wrappedValue = ComicTarget(
                        chapter: chapter,
                        entry: .library,
                        start: page.panels.first?.id,
                        requiresFullChapter: sectionLocked
                    )
                } label: {
                    HStack(spacing: theme.metrics.gap) {
                        theme.type.dateText(String(format: "%02d", index + 1), role: .caption)
                            .foregroundStyle(theme.colors.accent)
                        Text(page.title(locale)).font(theme.type.action)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: sectionLocked ? theme.icons.locked : theme.icons.more).font(theme.type.caption)
                            .foregroundStyle(theme.colors.secondary)
                    }
                    .frame(minHeight: theme.metrics.hit)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SunTzuKeyStyle(.content))
                .accessibilityIdentifier("comics.jump." + page.id)
            }
        }
        .padding(.horizontal, theme.metrics.small)
    }
}

@available(iOS 17, *)
private struct ComicVolumeStyle: ButtonStyle {
    let chapter: ComicChapter
    let source: Namespace.ID?
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let k = theme.controls, c = theme.colors, m = theme.metrics
        let shape = RoundedRectangle(cornerRadius: m.compactCardRadius, style: .continuous)
        let down = configuration.isPressed
        let over = enabled && hovering && !down
        let depth = down ? m.pressDepth : (over ? -k.hoverLift : 0)
        let lift = max(0, k.lift - depth)
        let shade = theme.highContrast ? k.contrastShade : k.shade.opacity(k.shadowOpacity)
        let animation = down ? Animation.easeOut(duration: theme.motion.keyDownDuration)
                             : theme.spring(theme.motion.snapDuration)
        let cover = configuration.label
            .font(theme.type.action)
            .foregroundStyle(c.ink)
            .background {
                // The cover travels down to meet the fixed edge of the pages.
                shape.fill(down ? k.well : (over ? k.hover : c.paper))
            }
            .offset(y: theme.reduceMotion ? 0 : depth)
        return Group {
            // Only the face is clipped for the zoom. Keep the page edge and shadows outside.
            if #available(iOS 18, *), let source {
                cover.matchedTransitionSource(id: chapter, in: source) {
                    $0.clipShape(.rect(cornerRadius: m.compactCardRadius))
                }
            } else {
                cover
            }
        }
            .background {
                if !theme.flat {
                    shape.fill(c.separator)
                        .offset(y: m.pressDepth)
                        .shadow(color: c.highlight.opacity(k.lightOpacity), radius: k.blur, x: -lift, y: -lift)
                        .shadow(color: shade, radius: k.blur, x: lift, y: lift)
                }
            }
            .scaleEffect(down && !theme.reduceMotion ? k.latchedScale : 1)
            .animation(theme.reduceMotion ? nil : animation, value: down)
            .animation(theme.spring(theme.motion.pressDuration), value: over)
            .opacity(enabled ? 1 : c.disabledOpacity)
            .contentShape(shape)
            .onHover { hovering = $0 }
    }
}

@available(iOS 17, *)
private struct ComicVolume: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage private var progress: String
    @State private var nearViewport = false
    let chapter: ComicChapter
    let previewOnly: Bool
    let completed: Bool
    let open: () -> Void

    init(chapter: ComicChapter, previewOnly: Bool, completed: Bool, open: @escaping () -> Void) {
        self.chapter = chapter
        self.open = open
        self.previewOnly = previewOnly
        self.completed = completed
        _progress = AppStorage(wrappedValue: "", chapter.progressKey)
    }

    private var titleOnCover: Bool { typeSize <= .xLarge }

    private var heading: Text {
        let number = Text(chapter.shelfNumber(locale))
            .font(theme.type.label)
            .foregroundColor(titleOnCover ? Color(red: 1, green: 0.86, blue: 0.65) : theme.colors.accent)
        let title = Text(chapter.title(locale))
            .font(locale.calendarIsChinese ? theme.type.subtitle : theme.type.action)
        return Text("\(number) · \(title)")
    }

    private var coverHeading: some View {
        let m = theme.metrics
        let ink = theme.colors.ink
        return heading
            .foregroundStyle(.white)
            .lineLimit(locale.calendarIsChinese ? 1 : nil)
            .minimumScaleFactor(0.8)
            .shadow(color: .black.opacity(0.65), radius: 1, y: 1)
            .padding(.horizontal, m.regular)
            .padding(.bottom, m.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                LinearGradient(stops: [
                    .init(color: ink.opacity(0), location: 0),
                    .init(color: ink.opacity(0.06), location: 0.2),
                    .init(color: ink.opacity(0.44), location: 0.55),
                    .init(color: ink.opacity(0.7), location: 1)
                ], startPoint: .top, endPoint: .bottom)
                .padding(.top, -m.padding)
            }
    }

    var body: some View {
        let m = theme.metrics
        let pages = chapter.pages
        let panels = chapter.volume?.panels ?? []
        let position = panels.firstIndex { $0.id == progress } ?? 0
        Button(action: open) {
            VStack(alignment: .leading, spacing: m.small) {
                // Measure every card, but load artwork only in and just beyond the viewport.
                let cover = ComicCover(coverID: chapter.volume?.shelfCover, ratio: 3 / 2, load: nearViewport)
                cover
                .overlay(alignment: .topTrailing) {
                    if completed {
                        HStack(spacing: 3) {
                            Image(systemName: theme.icons.check)
                            Text(locale.calendarText("已完读", "Read"))
                        }
                        .font(theme.type.label)
                        .foregroundStyle(theme.colors.onPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(theme.colors.ink.opacity(0.72), in: Capsule())
                        .padding(m.small)
                    } else if previewOnly {
                        HStack(spacing: 3) {
                            Image(systemName: theme.icons.locked)
                            Text(locale.calendarText("试读第1章", "Preview"))
                        }
                        .font(theme.type.label)
                        .foregroundStyle(theme.colors.onPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(theme.colors.accent.opacity(0.88), in: Capsule())
                        .padding(m.small)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if titleOnCover { coverHeading }
                }
                .clipShape(RoundedRectangle(cornerRadius: m.keyRadius, style: .continuous))
                .onGeometryChange(for: Bool.self) { proxy in
                    guard let viewport = proxy.bounds(of: .scrollView) else { return true }
                    return viewport.insetBy(dx: 0, dy: -proxy.size.height)
                        .intersects(CGRect(origin: .zero, size: proxy.size))
                } action: { nearViewport = $0 }
                VStack(alignment: .leading, spacing: m.small) {
                    if !titleOnCover { heading }
                    if position > 0, let page = pages.first(where: { $0.panels.contains { $0.id == progress } }) {
                        Text(locale.calendarText("续读 · ", "Resume · ") + page.title(locale))
                            .font(theme.type.caption).foregroundStyle(theme.colors.accent)
                        ProgressView(value: Double(position + 1), total: Double(panels.count))
                            .tint(theme.colors.accent)
                    } else {
                        Text(chapter.summary(locale))
                            .font(theme.type.caption).foregroundStyle(theme.colors.secondary)
                            .lineSpacing(m.tiny)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, m.regular)
                .padding(.bottom, m.tight)
            }
            .padding(m.fine)
            .multilineTextAlignment(.leading)
        }
        .accessibilityValue(completed
                            ? locale.calendarText("已完读", "Read")
                            : (previewOnly ? locale.calendarText("可试读第 1 章", "Chapter 1 preview available") : ""))
        .accessibilityIdentifier("comics.volume." + chapter.id)
    }
}

@available(iOS 17, *)
private struct ComicCover: View {
    @Environment(\.sunTzuTheme) private var theme
    let coverID: String?
    let ratio: CGFloat
    var load = true

    var body: some View {
        Color.clear.aspectRatio(ratio, contentMode: .fit)
            .overlay {
                if load, let id = coverID {
                    ArtworkImageView(ArtworkRequest(comic: id)) { bitmap in
                        if let image = bitmap?.image { Image(uiImage: image).resizable().scaledToFill() }
                        else { theme.colors.paper }
                    }
                } else if load {
                    Image(systemName: theme.icons.placeholder)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.metrics.keyRadius, style: .continuous))
            .accessibilityHidden(true)
    }
}

@available(iOS 17, *)
private struct ComicCardLabel: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let chapter: ComicChapter
    let title: String
    let subtitle: String

    var body: some View {
        let m = theme.metrics
        HStack(spacing: m.gap) {
            ComicCover(coverID: chapter.volume?.detailCover, ratio: 4 / 3)
                .frame(maxWidth: typeSize.isAccessibilitySize ? 84 : 120)
            VStack(alignment: .leading, spacing: m.small) {
                Text(title).font(theme.type.subtitle)
                Text(subtitle).font(theme.type.action).foregroundStyle(theme.colors.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: theme.icons.more).foregroundStyle(theme.colors.accent)
        }
        .padding(m.small).padding(.trailing, m.small)
        .multilineTextAlignment(.leading)
    }
}

@available(iOS 17, *)
public struct ComicDetailLink: View {
    @Environment(\.locale) private var locale
    @Environment(\.comicRequest) private var request
    let page: ComicPage

    public init(page: ComicPage) { self.page = page }

    public var body: some View {
        Button {
            request.wrappedValue = ComicTarget(chapter: page.chapter, entry: .detail, start: page.panels.first?.id)
        } label: {
            ComicCardLabel(chapter: page.chapter, title: locale.calendarText("原创漫画解读", "Original Comic"),
                           subtitle: page.chapter.title(locale))
        }
        .buttonStyle(SunTzuKeyStyle(.card))
        .accessibilityIdentifier("comics.openSection")
    }
}

@available(iOS 17, *)
private struct StrategyReader<Paywall: View>: View {
    private struct Frame: Identifiable {
        let section: Int
        let page: ComicPage
        let panel: ComicPanel
        var nextID: String?
        var id: String { panel.id }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.sunTzuTheme) private var theme
    @State private var currentChapter: ComicChapter
    @State private var position: String?
    @State private var pendingJump: String?
    @State private var collapsedSections: Set<String> = []
    @GestureState private var dragOffset: CGFloat?
    @State private var showReturnButton = false
    @State private var lastScroll = ContinuousClock.now
    @State private var openedAt = ContinuousClock.now
    @State private var reachedEnd = false
    @State private var completedChapterInSession: ComicChapter?
    @State private var showsPaywall = false
    @State private var fullAccessSnapshot: Bool
    @State private var deferredStartID: String?
    @State private var deferredSectionNumber: Int?
    let hasFullAccess: @MainActor () -> Bool
    let onChapterCompleted: (@MainActor (ComicChapter) -> Void)?
    let paywall: () -> Paywall

    init(chapter: ComicChapter,
         start: String? = nil,
         hasFullAccess: @escaping @MainActor () -> Bool,
         onChapterCompleted: (@MainActor (ComicChapter) -> Void)?,
         paywall: @escaping () -> Paywall) {
        self.hasFullAccess = hasFullAccess
        self.onChapterCompleted = onChapterCompleted
        self.paywall = paywall
        let unlocked = hasFullAccess()
        _fullAccessSnapshot = State(initialValue: unlocked)
        _currentChapter = State(initialValue: chapter)
        let preview = !ComicEntryPoint.library.allows(chapter, hasFullAccess: unlocked)
        let visiblePages = preview ? Array(chapter.pages.prefix(1)) : chapter.pages
        let initialFrames = Self.buildFrames(from: visiblePages)
        let saved = UserDefaults.standard.string(forKey: chapter.progressKey) ?? ""
        let candidate = preview ? nil : (start ?? saved)
        let first = initialFrames.first(where: { $0.id == candidate })?.id ?? initialFrames.first?.id
        _position = State(initialValue: first)
        _pendingJump = State(initialValue: first)
        if preview, let start,
           let sectionIdx = chapter.pages.firstIndex(where: { $0.panels.contains { $0.id == start } }),
           sectionIdx > 0 {
            _deferredStartID = State(initialValue: start)
            _deferredSectionNumber = State(initialValue: sectionIdx + 1)
        } else {
            _deferredStartID = State(initialValue: nil)
            _deferredSectionNumber = State(initialValue: nil)
        }
    }

    private static func buildFrames(from pages: [ComicPage]) -> [Frame] {
        var content = pages.enumerated().flatMap { index, page in
            page.panels.map { Frame(section: index + 1, page: page, panel: $0) }
        }
        for index in content.indices.dropLast() {
            content[index].nextID = content[index + 1].id
        }
        return content
    }

    private var isPreviewOnly: Bool {
        !ComicEntryPoint.library.allows(currentChapter, hasFullAccess: fullAccessSnapshot)
    }

    private var visiblePages: [ComicPage] {
        let all = currentChapter.pages
        return isPreviewOnly ? Array(all.prefix(1)) : all
    }

    private var frames: [Frame] {
        Self.buildFrames(from: visiblePages)
    }

    private var remainingSectionsCount: Int {
        max(0, currentChapter.pages.count - 1)
    }

    private func saveProgress(_ id: String?) {
        guard let id, !id.isEmpty else { return }
        UserDefaults.standard.set(id, forKey: currentChapter.progressKey)
    }

    private func evaluateCompletion(at index: Int, total: Int) {
        guard !isPreviewOnly, total > 0, index >= total - 1 else { return }
        reachedEnd = true
        if openedAt.duration(to: .now) >= .seconds(20) {
            ReadingProgressStore.markComicCompleted(currentChapter)
            completedChapterInSession = currentChapter
        }
    }

    private func switchToChapter(_ next: ComicChapter) {
        if reachedEnd, !isPreviewOnly, openedAt.duration(to: .now) >= .seconds(20) {
            ReadingProgressStore.markComicCompleted(currentChapter)
            completedChapterInSession = currentChapter
        }
        saveProgress(position)
        currentChapter = next
        fullAccessSnapshot = hasFullAccess()
        deferredStartID = nil
        deferredSectionNumber = nil
        collapsedSections.removeAll()
        reachedEnd = false
        openedAt = .now
        showReturnButton = false
        let preview = !ComicEntryPoint.library.allows(next, hasFullAccess: fullAccessSnapshot)
        let pages = preview ? Array(next.pages.prefix(1)) : next.pages
        let nextFrames = Self.buildFrames(from: pages)
        let saved = UserDefaults.standard.string(forKey: next.progressKey) ?? ""
        let target = preview ? nextFrames.first?.id : (nextFrames.first(where: { $0.id == saved })?.id ?? nextFrames.first?.id)
        position = target
        pendingJump = target
    }

    var body: some View {
        let m = theme.metrics
        let activeFrames = frames
        let current = activeFrames.firstIndex { $0.id == position } ?? 0
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                readerHeader { scrollToBeginning(proxy, in: activeFrames) }
                ProgressView(value: Double(current + 1), total: Double(max(1, activeFrames.count)))
                    .tint(theme.colors.accent)
                if isPreviewOnly {
                    previewBanner
                }
                ScrollView {
                    LazyVStack(spacing: m.inset) {
                        ForEach(activeFrames) { frame in
                            VStack(alignment: .leading, spacing: m.gap) {
                                if frame.panel.id == frame.page.panels.first?.id {
                                    sectionHeader(frame)
                                }
                                ComicPanelView(panel: frame.panel, nextID: frame.nextID)
                                if frame.panel.id == frame.page.panels.last?.id {
                                    commentary(frame.page)
                                }
                            }
                            .id(frame.id)
                            .task(id: pendingJump) {
                                // Re-anchor after LazyVStack has measured the actual dialogue and art.
                                guard pendingJump == frame.id else { return }
                                await Task.yield()
                                guard !Task.isCancelled, pendingJump == frame.id else { return }
                                proxy.scrollTo(frame.id, anchor: .top)
                                pendingJump = nil
                            }
                        }

                        if isPreviewOnly {
                            previewUnlockCard
                        } else if let next = currentChapter.nextChapter {
                            nextChapterCard(next)
                        }
                    }
                    .scrollTargetLayout()
                    .frame(maxWidth: 720)
                    .padding(m.inset)
                    .padding(.bottom, m.hit + m.inset)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { [showReturnButton] geometry in
                        showReturnButton ? geometry.frame(in: .scrollView).minY : 0
                    } action: { _ in
                        // Momentum can continue after the finger lifts.
                        lastScroll = .now
                    }
                }
                .scrollPosition(id: $position, anchor: .top)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 8)
                        .updating($dragOffset) { value, offset, _ in
                            let y = value.translation.height
                            guard abs(y - (offset ?? 0)) >= 8 else { return }
                            offset = y
                        }
                )
                .onChange(of: dragOffset) { previous, offset in
                    guard let offset else { return }
                    showReturnButton = current > 0 && offset > (previous ?? 0)
                    if showReturnButton { lastScroll = .now }
                }
                .onChange(of: current == 0) { _, atStart in
                    if atStart { showReturnButton = false }
                }
                .overlay(alignment: .bottomTrailing) {
                    ZStack {
                        if showReturnButton && current > 0 {
                            returnButton { scrollToBeginning(proxy, in: activeFrames) }
                                .padding(m.inset)
                                .transition(.opacity)
                                .task { await hideAfterScrolling() }
                        }
                    }
                    .animation(theme.reduceMotion ? nil : .easeOut(duration: 0.18), value: showReturnButton)
                }
            }
            .onChange(of: position) { _, id in
                saveProgress(id)
                if let id, let idx = activeFrames.firstIndex(where: { $0.id == id }) {
                    evaluateCompletion(at: idx, total: activeFrames.count)
                }
            }
            .onDisappear {
                saveProgress(position)
                if reachedEnd, !isPreviewOnly, openedAt.duration(to: .now) >= .seconds(20) {
                    ReadingProgressStore.markComicCompleted(currentChapter)
                    completedChapterInSession = currentChapter
                }
                if let completed = completedChapterInSession {
                    onChapterCompleted?(completed)
                }
            }
        }
        .background(theme.colors.paper.ignoresSafeArea())
        .foregroundStyle(theme.colors.ink)
        .tint(theme.colors.accent)
        .fullScreenCover(isPresented: $showsPaywall, onDismiss: {
            let nowUnlocked = hasFullAccess()
            fullAccessSnapshot = nowUnlocked
            if nowUnlocked, let jumpID = deferredStartID {
                position = jumpID
                pendingJump = jumpID
                deferredStartID = nil
                deferredSectionNumber = nil
            }
        }, content: paywall)
        .accessibilityAction(.escape) { dismiss() }
    }

    private var previewBanner: some View {
        let m = theme.metrics
        let bannerText: String = if let section = deferredSectionNumber {
            locale.calendarText(
                "本句对应第 \(section) 章 · 先试读第 1 章，解锁直达",
                "Quote in Ch. \(section) · Previewing Ch. 1, unlock to jump there"
            )
        } else {
            locale.calendarText(
                "免费试读第 1 章 · 本篇共 \(currentChapter.pages.count) 章",
                "Free Chapter 1 preview · \(currentChapter.pages.count) chapters total"
            )
        }
        return HStack(spacing: m.small) {
            Text(bannerText)
                .font(theme.type.caption)
                .foregroundStyle(theme.colors.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
            Spacer(minLength: m.small)
            Button { showsPaywall = true } label: {
                Text(locale.calendarText("解锁全篇", "Unlock All"))
                    .font(theme.type.label)
                    .foregroundStyle(theme.colors.onPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(theme.colors.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("comics.previewBanner.unlock")
        }
        .padding(.horizontal, m.inset)
        .padding(.vertical, m.small)
        .background(theme.colors.accent.opacity(0.08))
    }

    private var previewUnlockCard: some View {
        let m = theme.metrics
        let shape = RoundedRectangle(cornerRadius: m.compactCardRadius, style: .continuous)
        return VStack(spacing: m.gap) {
            Image(systemName: theme.icons.crown)
                .font(theme.type.symbol(size: 24, weight: .semibold))
                .foregroundStyle(theme.colors.premium)
                .accessibilityHidden(true)
            Text(locale.calendarText("第 1 章试读完毕", "End of Chapter 1 Preview"))
                .font(theme.type.heading)
                .foregroundStyle(theme.colors.ink)
            Text(locale.calendarText(
                "《\(currentChapter.title(locale))》后续还有 \(remainingSectionsCount) 章全彩漫画与实战解析。一次买断，永久畅读全部 49 篇 2,017 格兵法画卷。",
                "\(remainingSectionsCount) more full-color chapters await in \(currentChapter.title(locale)). Pay once to unlock all 49 comics forever."
            ))
                .font(theme.type.action)
                .foregroundStyle(theme.colors.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(m.fine)
                .fixedSize(horizontal: false, vertical: true)
            Button { showsPaywall = true } label: {
                Text(locale.calendarText("立即永久解锁全篇", "Unlock Full Comic Forever"))
                    .font(theme.type.subtitle)
                    .frame(maxWidth: .infinity, minHeight: m.hit)
            }
            .buttonStyle(SunTzuKeyStyle(.primary))
            .accessibilityIdentifier("comics.previewCard.unlock")
        }
        .padding(m.padding)
        .background(theme.colors.highlight.opacity(0.55), in: shape)
        .overlay { shape.strokeBorder(theme.colors.accent.opacity(0.28), lineWidth: 1) }
        .padding(.top, m.gap)
    }

    private func nextChapterCard(_ next: ComicChapter) -> some View {
        let m = theme.metrics
        let shape = RoundedRectangle(cornerRadius: m.compactCardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: m.gap) {
            Text(locale.calendarText("本篇已读完 · 继续下一篇", "Chapter Complete · Up Next"))
                .font(theme.type.caption)
                .foregroundStyle(theme.colors.accent)
            Button { switchToChapter(next) } label: {
                ComicCardLabel(
                    chapter: next,
                    title: next.shelfNumber(locale) + " · " + next.title(locale),
                    subtitle: next.summary(locale)
                )
            }
            .buttonStyle(SunTzuKeyStyle(.card))
            .accessibilityIdentifier("comics.nextChapter." + next.id)
        }
        .padding(m.inset)
        .background(theme.colors.highlight.opacity(0.35), in: shape)
        .overlay { shape.strokeBorder(theme.colors.separator) }
        .padding(.top, m.gap)
    }

    private func hideAfterScrolling() async {
        // One cancellable timer per appearance, without restarting a task on every frame.
        while !Task.isCancelled {
            let observed = lastScroll
            do {
                try await Task.sleep(until: observed.advanced(by: .seconds(2)), clock: .continuous)
            } catch { return }
            if lastScroll == observed {
                showReturnButton = false
                return
            }
        }
    }

    private func scrollToBeginning(_ proxy: ScrollViewProxy, in activeFrames: [Frame]) {
        guard let first = activeFrames.first else { return }
        showReturnButton = false
        withAnimation(theme.reduceMotion ? nil : .easeOut(duration: 0.28)) {
            if position == first.id {
                // The first panel can still be partially scrolled offscreen.
                proxy.scrollTo(first.id, anchor: .top)
            } else {
                position = first.id
            }
        }
    }

    private func returnButton(action: @escaping () -> Void) -> some View {
        let m = theme.metrics
        return Button(action: action) {
            ReaderRocket()
                .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                .frame(width: m.padding, height: m.padding)
                .foregroundStyle(theme.colors.accent)
                .frame(width: m.hit + m.fine, height: m.hit + m.fine)
                .background(theme.colors.paper.opacity(theme.highContrast ? 1 : 0.55), in: Circle())
                .overlay { Circle().strokeBorder(theme.colors.highlight.opacity(0.65)) }
                .shadow(color: theme.colors.ink.opacity(0.12), radius: m.fine, y: m.tiny)
                .opacity(theme.highContrast ? 1 : 0.82)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(locale.calendarText("回到开头", "Back to top"))
        .accessibilityIdentifier("comics.backToTop")
    }

    private func readerHeader(scrollToTop: @escaping () -> Void) -> some View {
        let m = theme.metrics
        return ZStack(alignment: .leading) {
            Text(currentChapter.title(locale))
                .font(theme.type.navigation)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: m.hit)
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: scrollToTop)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(locale.calendarText("双击回到开头", "Double-tap to scroll to the beginning"))
                .accessibilityAction { scrollToTop() }
                .accessibilityIdentifier("comics.scrollToTop")
                .padding(.horizontal, m.hit + m.small)
            Button { dismiss() } label: { Image(systemName: theme.icons.close) }
                .buttonStyle(SunTzuKeyStyle())
                .accessibilityLabel(locale.calendarText("收起漫画", "Close comic"))
                .accessibilityIdentifier("comics.close")
        }
        .padding(.horizontal, m.inset).padding(.vertical, m.gap)
        .frame(maxWidth: 760)
    }

    private func sectionHeader(_ frame: Frame) -> some View {
        Text(ComicChapter.sectionTitle(frame.page, number: frame.section, locale: locale))
            .font(theme.type.heading)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("comics.section." + frame.page.id)
            .padding(.top, theme.metrics.gap)
    }

    private func commentary(_ page: ComicPage) -> some View {
        let m = theme.metrics
        let expanded = !collapsedSections.contains(page.id)
        let shape = RoundedRectangle(cornerRadius: m.keyRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(theme.spring(0.25)) {
                    collapsedSections.formSymmetricDifference([page.id])
                }
            } label: {
                HStack(spacing: m.small) {
                    Image(systemName: "book").foregroundStyle(theme.colors.accent)
                    Text(locale.calendarText("原文与精读", "Text and Reflection"))
                        .font(theme.type.subtitle)
                    Spacer(minLength: m.small)
                    Image(systemName: "chevron.down")
                        .font(theme.type.symbol(size: 14, weight: .semibold))
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .foregroundStyle(theme.colors.secondary)
                }
                .padding(.vertical, m.fine)
                .frame(minHeight: m.hit + m.small)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? locale.calendarText("已展开", "Expanded") : locale.calendarText("已折叠", "Collapsed"))
            .accessibilityIdentifier("comics.commentary." + page.id)

            if expanded {
                VStack(alignment: .leading, spacing: m.inset) {
                    if let original = page.sourceText {
                        readingBlock(locale.calendarText("原文", "Original"), text: original(locale), isQuote: true)
                    }
                    readingBlock(locale.calendarText("释义", "Meaning"), text: page.meaning(locale))
                    readingBlock(locale.calendarText("今读", "Modern Reading"), text: page.modern(locale))
                }
                .padding(.top, m.fine)
                .padding(.bottom, m.margin)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, m.inset)
        .background(theme.colors.highlight.opacity(0.46), in: shape)
        .overlay { shape.strokeBorder(theme.colors.separator) }
    }

    private func readingBlock(_ label: String, text: String, isQuote: Bool = false) -> some View {
        let m = theme.metrics
        return VStack(alignment: .leading, spacing: m.tight) {
            HStack(spacing: m.regular) {
                Text(label)
                    .font(theme.type.action)
                    .foregroundStyle(theme.colors.accent)
                    .accessibilityAddTraits(.isHeader)
                    .layoutPriority(1)
                Rectangle().fill(theme.colors.separator).frame(height: m.hairline)
            }
            Text(text)
                .font(isQuote ? theme.type.subtitle : theme.type.text)
                .foregroundStyle(isQuote ? theme.colors.accent : theme.colors.ink)
                .lineSpacing(m.fine)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

@available(iOS 17, *)
private struct ReaderRocket: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 12, y: 1.5))
        path.addCurve(to: CGPoint(x: 16, y: 17), control1: CGPoint(x: 17, y: 6), control2: CGPoint(x: 17, y: 11))
        path.addLine(to: CGPoint(x: 8, y: 17))
        path.addCurve(to: CGPoint(x: 12, y: 1.5), control1: CGPoint(x: 7, y: 11), control2: CGPoint(x: 7, y: 6))
        path.closeSubpath()
        path.addEllipse(in: CGRect(x: 10, y: 8, width: 4, height: 4))
        for side: CGFloat in [-1, 1] {
            path.move(to: CGPoint(x: 12 + side * 4.5, y: 12))
            path.addQuadCurve(to: CGPoint(x: 12 + side * 8, y: 19), control: CGPoint(x: 12 + side * 8, y: 14))
            path.addLine(to: CGPoint(x: 12 + side * 4, y: 17))
        }
        path.move(to: CGPoint(x: 10, y: 20))
        path.addLine(to: CGPoint(x: 12, y: 22.5))
        path.addLine(to: CGPoint(x: 14, y: 20))
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}
#endif
