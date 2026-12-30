#if os(iOS)
import SwiftUI

/// Neighbors are noninteractive previews. A missing neighbor produces edge resistance.
@available(iOS 17, *)
public struct SunTzuCardStack<Card: View>: View {
    public typealias Direction = SunTzuInteraction.Direction
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @GestureState private var touching = false
    @State private var axis: SunTzuInteraction.Axis?
    @State private var drag = CGSize.zero
    @State private var exiting: Direction?
    @State private var returning: Direction?
    @State private var returnRevision = 0
    private let card: Card
    private let neighbor: (Direction) -> Card?
    private let canChange: (Direction) -> Bool
    private let change: (Direction) -> Void
    private let boundary: (Direction) -> Void
    private let expand: () -> Void

    public init(onChange: @escaping (Direction) -> Void, onExpand: @escaping () -> Void,
                onBoundary: @escaping (Direction) -> Void = { _ in },
                canChange: @escaping (Direction) -> Bool = { _ in true },
                @ViewBuilder card: () -> Card, neighbor: @escaping (Direction) -> Card?) {
        self.card = card()
        self.neighbor = neighbor
        self.canChange = canChange
        self.change = onChange
        self.boundary = onBoundary
        self.expand = onExpand
    }

    private var direction: Direction { drag.width < 0 ? .next : .previous }
    private var pulling: CGFloat {
        axis == .vertical ? min(1, max(0, -drag.height / max(1, theme.motion.pullTravel))) : 0
    }

    public var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let preview = axis == .horizontal ? direction : returning
            let next = preview.flatMap(neighbor)
            let p = theme.reduceMotion ? 0 : pulling
            let x = axis == .horizontal && !theme.reduceMotion
                ? drag.width * (next == nil ? theme.motion.edgeResistance : 1) : 0
            let progress = min(1, abs(x) / max(1, width))
            let m = theme.metrics, motion = theme.motion
            let lift = max(p, min(1, abs(x) / max(1, motion.liftTravel)))
            let reveal = 1 - (1 - progress) * (1 - progress)
            let tilt = motion.paperTilt * Double(x / max(motion.liftTravel, abs(x), 1))
            let depth = theme.depth
            let shadow = depth.offset + (depth.lift - depth.offset) * lift
            ZStack {
                ForEach([2, 1], id: \.self) { index in
                    let depth = CGFloat(index)
                    PaperSurface(style: .paper, radius: m.cardRadius)
                        .overlay(alignment: .topTrailing) {
                            Capsule().fill(index == 1 ? theme.colors.accent : theme.colors.edge)
                                .frame(width: m.bookmarkWidth, height: m.bookmarkHeight)
                                .offset(y: m.bookmarkHeight * depth)
                        }
                        .rotationEffect(.degrees(m.paperAngle * depth * (1 + p)))
                        .offset(x: m.fine * depth, y: m.paperStep * depth * (1 + p))
                        .accessibilityHidden(true)
                }
                if let next, let preview, !theme.reduceMotion {
                    next.frame(width: width, height: proxy.size.height)
                        .sunTzuSurface(.paper, radius: m.cardRadius)
                        .scaleEffect(motion.backingScale + (1 - motion.backingScale) * reveal)
                        .rotationEffect(.degrees((1 - reveal) * Double(preview.rawValue) * m.paperAngle))
                        .offset(y: m.paperStep * (1 - reveal))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                card.frame(width: width, height: proxy.size.height)
                    .contentShape(Rectangle())
                    .background {
                        if theme.flat || theme.highContrast {
                            PaperSurface(style: .paper, radius: m.cardRadius)
                        } else {
                            // Cast the shadow from the paper, never from the full-resolution image.
                            RoundedRectangle(cornerRadius: m.cardRadius, style: .continuous)
                                .fill(theme.colors.paper)
                                .shadow(color: theme.colors.highlight, radius: depth.blur / 2, x: -depth.offset, y: -depth.offset)
                                .shadow(color: theme.colors.contact, radius: shadow, x: depth.offset / 2, y: shadow)
                                .shadow(color: theme.colors.contact.opacity(1 - lift), radius: m.stroke, y: m.pressDepth)
                        }
                    }
                    .rotation3DEffect(.degrees(tilt), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
                    .rotationEffect(.degrees(motion.pullRotation * p * 0.35 + motion.swipeRotation * x / max(1, width)))
                    .offset(x: x, y: -motion.cardLift * max(p, lift * 0.55))
            }
            .simultaneousGesture(gesture(width: width))
            .allowsHitTesting(exiting == nil)
            .onChange(of: touching) { _, active in
                if !active && exiting == nil && axis != nil { restore() }
            }
            .accessibilityAction(named: Text(locale.calendarText("展开", "Expand")), expand)
            .accessibilityAction(named: Text(locale.calendarText("前一天", "Previous day"))) {
                if canTurn(.previous) { change(.previous) } else { boundary(.previous) }
            }
            .accessibilityAction(named: Text(locale.calendarText("后一天", "Next day"))) {
                if canTurn(.next) { change(.next) } else { boundary(.next) }
            }
        }
        .padding(.bottom, theme.metrics.paperStep * 3)
    }

    private func canTurn(_ target: Direction) -> Bool {
        canChange(target) && neighbor(target) != nil
    }

    private func gesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: theme.motion.lockDistance)
            .updating($touching) { _, active, _ in active = true }
            .onChanged { value in
                guard exiting == nil else { return }
                if axis == nil { axis = theme.motion.axis(for: value.translation) }
                drag = value.translation
            }
            .onEnded { value in
                guard exiting == nil else { return }
                let motion = theme.motion
                switch motion.result(axis: axis, delta: value.translation, velocityX: value.velocity.width, width: width) {
                case .returnToStack: restore()
                case .expand:
                    // The reading transition takes over the lift without a separate spring back.
                    expand()
                    drag = .zero
                    axis = nil
                case .change(let target):
                    guard canTurn(target) else {
                        restore()
                        boundary(target)
                        return
                    }
                    if theme.reduceMotion {
                        restore()
                        change(target)
                        return
                    }
                    exiting = target
                    withAnimation(.easeOut(duration: motion.exitDuration), completionCriteria: .removed) {
                        drag.width = -CGFloat(target.rawValue) * (width + theme.metrics.padding * 4)
                    } completion: {
                        axis = nil
                        drag = .zero
                        exiting = nil
                        change(target)
                    }
                }
            }
    }

    private func restore() {
        // Keep the same artwork under the front card until it covers the stack again.
        returnRevision &+= 1
        let revision = returnRevision
        returning = axis == .horizontal && !theme.reduceMotion ? direction : nil
        withAnimation(theme.spring(theme.motion.settleDuration), completionCriteria: .removed) {
            drag = .zero
            axis = nil
        } completion: {
            if revision == returnRevision { returning = nil }
        }
    }
}
#endif
