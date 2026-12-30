import SunTzuDailyCore
import ImageIO
import SwiftUI
import UIKit
import WidgetKit

@MainActor
enum WidgetArtworkImages {
    private struct CacheKey: Equatable {
        let id: String
        let size: CGSize
        let scale: CGFloat
        let maxPixels: Int
        let anchor: CGPoint
    }

    // The extension renders synchronously and only needs the last snapshot size.
    private static var last: (key: CacheKey, image: UIImage)?
    private static let pressure: any DispatchSourceMemoryPressure = {
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { last = nil }
        source.activate()
        _ = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                                    object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { last = nil }
        }
        return source
    }()

    static func image(_ page: ArtworkPage, size: CGSize, scale: CGFloat, maxPixels: Int,
                      cropBias: CGFloat = 0) -> UIImage? {
        render(id: page.id, size: size, scale: scale, maxPixels: maxPixels,
               anchor: CGPoint(x: 0.5, y: 0.5 - cropBias)) {
            guard let url = page.artworkURL else { return nil }
            return CGImageSourceCreateWithURL(url as CFURL, nil)
        }
    }

    static func fixedImage(size: CGSize, scale: CGFloat) -> UIImage? {
        let name = "WidgetBeautyStratagem"
        // 红袖倾城: pan right in portrait and keep the eyes above center in wide crops.
        return render(id: name, size: size, scale: scale, maxPixels: 1847,
                      anchor: CGPoint(x: 0.56, y: 0.34)) {
            guard let bundle = SunTzuResources.bundle,
                  let data = NSDataAsset(name: name, bundle: bundle)?.data else { return nil }
            return CGImageSourceCreateWithData(data as CFData, nil)
        }
    }

    private static func render(id: String, size: CGSize, scale: CGFloat, maxPixels: Int,
                               anchor: CGPoint, load: () -> CGImageSource?) -> UIImage? {
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return nil }
        _ = pressure
        let key = CacheKey(id: id, size: size, scale: scale, maxPixels: maxPixels, anchor: anchor)
        if let last, last.key == key { return last.image }
        last = nil
        return autoreleasepool {
            guard let provider = load() else { return nil }
            let sourceSize = pixelSize(from: provider)
            guard sourceSize.width > 0, sourceSize.height > 0 else { return nil }
            // Limit output to the visible part of the aspect-fill crop, the original
            // sample density, and one megapixel, using hardware-downsampled thumbnails
            // so the widget extension never decompresses a full-resolution bitmap into RAM.
            let nativeScale = min(sourceSize.width / size.width, sourceSize.height / size.height)
            let sampling = min(1, CGFloat(maxPixels) / max(sourceSize.width, sourceSize.height))
            let density = min(scale, nativeScale * sampling, sqrt(1_000_000 / (size.width * size.height)))
            let width = max(1, Int((size.width * density).rounded()))
            let height = max(1, Int((size.height * density).rounded()))
            let w = CGFloat(width), h = CGFloat(height)
            let fill = max(w / sourceSize.width, h / sourceSize.height)
            let neededMaxPixels = min(
                maxPixels,
                max(256, Int(ceil(max(sourceSize.width, sourceSize.height) * fill)))
            )
            guard let source = CGImageSourceCreateThumbnailAtIndex(provider, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: neededMaxPixels,
                kCGImageSourceShouldCacheImmediately: false
            ] as CFDictionary) else { return nil }

            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: space,
                                          bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
            else { return nil }
            let actualFill = max(w / CGFloat(source.width), h / CGFloat(source.height))
            let drawWidth = CGFloat(source.width) * actualFill, drawHeight = CGFloat(source.height) * actualFill
            context.interpolationQuality = .high
            // Core Graphics has its origin at the bottom, SwiftUI at the top.
            context.draw(source, in: CGRect(x: (w - drawWidth) * anchor.x, y: (h - drawHeight) * (1 - anchor.y),
                                            width: drawWidth, height: drawHeight))
            guard let bitmap = context.makeImage() else { return nil }
            let image = UIImage(cgImage: bitmap)
            if bitmap.bytesPerRow * bitmap.height <= 4 * 1024 * 1024 { last = (key, image) }
            return image
        }
    }

    private static func pixelSize(from source: CGImageSource) -> CGSize {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let height = properties[kCGImagePropertyPixelHeight] as? CGFloat else {
            return .zero
        }
        let orientation = (properties[kCGImagePropertyOrientation] as? UInt32) ?? 1
        let swapped = orientation >= 5 && orientation <= 8
        return swapped ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }
}

/// Widget snapshots must be synchronous. Only in-app previews use the app's shared loader.
private struct WidgetArtworkBackground: View {
    @Environment(\.displayScale) private var scale
    let page: ArtworkPage
    let size: CGSize
    let maxPixels: Int
    var cropBias: CGFloat = 0

    var body: some View {
        if Bundle.main.bundleURL.pathExtension == "appex" {
            if let image = WidgetArtworkImages.image(page, size: size, scale: scale, maxPixels: maxPixels,
                                                     cropBias: cropBias) {
                content(image)
            }
        } else if let url = page.artworkURL {
            ArtworkImageView(ArtworkRequest(portrait: url, maxPixels: maxPixels)) { bitmap in
                if let image = bitmap?.image {
                    let overflow = max(0, size.width * image.size.height / image.size.width - size.height)
                    content(image, offset: overflow * cropBias)
                }
                else { Color.clear }
            }
        }
    }

    private func content(_ image: UIImage, offset: CGFloat = 0) -> some View {
        Image(uiImage: image).resizable().scaledToFill()
            .frame(width: size.width, height: size.height)
            .offset(y: offset)
            .clipped()
    }
}

struct ArtworkWidgetView: View {
    @Environment(\.displayScale) private var scale
    @Environment(\.locale) private var locale
    @Environment(\.sunTzuTheme) private var theme
    private var style: SunTzuTheme.Widget { theme.widget }
    let page: ArtworkPage
    let date: CalendarDate
    let family: WidgetFamily
    let display: DesktopWidgetDisplayPreferences
    var previewArtwork: ArtworkPage? = nil

    @ViewBuilder
    private func background(size: CGSize, split: Bool, small: Bool) -> some View {
        if display.usesDailyArtwork {
            let artwork = previewArtwork ?? page
            let bias = split ? max(0, artwork.strategy.cropBias) : 0
            WidgetArtworkBackground(page: artwork, size: size, maxPixels: small ? 1120 : 1847, cropBias: bias)
        } else if let image = WidgetArtworkImages.fixedImage(size: size, scale: scale) {
            Image(uiImage: image).resizable().frame(width: size.width, height: size.height)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let layout = WidgetCardLayout(size: size, family: family, style: style, fixed: !display.usesDailyArtwork)
            let lunar = display.showsLunarDate && locale.calendarIsChinese
                ? WidgetArtworkDate.lunar(date).map { locale.calendarChinese($0) }
                : nil
            let split = layout.medium
            let artStart: CGFloat = split ? 1.0 / 3 : 0
            let artSize = CGSize(width: size.width * (1 - artStart), height: size.height)
            ZStack(alignment: .trailing) {
                style.canvas
                background(size: artSize, split: split, small: layout.small)
                    .frame(width: size.width, height: size.height, alignment: .trailing)
                    .overlay {
                        if split {
                            LinearGradient(stops: style.fade, startPoint: UnitPoint(x: artStart, y: 0.5), endPoint: .trailing)
                        } else if !display.usesDailyArtwork || !display.usesDailyQuote {
                            // A fixed quote can land over a bright part of the illustration.
                            LinearGradient(colors: [.clear, style.ink.opacity(0.42)],
                                           startPoint: .center, endPoint: .bottom)
                        }
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    if display.showsDate || lunar != nil {
                        header(layout, lunar: lunar)
                            .layoutPriority(1)
                    }
                    Spacer(minLength: style.compactGap)
                    inscription(layout)
                        .frame(maxHeight: layout.inscriptionHeight, alignment: .bottom)
                }
                .frame(width: layout.textWidth, alignment: .leading)
                .padding(layout.inset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func header(_ layout: WidgetCardLayout, lunar: String?) -> some View {
        let stack = layout.stackedDate
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: -layout.day * 0.2))
            : AnyLayout(HStackLayout(spacing: layout.day * 0.15))
        return stack {
            if display.showsDate {
                Text(verbatim: String(format: "%02d", date.day))
                    .font(theme.type.canvasNumber(size: layout.day))
            }
            VStack(alignment: .leading, spacing: 1) {
                if display.showsDate {
                    let month = locale.calendarIsChinese
                        ? "\(date.month)月.\(date.displayDate(locale: locale, template: "EEEE"))"
                        : date.displayDate(locale: locale, template: "MMMEEE")
                    theme.type.resolved(locale: locale, size: .large)
                        .dateText(month, role: .caption, fixedSize: layout.month)
                }
                if let lunar {
                    Text(verbatim: lunar)
                        .font(theme.type.canvas(size: layout.lunar, chinese: true))
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(style.dateScale)
        .foregroundStyle(style.date)
        .compositingGroup()
        .sunTzuShadow(style.dateShadow, color: style.halo)
    }

    private func inscription(_ layout: WidgetCardLayout) -> some View {
        let quoteID = display.quoteContentID(for: page.id)
        let art = DailyArtworkCatalog.page(contentID: quoteID)?.strategy ?? page.strategy
        // Alignment follows the illustration even when the quote is fixed.
        let right = display.usesDailyArtwork && !layout.medium && (previewArtwork ?? page).strategy.align == .right
        let chinese = locale.calendarIsChinese
        let quote = art.localizedQuote(locale)
        let (text, points) = chinese ? layout.inscription(art.localizedLines(locale)) : (quote, layout.quote * 0.85)
        return VStack(alignment: right ? .trailing : .leading, spacing: layout.gap) {
            Text(verbatim: text)
                .font(theme.type.canvas(size: points, chinese: chinese, title: true))
                .lineSpacing(points * (chinese ? 0.06 : 0.12))
                .minimumScaleFactor(style.minimumScale)
                .foregroundStyle(layout.medium ? style.ink : Color.white)
                .accessibilityLabel(quote)
            if !layout.small {
                Text(verbatim: art.localizedSource(locale))
                    .font(theme.type.canvas(size: chinese ? layout.source : layout.source * 0.9, chinese: chinese))
                    .lineLimit(chinese ? 1 : 2)
                    .minimumScaleFactor(style.minimumScale)
                    .foregroundStyle(layout.medium ? style.mediumSourceInk : theme.card.sourceInk)
                    .layoutPriority(1)
            }
        }
        .multilineTextAlignment(right ? .trailing : .leading)
        .compositingGroup()
        .sunTzuShadow(style.textShadow, color: layout.medium ? style.halo : style.ink)
        .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
    }
}

private struct WidgetCardLayout {
    let small, medium, stackedDate: Bool
    let inscriptionHeight: CGFloat?
    let inset, day, month, lunar, quote, source, gap, textWidth: CGFloat
    private let lineBudget: CGFloat

    init(size: CGSize, family: WidgetFamily, style: SunTzuTheme.Widget, fixed: Bool) {
        small = family == .systemSmall
        medium = family == .systemMedium
        // Keep the face clear: text beside it on landscape cards and below it on square/portrait cards.
        let beside = fixed && family == .systemExtraLarge
        stackedDate = fixed && !medium && !beside
        inscriptionHeight = stackedDate ? size.height * 0.41 : nil
        if small || medium {
            let scale = min(1.15, size.height / 170)
            inset = (small ? style.compactPadding : style.padding) * scale
            day = (small ? style.daySmall : style.dayRegular) * scale
            month = (small ? style.monthSmall : style.monthRegular) * scale * (stackedDate ? 0.90 : 1)
            lunar = (small ? style.lunarSmall : style.lunarRegular) * scale
            quote = (small ? style.quoteSmall : style.quoteRegular) * scale
            source = 12 * scale
            gap = style.compactGap
        } else {
            let scale = min(1.2, min(size.width, size.height) / 364)
            inset = 18 * scale
            day = style.dayLarge * scale
            month = 18 * scale
            lunar = 15 * scale
            quote = style.quotePortrait * scale
            source = 15 * scale
            gap = style.lineGap
        }
        let fraction: CGFloat = medium ? 0.60 : (beside ? 0.52 : 1)
        textWidth = max(0, size.width * fraction - 2 * inset)
        if let inscriptionHeight {
            lineBudget = inscriptionHeight - (small ? 0 : source * 1.6 + gap)
        } else {
            lineBudget = size.height * (medium ? 0.44 : 0.55)
        }
    }

    func inscription(_ lines: [String]) -> (String, CGFloat) {
        func fitted(_ rows: [String]) -> (String, CGFloat)? {
            guard let longest = rows.map(\.count).max(), longest > 0 else { return nil }
            let points = min(quote, textWidth / CGFloat(longest), lineBudget / (CGFloat(rows.count) * 1.55))
            guard points >= quote * 0.85 else { return nil }
            return (rows.joined(separator: "\n"), points)
        }

        // Preserve the Today card's phrasing on wide widgets before allowing natural wrapping.
        if let original = fitted(lines) { return original }
        if !small, lines.count >= 4 {
            let pairs = stride(from: 0, to: lines.count, by: 2).map { lines[$0...].prefix(2).joined() }
            if let combined = fitted(pairs) { return combined }
        }
        return (lines.joined(), quote)
    }
}

enum WidgetArtworkDate {
    static func lunar(_ date: CalendarDate) -> String? {
        ArtworkLunarDate.text(year: date.year, month: date.month, day: date.day)
    }
}

struct ArtworkLockWidgetView: View {
    @Environment(\.locale) private var locale
    @Environment(\.sunTzuTheme) private var theme
    private var style: SunTzuTheme.Widget { theme.widget }
    let page: ArtworkPage
    let date: CalendarDate
    let family: WidgetFamily

    private func quote(_ size: CGFloat) -> some View {
        let chinese = locale.calendarIsChinese
        return Text(verbatim: page.strategy.localizedQuote(locale))
            .font(theme.type.canvas(size: chinese ? size : size * 0.88, chinese: chinese))
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dateBlock: some View {
        VStack(spacing: 0) {
            Text(String(date.day)).font(theme.type.canvasNumber(size: style.lockDay))
            theme.type.dateText(locale.calendarMonth(date.month), role: .label, fixedSize: style.lockMonth)
        }
    }

    private var lockArtwork: some View {
        GeometryReader { geometry in
            Rectangle().fill(style.maskInk)
                .mask {
                    WidgetArtworkBackground(page: page, size: geometry.size, maxPixels: 640)
                        .saturation(0).colorInvert()
                        .brightness(style.maskBrightness).contrast(style.maskContrast).luminanceToAlpha()
                }
                .opacity(style.maskOpacity)
        }
        .accessibilityHidden(true)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                dateBlock
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { lockArtwork.clipShape(Circle()) }
            case .accessoryRectangular:
                ViewThatFits(in: .vertical) {
                    HStack(spacing: theme.metrics.tight) {
                        dateBlock
                        quote(style.lockQuote)
                    }
                    ForEach(style.lockAlternatives, id: \.self) { size in
                        quote(size)
                    }
                }
                .padding(.horizontal, style.lineGap)
                .padding(.vertical, theme.metrics.tiny)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { lockArtwork }
            default:
                let label = "\(date.displayDate(locale: locale, template: "MMMd")) · \(locale.calendarText("孙子兵法日历", "Sun Tzu Daily"))"
                theme.type.dateText(label, role: .label, fixedSize: style.inline)
            }
        }
        .widgetAccentable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(date.displayDate(locale: locale)), \(page.strategy.localizedQuote(locale))")
    }
}
