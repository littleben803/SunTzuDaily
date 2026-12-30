import Foundation

enum ComicBook: String, CaseIterable {
    case artOfWar, stratagems

    var chapters: [ComicChapter] {
        ComicChapter.allCases.filter { $0.isStratagem == (self == .stratagems) }
    }

    func tabTitle(_ locale: Locale) -> String {
        switch self {
        case .artOfWar: locale.calendarText("孙子兵法", "The Art of War")
        case .stratagems: locale.calendarText("三十六计", "36 Stratagems")
        }
    }
}

public enum ComicAccessLevel: Equatable, Sendable {
    case full
    case firstSectionPreview
}

enum ComicEntryPoint: Sendable {
    case library, detail

    func accessLevel(for chapter: ComicChapter, hasFullAccess: Bool) -> ComicAccessLevel {
        if hasFullAccess { return .full }
        switch chapter {
        case .assessments, .campaign, .crossing, .relievingZhao:
            return .full
        default:
            return .firstSectionPreview
        }
    }

    func allows(_ chapter: ComicChapter, hasFullAccess: Bool) -> Bool {
        accessLevel(for: chapter, hasFullAccess: hasFullAccess) == .full
    }
}

public enum ComicChapter: String, Decodable, CaseIterable, Identifiable, Sendable {
    case assessments = "s"
    case campaign = "SZ-02"
    case planningAttack = "SZ-03"
    case disposition = "SZ-04"
    case momentum = "SZ-05"
    case weaknessAndStrength = "SZ-06"
    case maneuvering = "SZ-07"
    case nineVariations = "SZ-08"
    case onTheMarch = "SZ-09"
    case terrain = "SZ-10"
    case nineGrounds = "SZ-11"
    case fireAttack = "SZ-12"
    case intelligence = "SZ-13"
    case crossing = "t"
    case relievingZhao = "36-02"
    case borrowedBlade = "36-03"
    case waiting = "36-04"
    case opportunity = "36-05"
    case diversion = "36-06"
    case straw = "36-07"
    case chencang = "36-08"
    case acrossRiver = "36-09"
    case hiddenBlade = "36-10"
    case horseRace = "36-11"
    case smallOpening = "36-12"
    case stirGrass = "36-13"
    case borrowName = "36-14"
    case tigerMountain = "36-15"
    case releaseCaptive = "36-16"
    case brickJade = "36-17"
    case captureLeader = "36-18"
    case removeFuel = "36-19"
    case troubledWater = "36-20"
    case cicadaShell = "36-21"
    case closeTheGate = "36-22"
    case distantAllies = "36-23"
    case borrowPassage = "36-24"
    case replaceBeams = "36-25"
    case indirectWarning = "36-26"
    case feignedIgnorance = "36-27"
    case removeLadder = "36-28"
    case flowersOnTree = "36-29"
    case guestBecomesHost = "36-30"
    case beautyStratagem = "36-31"
    case emptyFort = "36-32"
    case counterEspionage = "36-33"
    case selfInflictedWound = "36-34"
    case linkedStratagems = "36-35"
    case withdrawToSurvive = "36-36"

    public var id: String { rawValue }
    var isStratagem: Bool { self == .crossing || rawValue.hasPrefix("36-") }

    // The first two releases use their original one-letter chapter keys.
    var ordinal: Int { Int(rawValue.suffix(2)) ?? 1 }
    var volumeGroup: Int { isStratagem ? 1 + (ordinal - 1) / 6 : 0 }

    func volumeGroupTitle(_ locale: Locale) -> String {
        switch volumeGroup {
        case 1: locale.calendarText("胜战计", "Winning Strategies")
        case 2: locale.calendarText("敌战计", "Confrontation")
        case 3: locale.calendarText("攻战计", "Attack")
        case 4: locale.calendarText("混战计", "Confusion")
        case 5: locale.calendarText("并战计", "Alliances")
        case 6: locale.calendarText("败战计", "Desperate Positions")
        default: book(locale)
        }
    }

    public func book(_ locale: Locale) -> String {
        isStratagem
            ? locale.calendarText("三十六计", "The Thirty-Six Stratagems")
            : locale.calendarText("孙子兵法", "The Art of War")
    }

    public func title(_ locale: Locale) -> String {
        switch self {
        case .assessments: locale.calendarText("计篇", "Initial Assessments")
        case .campaign: locale.calendarText("作战篇", "Waging War")
        case .planningAttack: locale.calendarText("谋攻篇", "Planning an Attack")
        case .disposition: locale.calendarText("形篇", "Disposition")
        case .momentum: locale.calendarText("势篇", "Momentum")
        case .weaknessAndStrength: locale.calendarText("虚实篇", "Weakness and Strength")
        case .maneuvering: locale.calendarText("军争篇", "Maneuvering")
        case .nineVariations: locale.calendarText("九变篇", "Nine Variations")
        case .onTheMarch: locale.calendarText("行军篇", "On the March")
        case .terrain: locale.calendarText("地形篇", "Terrain")
        case .nineGrounds: locale.calendarText("九地篇", "Nine Situations")
        case .fireAttack: locale.calendarText("火攻篇", "Fire")
        case .intelligence: locale.calendarText("用间篇", "Gathering Intelligence")
        case .crossing: locale.calendarText("瞒天过海", "Deceive Heaven to Cross the Sea")
        case .relievingZhao: locale.calendarText("围魏救赵", "Besiege Wei to Rescue Zhao")
        case .borrowedBlade: locale.calendarText("借刀杀人", "Kill with a Borrowed Knife")
        case .waiting: locale.calendarText("以逸待劳", "Wait at Ease for a Weary Foe")
        case .opportunity: locale.calendarText("趁火打劫", "Plunder a Burning House")
        case .diversion: locale.calendarText("声东击西", "Feint East, Strike West")
        case .straw: locale.calendarText("无中生有", "Create Something from Nothing")
        case .chencang: locale.calendarText("暗度陈仓", "Slip Through Chencang")
        case .acrossRiver: locale.calendarText("隔岸观火", "Watch the Fire Across the River")
        case .hiddenBlade: locale.calendarText("笑里藏刀", "Hide a Dagger Behind a Smile")
        case .horseRace: locale.calendarText("李代桃僵", "Sacrifice the Plum to Save the Peach")
        case .smallOpening: locale.calendarText("顺手牵羊", "Seize a Passing Opportunity")
        case .stirGrass: locale.calendarText("打草惊蛇", "Beat the Grass to Startle the Snake")
        case .borrowName: locale.calendarText("借尸还魂", "Give an Old Name New Life")
        case .tigerMountain: locale.calendarText("调虎离山", "Lure the Tiger off the Mountain")
        case .releaseCaptive: locale.calendarText("欲擒故纵", "Let Go to Gain Ground")
        case .brickJade: locale.calendarText("抛砖引玉", "Cast a Brick to Attract Jade")
        case .captureLeader: locale.calendarText("擒贼擒王", "Capture the Leader")
        case .removeFuel: locale.calendarText("釜底抽薪", "Remove the Firewood")
        case .troubledWater: locale.calendarText("浑水摸鱼", "Fish in Troubled Waters")
        case .cicadaShell: locale.calendarText("金蝉脱壳", "The Cicada Sheds Its Shell")
        case .closeTheGate: locale.calendarText("关门捉贼", "Close the Gate")
        case .distantAllies: locale.calendarText("远交近攻", "Befriend the Distant, Attack the Near")
        case .borrowPassage: locale.calendarText("假途伐虢", "Borrow a Road to Attack Guo")
        case .replaceBeams: locale.calendarText("偷梁换柱", "Replace the Beams")
        case .indirectWarning: locale.calendarText("指桑骂槐", "A Warning Meant for Another")
        case .feignedIgnorance: locale.calendarText("假痴不癫", "Feign Ignorance, Keep Your Wits")
        case .removeLadder: locale.calendarText("上屋抽梯", "Remove the Ladder")
        case .flowersOnTree: locale.calendarText("树上开花", "Flowers on a Tree")
        case .guestBecomesHost: locale.calendarText("反客为主", "When the Guest Becomes the Host")
        case .beautyStratagem: locale.calendarText("美人计", "The Beauty Stratagem")
        case .emptyFort: locale.calendarText("空城计", "The Empty Fort")
        case .counterEspionage: locale.calendarText("反间计", "Turning the Spy")
        case .selfInflictedWound: locale.calendarText("苦肉计", "The Self-Inflicted Wound")
        case .linkedStratagems: locale.calendarText("连环计", "Interlocking Stratagems")
        case .withdrawToSurvive: locale.calendarText("走为上计", "Retreat Is Best")
        }
    }

    public var nextChapter: ComicChapter? {
        let siblings = ComicChapter.allCases.filter { $0.isStratagem == isStratagem }
        guard let index = siblings.firstIndex(of: self), siblings.indices.contains(index + 1) else {
            return nil
        }
        return siblings[index + 1]
    }

    var progressKey: String { "suntzudaily.comics.\(rawValue).position.v1" }
}

public struct ComicText: Decodable, Sendable {
    let zh, en: String

    public func callAsFunction(_ locale: Locale) -> String {
        locale.calendarText(zh, en)
    }
}

struct ComicPoint: Decodable, Sendable {
    let x, y: CGFloat
}

struct ComicBalloon: Decodable, Sendable {
    // Fractional positions relative to the unlettered illustration.
    let left, width, bottom: CGFloat
    let tip: ComicPoint
}

struct ComicLine: Decodable, Identifiable, Sendable {
    enum Kind: String, Decodable { case narration, speech, inscription }
    struct Mark: Decodable, Sendable {
        let point: ComicPoint
        let size, angle: CGFloat
    }

    let id: String
    let type: Kind
    let text: ComicText
    let speaker: ComicText?
    let speakerID: String?
    let anchor: ComicPoint?
    let zh, en: ComicBalloon?
    let mark: Mark?

    func bubble(_ locale: Locale) -> ComicBalloon? { locale.calendarIsChinese ? zh : en }
}

struct ComicPanel: Decodable, Identifiable, Sendable {
    let id: String
    let sourceID: String
    let ratio: CGFloat
    let lines: [ComicLine]
}

public struct ComicPage: Decodable, Identifiable, Sendable {
    public let id: String
    public let chapter: ComicChapter
    let month: Int?
    let day: Int?
    public let cover: String
    public let title, quote, meaning, modern, example: ComicText
    public let original: ComicText?
    let panels: [ComicPanel]

    public var count: Int { panels.count }

    public func source(_ locale: Locale) -> String {
        let book = chapter.book(locale)
        let name = chapter.title(locale)
        return locale.calendarText("《\(book)·\(name)》", "\(book) · \(name)")
    }

    static func linked(to date: CalendarDate, in pages: [Self]) -> Self? {
        // A missing day means a library-only continuation. Legacy pages use December.
        pages.first { ($0.month ?? 12) == date.month && $0.day == date.day }
    }
}

/// Built once from the bundled index. Preserve page and panel order for progress and previews.
struct ComicIndex: Sendable {
    struct Volume: Sendable {
        let pages: [ComicPage]
        let panels: [ComicPanel]
        let shelfCover: String?
        let detailCover: String?

        init(pages: [ComicPage]) {
            self.pages = pages
            let panels = pages.flatMap(\.panels)
            self.panels = panels
            func cover(_ ratio: CGFloat) -> String? {
                panels.lazy.filter { $0.ratio > 1 }
                    .min { abs($0.ratio - ratio) < abs($1.ratio - ratio) }?.id
            }
            shelfCover = cover(3 / 2)
            detailCover = cover(4 / 3)
        }
    }

    let volumes: [ComicChapter: Volume]
    let byID: [String: ComicPage]
    let byDay: [Int: ComicPage]

    init(pages: [ComicPage]) {
        volumes = Dictionary(grouping: pages, by: \.chapter).mapValues(Volume.init)
        byID = Dictionary(pages.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        byDay = Dictionary(pages.compactMap { page in
            page.day.map { ((page.month ?? 12) * 100 + $0, page) }
        }, uniquingKeysWith: { first, _ in first })
    }
}
