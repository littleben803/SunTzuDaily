import SunTzuDailyCore
import SwiftUI
import UIKit

struct ShareRequest: Identifiable {
    let id = UUID()
    let activityItems: [Any]
    let layout: WallpaperLayout?
    var usesFreeWallpaperGift = false
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let request: ShareRequest
    let onSaveToPhotos: () -> Void
    var onCompleted: ((_ savedToPhotos: Bool) -> Void)? = nil

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: request.activityItems, applicationActivities: nil)
        controller.completionWithItemsHandler = { activity, completed, _, error in
            if let layout = request.layout {
                let event: CalendarEvent
                if error != nil { event = .shareFailed }
                else if !completed { event = .shareCancelled }
                else { event = activity == .saveToCameraRoll ? .savedToPhotos : .shareCompleted }
                event.log(["layout": layout.analyticsName])
            }
            guard completed, error == nil else { return }
            let savedToPhotos = activity == .saveToCameraRoll
            if savedToPhotos {
                onSaveToPhotos()
            }
            onCompleted?(savedToPhotos)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct ShareCardDraft: Identifiable {
    let id = UUID()
    let illustration: Image
    let date: CalendarDate
    let art: DailyStrategy
}

private enum ShareCardTemplate: String, CaseIterable {
    case classic, letter, digest, square

    var size: CGSize { CGSize(width: 360, height: self == .square ? 360 : 480) }
    var requiresUnlock: Bool { self != .classic }

    func title(_ locale: Locale) -> String {
        switch self {
        case .classic: locale.calendarText("经典日签", "Classic")
        case .letter: locale.calendarText("宣纸信笺", "Letter")
        case .digest: locale.calendarText("深读长卡", "Reading")
        case .square: locale.calendarText("极简方图", "Square")
        }
    }
}

struct DailyShareStudio: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var settings: AppSettingsLibrary

    let card: ShareCardDraft
    var onShared: () -> Void = {}
    @State private var template: ShareCardTemplate = .classic
    @State private var hideFooter = false
    @State private var showsPaywall = false
    @State private var export: TodayCardExport?
    @State private var exportFailed = false
    @State private var toast: String?
    @State private var toastRevision = 0

    private var needsUnlock: Bool {
        !settings.hasFullAccess && (template.requiresUnlock || hideFooter)
    }

    private var canvas: TodayShareCanvas {
        TodayShareCanvas(illustration: card.illustration, date: card.date, art: card.art,
                         locale: locale, theme: theme, template: template, hideFooter: hideFooter)
    }

    var body: some View {
        let m = theme.metrics
        VStack(spacing: m.gap) {
            ZStack {
                Text(settings.text("日签工坊", "Share Card Studio"))
                    .font(theme.type.navigation)
                    .accessibilityAddTraits(.isHeader)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, m.hit + m.small)
                Button { dismiss() } label: {
                    Image(systemName: theme.icons.dismiss)
                        .font(theme.type.symbol(size: m.icon))
                        .frame(width: m.hit, height: m.hit)
                }
                .buttonStyle(SunTzuKeyStyle())
                .accessibilityLabel(settings.text("关闭", "Close"))
                .accessibilityIdentifier("studio.close")
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            GeometryReader { proxy in
                if proxy.size.width > proxy.size.height * 1.35 && proxy.size.height < 400 {
                    HStack(spacing: m.gutter) {
                        preview
                        ScrollView { controls.padding(.vertical, m.small) }
                            .scrollClipDisabled()
                            .frame(width: min(proxy.size.width * 0.54, m.contentWidth))
                    }
                } else if typeSize.isAccessibilitySize || proxy.size.height < 395 {
                    ScrollView {
                        VStack(spacing: m.inset) {
                            preview.frame(height: max(236, proxy.size.height * 0.55))
                            controls
                        }
                        .padding(.vertical, m.gap)
                    }
                } else {
                    VStack(spacing: m.inset) {
                        preview
                        controls
                    }
                }
            }
        }
        .frame(maxWidth: theme.metrics.contentWidth * 1.65)
        .padding(.horizontal, m.gutter)
        .padding(.vertical, m.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(theme.colors.ink)
        .background(theme.colors.paper.ignoresSafeArea())
        .presentationDetents([.large])
        .fullScreenCover(isPresented: $showsPaywall, onDismiss: {
            if settings.hasFullAccess { prepareShare() }
        }) {
            NavigationStack {
                LifetimePaywallView(entry: hideFooter ? .shareWatermark : .shareTemplate)
            }
        }
        .sheet(item: $export) { file in
            ActivityShareSheet(request: ShareRequest(activityItems: [file.url], layout: nil), onSaveToPhotos: {}) { saved in
                CalendarEvent.dailyCardShared.log()
                CalendarReviewPolicy.markDelightMoment()
                toast = saved ? settings.text("日签已保存到相册", "Card saved to Photos")
                              : settings.text("日签分享成功", "Card shared")
                toastRevision += 1
                onShared()
            }
        }
        .alert(settings.text("分享失败", "Unable to Share"), isPresented: $exportFailed) {
            Button(settings.text("知道了", "OK"), role: .cancel) {}
        } message: {
            Text(settings.text("无法生成卡片图片，请重试。", "Couldn’t create the card image. Please try again."))
        }
    }

    private var preview: some View {
        GeometryReader { proxy in
            let size = template.size
            let scale = min(proxy.size.width / size.width, proxy.size.height / size.height)
            canvas
                .scaleEffect(scale)
                .frame(width: size.width * scale, height: size.height * scale)
                .clipShape(RoundedRectangle(cornerRadius: theme.metrics.keyRadius, style: .continuous))
                .allowsHitTesting(false)
                .shadow(color: theme.colors.contact, radius: theme.depth.blur, y: theme.depth.offset)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(template.title(locale) + " · " + card.art.localizedQuote(locale))
        .accessibilityIdentifier("studio.preview")
        .overlay(alignment: .bottom) {
            if let toast {
                SunTzuToast(toast).padding(.bottom, theme.metrics.inset)
            }
        }
        .task(id: toastRevision) {
            guard toast != nil else { return }
            do { try await Task.sleep(for: .seconds(theme.motion.toastDuration)) } catch { return }
            toast = nil
        }
    }

    private var controls: some View {
        let m = theme.metrics
        return VStack(spacing: m.inset) {
            if typeSize.isAccessibilitySize {
                ScrollView(.horizontal, showsIndicators: false) {
                    templates.fixedSize(horizontal: true, vertical: false)
                }
                .scrollClipDisabled()
            } else {
                templates
            }
            Toggle(isOn: $hideFooter) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: m.tight) { footerLabel }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: m.fine) { footerLabel }
                }
            }
            .toggleStyle(SunTzuSwitchStyle())
            .accessibilityIdentifier("studio.hideFooter")
            .padding(.horizontal, m.gap)
            .padding(.vertical, m.fine)
            .sunTzuSurface(.raised, radius: m.keyRadius)

            Button(action: prepareShare) {
                Label(needsUnlock ? settings.text("永久解锁并分享日签", "Unlock & Share Card")
                                  : settings.text("分享 / 保存高清日签", "Share / Save HD Card"),
                      systemImage: needsUnlock ? theme.icons.crown : "square.and.arrow.up")
                    .font(theme.type.subtitle)
                    .frame(maxWidth: .infinity, minHeight: m.hit + m.small)
                    .padding(.horizontal, m.small)
            }
            .buttonStyle(SunTzuKeyStyle(.primary))
            .accessibilityIdentifier("studio.share")
        }
        .frame(maxWidth: m.contentWidth)
    }

    @ViewBuilder private var footerLabel: some View {
        Text(settings.text("隐藏底部推广水印", "Hide promotional footer"))
            .font(theme.type.action)
        if !settings.hasFullAccess {
            Text(settings.text("永久解锁", "Full Access"))
                .font(theme.type.label)
                .foregroundStyle(theme.colors.accent)
                .padding(.horizontal, theme.metrics.small)
                .padding(.vertical, theme.metrics.tiny)
                .background(theme.colors.accent.opacity(theme.list.badgeOpacity), in: Capsule())
        }
    }

    private var templates: some View {
        let m = theme.metrics
        return HStack(spacing: m.small) {
            ForEach(ShareCardTemplate.allCases, id: \.self) { option in
                let selected = option == template
                let locked = option.requiresUnlock && !settings.hasFullAccess
                Button { template = option } label: {
                    VStack(spacing: m.fine) {
                        Text(option.title(locale))
                            .font(theme.type.action)
                            .lineLimit(1).minimumScaleFactor(0.72)
                        HStack(spacing: m.fine) {
                            Image(systemName: option == .square ? "square" : "rectangle.portrait")
                            Text(verbatim: option == .square ? "1:1" : "3:4")
                            if locked {
                                Image(systemName: theme.icons.locked)
                            }
                        }
                        .font(theme.type.label)
                        .foregroundStyle(selected ? theme.colors.onPrimary : theme.colors.accent)
                    }
                    .padding(.horizontal, typeSize.isAccessibilitySize ? m.gap : m.tiny)
                    .padding(.vertical, m.small)
                    .frame(maxWidth: .infinity, minHeight: m.hit)
                }
                .buttonStyle(SunTzuKeyStyle(selected ? .primary : .standard))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityLabel(option.title(locale))
                .accessibilityValue(locked ? settings.text("需永久解锁", "Requires Full Access") : "")
                .accessibilityIdentifier("studio." + option.rawValue)
            }
        }
    }

    private func prepareShare() {
        guard export == nil else { return }
        guard !needsUnlock else {
            showsPaywall = true
            return
        }
        do {
            export = try TodayCardExport(canvas: canvas)
        } catch {
            exportFailed = true
        }
    }
}

/// The share sheet owns this temporary PNG only for the current presentation.
private final class TodayCardExport: Identifiable {
    let url: URL

    @MainActor
    init(canvas: TodayShareCanvas) throws {
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 3
        renderer.isOpaque = true
        guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        url = folder.appendingPathComponent("SunTzu-\(canvas.art.number).png")
        try data.write(to: url, options: .atomic)
    }

    deinit { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
}

private struct TodayShareCanvas: View {
    let illustration: Image
    let date: CalendarDate
    let art: DailyStrategy
    let locale: Locale
    let theme: SunTzuTheme

    let template: ShareCardTemplate
    let hideFooter: Bool
    private var size: CGSize { template.size }

    private var brandLine: String {
        locale.calendarText("孙子兵法日历 · 每日一策", "Sun Tzu Daily · The Art of War")
    }

    private var storeHint: String {
        locale.calendarText("App Store 搜索「孙子兵法日历」", "Available on the App Store")
    }

    private var sealMark: String {
        locale.calendarText("兵法", "SUN")
    }

    var body: some View {
        Group {
            switch template {
            case .classic, .square: fullBleed
            case .letter: letter
            case .digest: digest
            }
        }
        .frame(width: size.width, height: size.height)
        .foregroundStyle(theme.colors.ink)
        .background(theme.colors.paper)
        .clipped()
        .environment(\.locale, locale)
        .environment(\.sunTzuTheme, theme)
    }

    private var chinese: Bool { locale.calendarIsChinese }

    private func type(_ size: CGFloat, title: Bool = false) -> Font {
        theme.type.canvas(size: size, chinese: chinese, title: title)
    }

    private var dateLine: some View {
        HStack(spacing: 8) {
            Text(verbatim: String(format: "%02d", date.day))
                .font(theme.type.canvasNumber(size: 35))
                .foregroundStyle(theme.colors.date)
            CardDateMetadata(date: date, monthSize: 12, lunarSize: 9)
                .foregroundStyle(theme.colors.secondary)
            Spacer()
            Text(verbatim: art.localizedTitle(locale))
                .font(type(13, title: true))
                .lineLimit(1).minimumScaleFactor(0.65)
                .foregroundStyle(theme.colors.accent)
        }
        .frame(height: 40)
    }

    // The portrait crop bias moves with the amount clipped. For wide insets, keep
    // the subject at the same point in the source even when the excerpt wraps.
    private var landscapeFocusY: CGFloat {
        switch art.number {
        case "Q009", "Q014", "Q050", "Q096", "Q262", "Q341": 0.31
        case "Q003", "Q004", "Q012", "Q026", "Q040", "Q052", "Q066", "Q076",
             "Q104", "Q122", "Q130", "Q138", "Q150", "Q169", "Q237", "Q268",
             "Q277", "Q291", "Q292", "Q294", "Q296", "Q306", "Q311", "Q326",
             "Q335", "Q336", "Q345", "Q357": 0.35
        case "Q364": 0.385 // Both faces and the cloth between them.
        case "Q365": 0.45  // Keep the sails and the chain linking the ships together.
        case "Q015", "Q020", "Q021", "Q048", "Q060", "Q074", "Q085", "Q100",
             "Q109", "Q114", "Q116", "Q135", "Q136", "Q140", "Q146", "Q162",
             "Q166", "Q167", "Q173", "Q175", "Q178", "Q181", "Q182", "Q191",
             "Q206", "Q207", "Q210", "Q224", "Q231", "Q244", "Q256", "Q258",
             "Q284", "Q287", "Q290", "Q301", "Q303", "Q305", "Q323", "Q324",
             "Q325", "Q333", "Q343", "Q355": 0.47
        case "Q008", "Q017", "Q111", "Q362": 0.54
        default: 0.40
        }
    }

    private var painting: some View {
        GeometryReader { area in
            let size = area.size
            let scaledHeight = max(size.height, size.width * art.height / art.width)
            let travel = (scaledHeight - size.height) / 2
            let offset = scaledHeight * (0.5 - landscapeFocusY)
            illustration.resizable().scaledToFill()
                .frame(width: size.width, height: size.height)
                .offset(y: min(travel, max(-travel, offset)))
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Text(verbatim: brandLine).font(type(10, title: true))
            Spacer(minLength: 2)
            Text(verbatim: storeHint).font(type(9))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.top, 9)
        .overlay(alignment: .top) { Rectangle().frame(height: 0.5).opacity(0.32) }
    }

    private var attribution: some View {
        Text(verbatim: art.localizedSource(locale))
            .font(type(chinese ? 11.5 : 10.5))
            .foregroundStyle(theme.colors.accent)
            .lineLimit(chinese ? 1 : 2)
            .minimumScaleFactor(0.72)
    }

    private func quote(size: CGFloat) -> some View {
        let lines = art.localizedLines(locale)
        let limit = 310 / CGFloat(max(1, lines.map(\.count).max() ?? 1))
        return Text(verbatim: chinese ? lines.joined(separator: "\n") : art.quoteEn)
            .font(type(chinese ? min(size, limit) : size, title: true))
            .lineSpacing(3)
            .lineLimit(chinese ? lines.count : 4)
            .minimumScaleFactor(0.62)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var letter: some View {
        VStack(spacing: 13) {
            dateLine.padding(.horizontal, 3)
            painting
            VStack(spacing: 8) {
                quote(size: chinese ? 19 : 16)
                    .frame(maxWidth: 264) // Leave the gilded ridges on either side of the text clear.
                attribution
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 5)
            if !hideFooter {
                footer.foregroundStyle(theme.colors.secondary).padding(.horizontal, 3)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 17)
        .background { Image("GildedXuanPaper").resizable() }
    }

    private var digest: some View {
        let text = art.reading?.text(.modern, locale: locale)
        let excerpt = text?.split(whereSeparator: \.isNewline).last.map(String.init)
        return VStack(alignment: .leading, spacing: 9) {
            dateLine
            painting
            VStack(alignment: .leading, spacing: 5) {
                quote(size: chinese ? 18 : 15)
                attribution
            }
            if let excerpt {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Capsule().frame(width: 3, height: 12)
                        Text(locale.calendarText("今读 · 节选", "Today’s Reading · Excerpt"))
                            .font(type(12, title: true))
                    }
                    .foregroundStyle(theme.colors.accent)
                    Text(verbatim: excerpt)
                        .font(type(chinese ? 13 : 12))
                        .lineSpacing(3)
                        .lineLimit(10)
                        .minimumScaleFactor(0.65)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !hideFooter { footer.foregroundStyle(theme.colors.secondary) }
        }
        .padding(.horizontal, 19)
        .padding(.vertical, 14)
        .background(theme.colors.highlight.opacity(0.3))
    }

    private var fullBleed: some View {
        let overflow = max(0, size.width * art.height / art.width - size.height)
        let right = art.align == .right
        let chinese = locale.calendarIsChinese
        let ink = theme.colors.ink
        let vermilion = theme.colors.accent
        let square = template == .square
        let textScale: CGFloat = square ? 0.86 : 1
        let font = size.width * art.font / 100 * textScale
        return illustration.resizable().scaledToFill()
            .frame(width: size.width, height: size.height)
            .offset(y: overflow * art.cropBias * 0.5)
            .clipped()
            .overlay(alignment: .top) {
                HStack(alignment: .center, spacing: 9) {
                    Text(verbatim: String(format: "%02d", date.day))
                        .font(theme.type.canvasNumber(size: 38 * textScale))
                        .foregroundStyle(vermilion)
                    CardDateMetadata(date: date, monthSize: 13.5 * textScale, lunarSize: 11.5 * textScale, showsSolarTerm: true)
                        .foregroundStyle(vermilion)
                    Spacer(minLength: 0)
                    Text(verbatim: sealMark)
                        .font(theme.type.canvas(size: chinese ? 10.5 : 9, chinese: chinese, title: true))
                        .foregroundStyle(Color(red: 0.99, green: 0.96, blue: 0.91))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(vermilion.opacity(0.92), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                }
                .shadow(color: .white.opacity(0.75), radius: 1, y: 1)
                .padding(.horizontal, 20)
                .padding(.top, square ? 11 : 16)
                .padding(.bottom, 18)
                .background {
                    LinearGradient(stops: [
                        .init(color: theme.colors.paper.opacity(max(art.topWash, 0.72)), location: 0),
                        .init(color: theme.colors.paper.opacity(max(art.topWash * 0.82, 0.50)), location: 0.62),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                    .padding(.bottom, -24)
                }
            }
            .overlay(alignment: .bottom) {
                VStack(alignment: right ? .trailing : .leading, spacing: square ? 8 : 10) {
                    if chinese {
                        let displayLines = art.localizedLines(locale)
                        VStack(alignment: right ? .trailing : .leading, spacing: font * 0.09) {
                            ForEach(displayLines.indices, id: \.self) { index in
                                Text(verbatim: displayLines[index])
                            }
                        }
                        .font(theme.type.canvas(size: font, chinese: true, title: true))
                        .foregroundStyle(theme.colors.onPrimary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                        Text(verbatim: art.localizedSource(locale))
                            .font(theme.type.canvas(size: 14.5, chinese: true))
                            .foregroundStyle(theme.colors.playbookPeach)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    } else {
                        let chars = CGFloat(art.quoteEn.count)
                        let enFont: CGFloat = (chars > 110 ? 16.5 : (chars > 75 ? 18.5 : 20.5)) * textScale
                        Text(verbatim: art.quoteEn)
                            .font(theme.type.canvas(size: enFont, chinese: false, title: true))
                            .foregroundStyle(theme.colors.onPrimary)
                            .lineSpacing(enFont * 0.16)
                            .multilineTextAlignment(right ? .trailing : .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: art.sourceEn)
                            .font(theme.type.canvas(size: 12.5, chinese: false))
                            .foregroundStyle(theme.colors.playbookPeach)
                            .multilineTextAlignment(right ? .trailing : .leading)
                            .lineLimit(2).minimumScaleFactor(0.8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !hideFooter {
                        footer.foregroundStyle(theme.colors.paper.opacity(0.92))
                    }
                }
                .shadow(color: .black.opacity(0.85), radius: 2, y: 1)
                .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
                .padding(.horizontal, 22)
                .padding(.bottom, (square ? 12 : 16) + size.height * min(art.lift, 0.04))
                .background {
                    GeometryReader { area in
                        let fade = size.width * 0.32
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: ink.opacity(max(art.bottomShade, 0.52)), location: fade / (area.size.height + fade)),
                            .init(color: ink.opacity(0.86), location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                        .padding(.top, -fade)
                    }
                }
            }
    }
}

enum WallpaperExportError: LocalizedError {
    case renderingFailed
    case jpegEncodingFailed

    var errorDescription: String? { message(locale: .current) }

    func message(locale: Locale) -> String {
        switch self {
        case .renderingFailed:
            locale.calendarText("无法渲染高清壁纸", "Unable to render the wallpaper.")
        case .jpegEncodingFailed:
            locale.calendarText("无法生成 JPG 文件", "Unable to create the JPG file.")
        }
    }
}

@MainActor
enum WallpaperExporter {
    static func export(page: ArtworkPage, layout: WallpaperLayout, locale: Locale, theme: SunTzuTheme) async throws -> URL {
        try Task.checkCancellation()
        guard let request = page.imageRequest(maxPixels: 3200),
              let portrait = await ArtworkImageStore.shared.load(request) else {
            throw WallpaperExportError.renderingFailed
        }
        try Task.checkCancellation()
        let size = outputPixelSize
        let image = try renderArtwork(page, portrait: portrait.image, layout: layout, size: size, locale: locale, theme: theme)
        let name = "suntzudaily-\(page.id)-\(layout.rawValue)-\(Int(size.width))x\(Int(size.height)).jpg"
        return try await writeJPEG(image, filename: name)
    }

    static var outputPixelSize: CGSize {
        let native = portraitPixelSize
        let scale = min(1, 1440 / native.width, 3200 / native.height)
        return CGSize(width: floor(native.width * scale), height: floor(native.height * scale))
    }

    private static func renderArtwork(_ page: ArtworkPage, portrait: UIImage, layout: WallpaperLayout,
                                      size: CGSize, locale: Locale, theme: SunTzuTheme) throws -> CGImage {
        let canvas = ArtworkWallpaperCanvas(page: page, image: portrait, showsQuote: layout == .original)
            .environment(\.sunTzuTheme, theme)
            .environment(\.locale, locale)
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: canvas)
        renderer.proposedSize = ProposedViewSize(size)
        renderer.scale = 1
        renderer.isOpaque = true
        // A renderer-selected 10-bit RGB surface can fail JPEG encoding. Draw into
        // an opaque 8-bit sRGB bitmap directly, without a second full-size copy.
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: format)
        else { throw WallpaperExportError.renderingFailed }
        var image: CGImage?
        renderer.render { renderedSize, draw in
            guard renderedSize == size else { return }
            draw(context)
            image = context.makeImage()
        }
        guard let image else { throw WallpaperExportError.renderingFailed }
        return image
    }

    @concurrent
    private nonisolated static func writeJPEG(_ image: CGImage, filename: String) async throws -> URL {
        try Task.checkCancellation()
        guard let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.85), !data.isEmpty else {
            throw WallpaperExportError.jpegEncodingFailed
        }
        try Task.checkCancellation()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename, isDirectory: false)
        try data.write(to: url, options: .atomic)
        return url
    }

    static var portraitPixelSize: CGSize {
        let native = UIScreen.main.nativeBounds.size
        return CGSize(width: min(native.width, native.height), height: max(native.width, native.height))
    }
}

