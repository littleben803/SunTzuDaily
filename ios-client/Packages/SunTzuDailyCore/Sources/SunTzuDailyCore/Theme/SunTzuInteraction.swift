import Foundation

/// Presentation-only decisions. A host decides whether to allow navigation and how to load content.
public struct SunTzuInteraction: Sendable {
    public enum Direction: Int, Sendable { case previous = -1, next = 1 }
    public enum Axis: Sendable { case horizontal, vertical }
    public enum Result: Equatable, Sendable { case returnToStack, expand, change(Direction) }

    public var lockDistance: CGFloat = 7
    public var pullThreshold: CGFloat = 68
    public var detailDismissThreshold: CGFloat = 80
    public var pullTravel: CGFloat = 108
    public var swipeFraction: CGFloat = 0.22
    public var flickDistance: CGFloat = 32
    public var flickSpeed: CGFloat = 630
    public var edgeResistance: CGFloat = 0.14
    public var swipeRotation: Double = 8
    public var pullRotation: Double = -3
    public var cardLift: CGFloat = 18
    public var paperTilt: Double = 3.5
    public var liftTravel: CGFloat = 64
    public var unfoldDuration = 0.38
    public var bookmarkTravel: CGFloat = 3
    public var backingScale: CGFloat = 0.94
    public var pressDuration = 0.12
    public var keyDownDuration = 0.085
    public var tabReturnDuration = 0.22
    public var tabPressedScale: CGFloat = 0.98
    public var tabPressedOpacity = 0.86
    public var tabEntryOpacity = 0.58
    public var snapDuration = 0.22
    public var settleDuration = 0.30
    public var exitDuration = 0.26
    public var bounce = 0.17
    public var detailDuration = 0.25
    public var selectionDuration = 0.18
    public var toastDuration = 2.0
    public var fadeDuration = 0.15
    public var carouselDuration = 0.25
    public var modeResponse = 0.48
    public var cardResponse = 0.46
    public var damping = 0.86
    public var separationDuration = 0.20
    public var entranceDuration = 0.70
    public var entranceOffset: CGFloat = 22
    public var entranceScale: CGFloat = 0.97
    public var benefitDelay = 0.08
    public var phoneDelay = 0.12
    public var widgetDelay = 0.48
    public var sampleDelay = 0.28
    public var arrowInterval = 1.0 / 30
    public var arrowPeriod = 2.0
    public var arrowTravel: CGFloat = 7
    public var arrowScale: CGFloat = 0.12

    public func arrowProgress(elapsed: Double) -> CGFloat {
        guard elapsed.isFinite, arrowPeriod > 0 else { return 0 }
        let phase = max(0, elapsed).truncatingRemainder(dividingBy: arrowPeriod)
        return CGFloat((1 - cos(phase / arrowPeriod * 2 * .pi)) / 2)
    }

    public init() {}

    public func axis(for delta: CGSize) -> Axis? {
        guard hypot(delta.width, delta.height) >= lockDistance else { return nil }
        return abs(delta.width) > abs(delta.height) ? .horizontal : .vertical
    }

    public func result(axis: Axis?, delta: CGSize, velocityX: CGFloat, width: CGFloat) -> Result {
        guard let axis, width > 0 else { return .returnToStack }
        if axis == .vertical { return -delta.height >= pullThreshold ? .expand : .returnToStack }
        let x = delta.width
        let flick = abs(x) >= flickDistance && abs(velocityX) >= flickSpeed && x.sign == velocityX.sign
        guard abs(x) >= width * swipeFraction || flick else { return .returnToStack }
        return .change(x < 0 ? .next : .previous)
    }

    /// 270° arc with a dead zone below the knob. Crossing the gap must not jump between endpoints.
    public func dialValue(x: CGFloat, y: CGFloat, range: ClosedRange<Int>, current: Int) -> Int {
        guard x != 0 || y != 0 else { return current }
        let arc = 3 * CGFloat.pi / 4
        let angle = atan2(x, -y)
        guard abs(angle) <= arc else { return current }
        let steps = CGFloat(range.upperBound - range.lowerBound)
        return range.lowerBound + Int(((angle / arc + 1) * steps / 2).rounded())
    }
}

public enum SunTzuTab: String, CaseIterable, Sendable {
    case today, library, playbook, wallpaper, settings

    public func title(_ locale: Locale) -> String {
        switch self {
        case .today: locale.calendarText("今日", "Today")
        case .library: locale.calendarText("漫画", "Comics")
        case .wallpaper: locale.calendarText("壁纸", "Wallpaper")
        case .playbook: locale.calendarText("锦囊", "Playbook")
        case .settings: locale.calendarText("设置", "Settings")
        }
    }

    public func pageTitle(_ locale: Locale) -> String {
        switch self {
        case .library: locale.calendarText("原创漫画", "Original Comics")
        case .wallpaper: locale.calendarText("高清壁纸", "HD Wallpapers")
        default: title(locale)
        }
    }
}

public enum SunTzuReadingSection: CaseIterable, Sendable {
    case meaning, modern, example

    public func title(_ locale: Locale) -> String {
        switch self {
        case .meaning: locale.calendarText("古义", "Meaning")
        case .modern: locale.calendarText("今读", "Today")
        case .example: locale.calendarText("案例", "Example")
        }
    }
}
