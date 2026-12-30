#if os(iOS)
import SwiftUI

@available(iOS 17, *)
public struct SunTzuStatusView: View {
    public enum State { case empty, loading, locked, error }
    @Environment(\.sunTzuTheme) private var theme
    private let state: State
    private let message: String

    public init(_ state: State, message: String) {
        self.state = state
        self.message = message
    }

    public var body: some View {
        VStack(spacing: theme.metrics.gap) {
            Group {
                switch state {
                case .empty: Image(systemName: theme.icons.favorite)
                case .loading: SunTzuProgress()
                case .locked: Image(systemName: theme.icons.locked)
                case .error: Image(systemName: theme.icons.warning)
                }
            }
            .font(theme.type.heading).foregroundStyle(theme.colors.accent)
            Text(message).font(theme.type.action).multilineTextAlignment(.center)
        }
        .padding(theme.metrics.padding).frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

@available(iOS 17, *)
public enum SunTzuSurface { case flat, raised, inset, paper, lifted }

@available(iOS 17, *)
struct PaperSurface: View {
    @Environment(\.sunTzuTheme) private var theme
    let style: SunTzuSurface
    let radius: CGFloat

    var body: some View {
        let c = theme.colors, d = theme.depth
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let flat = theme.flat || style == .flat
        Group {
            if flat {
                shape.fill(c.paper)
            } else if style == .inset {
                shape.fill(c.paper
                    .shadow(.inner(color: c.shadow, radius: d.innerBlur / 2, x: d.inset, y: d.inset))
                    .shadow(.inner(color: c.highlight, radius: d.innerBlur / 2, x: -d.inset, y: -d.inset)))
            } else {
                let paper = style == .paper || style == .lifted
                let offset = style == .lifted ? d.lift : d.offset
                shape.fill(c.paper)
                    .shadow(color: c.highlight, radius: d.blur / 2, x: -d.offset, y: -d.offset)
                    .shadow(color: paper ? c.contact : c.shadow, radius: offset, x: d.offset / 2, y: offset)
                    .shadow(color: paper ? c.contact : .clear, radius: theme.metrics.stroke, y: theme.metrics.pressDepth)
            }
        }
        .overlay {
            if theme.highContrast || (theme.flat && style != .flat) {
                shape.strokeBorder(style == .inset ? c.accent : c.secondary, lineWidth: theme.metrics.stroke)
            }
        }
        .accessibilityHidden(true)
    }
}

@available(iOS 17, *)
public extension View {
    func sunTzuSurface(_ style: SunTzuSurface, radius: CGFloat) -> some View {
        background { PaperSurface(style: style, radius: radius) }
    }
}

/// Buttons, switches and dials share the same light source and pressed surface.
@available(iOS 17, *)
private struct ControlSurface<S: Shape>: View {
    @Environment(\.sunTzuTheme) private var theme
    let shape: S
    let fill: Color
    var inset = false
    var pressed = false
    var hovering = false

    var body: some View {
        let k = theme.controls, c = theme.colors
        let shade = theme.highContrast ? k.contrastShade : k.shade.opacity(k.shadowOpacity)
        if theme.flat {
            shape.fill(fill)
        } else if inset || pressed {
            let offset = k.inset + (pressed ? theme.metrics.pressDepth : 0)
            let light = c.highlight.opacity(pressed ? k.pressedLightOpacity : 1)
            shape.fill(fill
                .shadow(.inner(color: shade, radius: k.innerBlur, x: offset, y: offset))
                .shadow(.inner(color: light, radius: k.innerBlur, x: -offset, y: -offset)))
        } else {
            let lift = k.lift + (hovering ? k.hoverLift : 0)
            shape.fill(fill)
                .shadow(color: c.highlight.opacity(k.lightOpacity), radius: k.blur, x: -lift, y: -lift)
                .shadow(color: shade, radius: k.blur, x: lift, y: lift)
        }
    }
}

@available(iOS 17, *)
public extension EnvironmentValues {
    @Entry var sunTzuKeyPressed = false
}

@available(iOS 17, *)
public struct SunTzuKeyStyle: ButtonStyle {
    public enum Variant: Sendable { case standard, primary, card, content, interlocking }
    private let variant: Variant
    private let selected: Bool
    @Environment(\.sunTzuTheme) private var theme
    private let horizontalInset: CGFloat

    public init(_ variant: Variant = .standard, selected: Bool = false, horizontalInset: CGFloat = 0) {
        self.selected = selected
        self.variant = variant
        self.horizontalInset = horizontalInset
    }

    @ViewBuilder public func makeBody(configuration: Configuration) -> some View {
        if variant == .content {
            // Inline reading links and tappable illustrations already have their own surface.
            configuration.label.opacity(configuration.isPressed ? theme.controls.contentPressedOpacity : 1)
        } else {
            configuration.label
                .padding(.horizontal, horizontalInset)
                .environment(\.sunTzuKeyPressed, configuration.isPressed)
                .modifier(SunTzuKeyFace(pressed: configuration.isPressed, selected: selected, variant: variant))
        }
    }
}

/// The state preview renders the same face as SwiftUI buttons.
@available(iOS 17, *)
struct SunTzuKeyFace: ViewModifier {
    private let variant: SunTzuKeyStyle.Variant
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    private let pressed: Bool
    private let selected: Bool

    init(pressed: Bool, selected: Bool = false, variant: SunTzuKeyStyle.Variant = .standard) {
        self.pressed = pressed
        self.selected = selected
        self.variant = variant
    }

    #if DEBUG
    /// Freeze a reference pose in the gallery without requiring a pointer on iPhone.
    init(previewHover: Bool, pressed: Bool, selected: Bool, variant: SunTzuKeyStyle.Variant = .standard) {
        self.init(pressed: pressed, selected: selected, variant: variant)
        _hovering = State(initialValue: previewHover)
    }
    #endif

    private var appearance: SunTzuTheme.KeyAppearance {
        variant == .primary ? theme.controls.primary : theme.controls.standard
    }

    func body(content: Content) -> some View {
        let c = theme.colors, m = theme.metrics
        let over = enabled && hovering && !pressed
        let ink = selected ? c.selected : (pressed || over ? c.accent : c.ink)
        let foreground = appearance.foreground ?? (variant == .primary ? c.onPrimary : ink)
        let interlocking = variant == .interlocking
        let latched = interlocking && selected
        let travel = pressed ? m.pressDepth : (latched ? theme.controls.latchedDepth : 0)
        let lift = over && !selected ? theme.controls.hoverLift : 0
        let scale = pressed ? theme.controls.keyDownScale : (latched ? theme.controls.latchedScale : 1)
        let keyAnimation = interlocking && !theme.reduceMotion
            ? (pressed ? Animation.easeOut(duration: theme.motion.keyDownDuration) : theme.spring(theme.motion.selectionDuration))
            : theme.spring(theme.motion.pressDuration)
        content
            .font(theme.type.action)
            .foregroundStyle(foreground)
            .tint(foreground)
            .frame(minWidth: m.hit, minHeight: m.hit)
            .scaleEffect(interlocking && !theme.reduceMotion ? scale : 1)
            .offset(y: interlocking && !theme.reduceMotion ? travel - lift : 0)
            .contentShape(Rectangle())
            .background { surface(over: over).accessibilityHidden(true) }
            .offset(y: interlocking || theme.reduceMotion ? 0 : travel - lift)
            .opacity(enabled ? 1 : c.disabledOpacity)
            .animation(keyAnimation, value: pressed)
            .animation(theme.spring(theme.motion.selectionDuration), value: latched)
            .animation(theme.spring(theme.motion.pressDuration), value: over)
            .onHover { hovering = $0 }
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private func surface(over: Bool) -> some View {
        let k = theme.controls, c = theme.colors
        let paper: Color = if pressed || (selected && (theme.highContrast || theme.flat)) {
            k.deepWell
        } else if selected {
            over && variant != .interlocking ? c.paper : k.well
        } else {
            over && !theme.flat ? k.hover : c.paper
        }
        let radius = variant == .card ? theme.metrics.compactCardRadius : theme.metrics.keyRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let fill = appearance.background ?? (variant == .primary ? c.premium : paper)
        if variant == .interlocking && !theme.flat {
            // Fade the existing faces, keeping the paper color and the hit area fixed.
            let down = selected || pressed
            ZStack {
                ControlSurface(shape: shape, fill: fill, hovering: over)
                    .opacity(down ? 0 : 1)
                ControlSurface(shape: shape, fill: fill, inset: true, pressed: pressed)
                    .opacity(down ? 1 : 0)
            }
        } else {
            ControlSurface(shape: shape, fill: fill, inset: selected, pressed: pressed, hovering: over)
        }
    }
}

@available(iOS 17, *)
private struct SwitchTrack: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    let on: Bool

    var body: some View {
        let k = theme.controls, m = theme.metrics, c = theme.colors
        let size = m.switchHeight - 2 * m.fine
        ControlSurface(shape: Capsule(), fill: on ? k.switchBedOn : k.switchBed, inset: true)
            .overlay(alignment: on ? .trailing : .leading) {
                ControlSurface(shape: Circle(), fill: on ? k.thumbOn : k.thumb)
                    .overlay {
                        if differentiate {
                            Image(systemName: on ? theme.icons.check : theme.icons.dismiss)
                                .font(theme.type.label).foregroundStyle(on ? c.highlight : c.ink)
                        }
                    }
                    .frame(width: size, height: size)
                    .padding(m.fine)
            }
            .frame(width: m.switchWidth, height: m.switchHeight)
            .animation(theme.spring(theme.motion.snapDuration), value: on)
            .accessibilityHidden(true)
    }
}

@available(iOS 17, *)
public struct SunTzuSwitchStyle: ToggleStyle {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.layoutDirection) private var direction
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        let m = theme.metrics
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: m.gap) {
                configuration.label
                Spacer()
                SwitchTrack(on: configuration.isOn)
            }
            .frame(minHeight: m.hit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : theme.colors.disabledOpacity)
        .simultaneousGesture(DragGesture(minimumDistance: m.gap).onEnded { value in
            let dx = value.translation.width
            guard enabled, abs(dx) > abs(value.translation.height) else { return }
            configuration.isOn = direction == .leftToRight ? dx > 0 : dx < 0
        })
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

#if DEBUG
/// Keep the native slider's drag, keyboard and accessibility behavior in the tuning panel.
@available(iOS 17, *)
struct SunTzuTuningSlider: View {
    @Environment(\.sunTzuTheme) private var theme
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>
    let label: String
    let step: CGFloat

    var body: some View {
        let m = theme.metrics, c = theme.colors
        let diameter = m.switchHeight - 2 * m.fine
        let fraction = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        Slider(value: $value, in: range, step: step)
            .accessibilityLabel(label)
            .frame(minHeight: m.hit)
            .overlay {
                GeometryReader { proxy in
                    let offset = max(0, proxy.size.width - diameter) * min(1, max(0, fraction))
                    ZStack(alignment: .leading) {
                        ControlSurface(shape: Capsule(), fill: theme.controls.well, inset: true)
                            .frame(height: m.small)
                            .overlay(alignment: .leading) {
                                Capsule().fill(c.accent).frame(width: offset + diameter / 2, height: m.fine)
                            }
                        ControlSurface(shape: Circle(), fill: c.paper)
                            .frame(width: diameter, height: diameter)
                            .offset(x: offset)
                    }
                    .frame(maxHeight: .infinity)
                }
                .background(c.paper)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}
#endif

/// Discrete, accessible 270-degree dial for a bounded integer preference.
@available(iOS 17, *)
public struct SunTzuDial: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Binding private var value: Int
    private let range: ClosedRange<Int>
    private let label: String
    private let twoDigits: Bool

    public init(_ label: String, value: Binding<Int>, in range: ClosedRange<Int>, twoDigits: Bool = false) {
        self.twoDigits = twoDigits
        self.label = label
        _value = value
        self.range = range
    }

    public var body: some View {
        let m = theme.metrics
        let size = m.dialSize
        let fraction = min(1, max(0, Double(value - range.lowerBound) / Double(max(1, range.upperBound - range.lowerBound))))
        ZStack {
            ForEach(0...m.dialTicks, id: \.self) { index in
                Capsule().fill(theme.colors.secondary)
                    .frame(width: m.stroke, height: m.fine)
                    .offset(y: m.small - size / 2)
                    .rotationEffect(.degrees(-135 + 270 * Double(index) / Double(m.dialTicks)))
            }
            Circle().trim(from: 0, to: 0.75)
                .stroke(theme.colors.shadow, lineWidth: m.pressDepth)
                .rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * fraction)
                .stroke(theme.colors.accent, lineWidth: m.pressDepth)
                .rotationEffect(.degrees(135))
            ControlSurface(shape: Circle(), fill: theme.colors.paper).padding(m.inset)
            Capsule().fill(theme.colors.accent)
                .frame(width: m.pressDepth, height: m.gap)
                .offset(y: m.padding + m.fine - size / 2)
                .rotationEffect(.degrees(-135 + 270 * fraction))
            Text(verbatim: twoDigits ? String(format: "%02d", value) : String(value)).font(theme.type.font(.heading, face: .number))
                .foregroundStyle(theme.colors.accent)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .animation(theme.spring(theme.motion.pressDuration), value: value)
        .gesture(DragGesture(minimumDistance: 0).onChanged { point in
            let x = point.location.x - size / 2, y = point.location.y - size / 2
            guard enabled, hypot(x, y) > size / 6 else { return }
            value = theme.motion.dialValue(x: x, y: y, range: range, current: value)
        })
        .opacity(enabled ? 1 : theme.colors.disabledOpacity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label).accessibilityValue(String(value))
        .accessibilityAdjustableAction { action in
            guard enabled else { return }
            switch action {
            case .increment: if value < range.upperBound { value += 1 }
            case .decrement: if value > range.lowerBound { value -= 1 }
            @unknown default: break
            }
        }
    }
}

@available(iOS 17, *)
public struct SunTzuDayDigits: View {
    @Environment(\.sunTzuTheme) private var theme
    let day: Int
    let compact: Bool
    private var isToday = false

    public init(day: Int, compact: Bool = false) {
        self.day = day
        self.compact = compact
    }

    init(today day: Int) {
        self.init(day: day)
        isToday = true
    }

    public var body: some View {
        let m = theme.metrics
        let scale = compact ? m.compactRatio : 1
        HStack(spacing: 0) {
            ForEach([10, 1], id: \.self) { place in
                let n = day / place % 10
                Text(verbatim: String(n))
                    .font(isToday ? theme.type.font(.todayDay) : theme.type.date)
                    .monospacedDigit()
                    .foregroundStyle(theme.colors.date)
                    .contentTransition(theme.reduceMotion ? .identity : .numericText(value: Double(n)))
                    .animation(theme.spring(place == 1 ? theme.motion.snapDuration : theme.motion.settleDuration), value: n)
            }
        }
        .frame(minHeight: m.reelHeight * scale)
        .accessibilityElement(children: .ignore).accessibilityLabel(String(day))
    }
}
#endif
