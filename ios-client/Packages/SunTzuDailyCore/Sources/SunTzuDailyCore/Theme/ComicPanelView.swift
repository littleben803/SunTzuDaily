#if os(iOS)
import SwiftUI
import UIKit

@available(iOS 17, *)
@MainActor
public enum StrategyComics {
    @MainActor @Observable
    fileprivate final class Store {
        var index: ComicIndex?
    }

    private static let store = Store()
    private static let preparation = Task.detached(priority: .utility) {
        guard let raw = NSDataAsset(name: "StrategyIndex")?.data else { return ComicIndex(pages: []) }
        do {
            let data = raw.first == UInt8(ascii: "[") ? raw : try raw.sunTzuDecompressedZlib()
            return ComicIndex(pages: try JSONDecoder().decode([ComicPage].self, from: data))
        } catch {
            debugPrint("Invalid comic index: \(error)")
            return ComicIndex(pages: [])
        }
    }

    public static func prepare() async {
        guard store.index == nil else { return }
        let index = await preparation.value
        if store.index == nil { store.index = index }
    }

    static var index: ComicIndex? { store.index }
    public static var available: Bool { index?.byID.isEmpty == false }

    public static func page(for date: CalendarDate) -> ComicPage? {
        index?.byDay[date.month * 100 + date.day]
    }

    // Daily quotations point to their source passage, including library-only pages.
    public static func page(id: String) -> ComicPage? {
        index?.byID[id]
    }

    // Maintain the synchronous API for existing callers. The shelf and reader use ArtworkImageView.
    public static func artwork(_ id: String) -> UIImage? {
        if let cached = ArtworkImageStore.shared.cached(ArtworkRequest(comic: id)) { return cached.image }
        guard let bytes = NSDataAsset(name: "Comic-" + id)?.data else { return nil }
        return UIImage(data: bytes)
    }
}

@available(iOS 17, *)
struct ComicPaper: Sendable {
    let color: Color
    let isDark: Bool

    /// Sample only after decoding, off the main actor.
    static func sample(_ image: CGImage) -> ComicPaper? {
        let count = 33
        guard let edge = image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: 4)),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let sample = CGContext(data: nil, width: count, height: 1, bitsPerComponent: 8,
                                     bytesPerRow: count * 4, space: space,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = sample.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        sample.interpolationQuality = .high
        sample.draw(edge, in: CGRect(x: 0, y: 0, width: count, height: 1))

        // A median avoids tinting the margin when a flag or figure touches the edge.
        func median(_ channel: Int) -> Double {
            let values = (0..<count).map { pixels[$0 * 4 + channel] }.sorted()
            return Double(values[count / 2]) / 255
        }
        let (r, g, b) = withExtendedLifetime(sample) { (median(0), median(1), median(2)) }
        return ComicPaper(color: Color(.sRGB, red: r, green: g, blue: b),
                          isDark: 0.299 * r + 0.587 * g + 0.114 * b < 0.5)
    }
}

@available(iOS 17, *)
struct ComicPanelView: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var size
    let panel: ComicPanel
    let nextID: String?

    private func printed(_ line: ComicLine) -> Bool {
        guard line.mark != nil, !size.isAccessibilitySize else { return false }
        return locale.calendarIsChinese || (line.text.en.count <= 6 && panel.id != "s61")
    }

    var body: some View {
        ArtworkImageView(ArtworkRequest(comic: panel.id),
                         neighbors: nextID.map { [ArtworkRequest(comic: $0)] } ?? []) { bitmap in
            panelContent(bitmap)
        }
    }

    private func panelContent(_ bitmap: ArtworkBitmap?) -> some View {
        let m = theme.metrics
        let lines = panel.lines
        let speech = lines.filter { $0.type == .speech }
        let bubbles = speech.compactMap { $0.bubble(locale) }
        let useCaptions = size >= .xxLarge || bubbles.count != speech.count || (speech.count > 2 && size > .large)
        let captions = lines.filter { $0.type == .inscription && !printed($0) }
        let dark = bitmap?.paper?.isDark == true
        return VStack(alignment: .leading, spacing: 0) {
            if !useCaptions {
                ForEach(lines.filter { $0.type == .narration && $0.id == lines.first?.id }) { caption($0, dark: dark) }
            }
            PanelLayout(ratio: panel.ratio, bubbles: useCaptions ? [] : bubbles) {
                Color.clear.overlay {
                    if let image = bitmap?.image {
                        Image(uiImage: image).resizable().scaledToFit().accessibilityHidden(true)
                    }
                }
                    .overlay {
                        GeometryReader { geo in
                            ForEach(lines) { line in
                                if printed(line), let mark = line.mark {
                                    Text(line.text(locale))
                                        .font(theme.type.canvas(size: max(10, geo.size.width * mark.size * (locale.calendarIsChinese ? 1 : 0.62))))
                                        .fixedSize()
                                        .rotationEffect(.degrees(Double(mark.angle)))
                                        .position(x: geo.size.width * mark.point.x, y: geo.size.height * mark.point.y)
                                }
                            }
                        }
                    }
                if !useCaptions {
                    ForEach(speech) { line in
                        if let b = line.bubble(locale) {
                            Text(line.text(locale))
                                .font(theme.type.action)
                                .lineSpacing(m.tiny)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, speech.count > 2 ? m.fine : m.small)
                                .padding(.vertical, m.tight)
                                .frame(maxWidth: .infinity)
                                .background {
                                    let shape = ComicBalloonShape(
                                        tip: (b.tip.x - b.left) / b.width,
                                        length: (b.tip.y - b.bottom) / (panel.ratio * b.width)
                                    )
                                    shape.fill(theme.colors.highlight)
                                        .overlay { shape.stroke(theme.colors.ink, lineWidth: theme.highContrast ? 2 : 1.2) }
                                }
                        }
                    }
                }
            }
            ForEach(lines) { line in
                if useCaptions && line.type != .inscription || line.type == .narration && line.id != lines.first?.id {
                    caption(line, dark: dark)
                }
            }
            if !captions.isEmpty {
                Text(captions.map { $0.text(locale) }.joined(separator: " · "))
                    .font(theme.type.action).foregroundStyle(theme.colors.accent)
                    .padding(m.small)
            }
        }
        .foregroundStyle(theme.colors.ink)
        .background(bitmap?.paper?.color ?? theme.colors.paper)
        .clipShape(RoundedRectangle(cornerRadius: m.keyRadius))
        .overlay { RoundedRectangle(cornerRadius: m.keyRadius).strokeBorder(theme.colors.separator) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(panel.lines.map { line in
            [line.speaker?(locale), line.text(locale)].compactMap { $0 }.joined(separator: "，")
        }.joined(separator: "\n"))
    }

    private func caption(_ line: ComicLine, dark: Bool) -> some View {
        return VStack(alignment: .leading, spacing: theme.metrics.fine) {
            if let speaker = line.speaker {
                Text(speaker(locale)).font(theme.type.caption)
                    .foregroundStyle(dark ? theme.colors.highlight : theme.colors.accent)
            }
            Text(line.text(locale)).font(theme.type.text).lineSpacing(theme.metrics.fine)
                .foregroundStyle(dark ? theme.colors.highlight : theme.colors.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.metrics.gap)
    }
}

/// The artwork is subview zero. Text grows upward, extending the paper instead of cropping art.
@available(iOS 17, *)
private struct PanelLayout: Layout {
    let ratio: CGFloat
    let bubbles: [ComicBalloon]

    private func frames(_ width: CGFloat, _ views: Subviews) -> [CGRect] {
        let height = width / ratio
        var frames = [CGRect(x: 0, y: 0, width: width, height: height)]
        var top: CGFloat = 0
        // Measure lower replies first so an earlier, long question clears the entire reply.
        for (index, bubble) in bubbles.enumerated().reversed() {
            let w = bubble.width * width
            let h = views[index + 1].sizeThatFits(.init(width: w, height: nil)).height
            var box = CGRect(x: width * bubble.left, y: height * bubble.bottom - h, width: w, height: h)
            for reply in frames.dropFirst() where box.maxX > reply.minX && box.minX < reply.maxX {
                box.origin.y = min(box.minY, reply.minY - h - 10)
            }
            frames.insert(box, at: 1)
            top = min(top, box.minY - 10)
        }
        return frames.map { $0.offsetBy(dx: 0, dy: -top) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = max(1, proposal.width ?? 360)
        return CGSize(width: width, height: frames(width, subviews)[0].maxY)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, box) in zip(subviews, frames(bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + box.minX, y: bounds.minY + box.minY),
                       anchor: .topLeading, proposal: .init(box.size))
        }
    }
}

@available(iOS 17, *)
private struct ComicBalloonShape: Shape {
    let tip: CGFloat
    let length: CGFloat
    func path(in rect: CGRect) -> Path {
        let r = min(11, rect.height / 3, rect.width / 5)
        let x = rect.width * tip
        let base = min(rect.width - r - 7, max(r + 7, x * 0.72 + rect.width * 0.14))
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: r, y: 0))
        p.addLine(to: CGPoint(x: w-r, y: 0))
        p.addQuadCurve(to: CGPoint(x: w, y: r), control: CGPoint(x: w, y: 0))
        p.addLine(to: CGPoint(x: w, y: h-r))
        p.addQuadCurve(to: CGPoint(x: w-r, y: h), control: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: base+7, y: h))
        p.addLine(to: CGPoint(x: x, y: h + rect.width * length))
        p.addLine(to: CGPoint(x: base-7, y: h))
        p.addLine(to: CGPoint(x: r, y: h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h-r), control: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: 0, y: r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: .zero)
        p.closeSubpath()
        return p
    }
}
#endif
