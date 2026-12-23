import SunTzuDailyCore
import SwiftUI
import UIKit

struct ShareRequest: Identifiable {
    let id = UUID()
    let activityItems: [Any]
    let layout: WallpaperLayout?
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let request: ShareRequest
    let onSaveToPhotos: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: request.activityItems, applicationActivities: nil)
        guard let layout = request.layout else { return controller }
        controller.completionWithItemsHandler = { activity, completed, _, error in
            let event: CalendarEvent
            if error != nil { event = .shareFailed }
            else if !completed { event = .shareCancelled }
            else { event = activity == .saveToCameraRoll ? .savedToPhotos : .shareCompleted }
            event.log(["layout": layout.analyticsName])
            guard activity == .saveToCameraRoll, completed, error == nil else { return }
            onSaveToPhotos()
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// The share sheet owns this temporary PNG only for the current presentation.
final class TodayCardExport: Identifiable {
    let url: URL

    @MainActor
    init(illustration: Image, art: DailyStrategy, locale: Locale, theme: SunTzuTheme) throws {
        let canvas = TodayShareCanvas(illustration: illustration, art: art, locale: locale, theme: theme)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 3
        renderer.isOpaque = true
        guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        url = folder.appendingPathComponent("SunTzu-\(art.number).png")
        try data.write(to: url, options: .atomic)
    }

    deinit { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
}

private struct TodayShareCanvas: View {
    let illustration: Image
    let art: DailyStrategy
    let locale: Locale
    let theme: SunTzuTheme

    // A fixed 3:4 composition keeps the exported typography independent of the device.
    private let size = CGSize(width: 360, height: 480)

    var body: some View {
        let overflow = max(0, size.width * art.height / art.width - size.height)
        let right = art.align == .right
        let chinese = locale.calendarIsChinese
        let ink = Color(red: 0.055, green: 0.044, blue: 0.034)
        let font = size.width * art.font / 100
        illustration.resizable().scaledToFill()
            .frame(width: size.width, height: size.height)
            .offset(y: overflow * art.cropBias * 0.5)
            .clipped()
            .overlay(alignment: .bottom) {
                VStack(alignment: right ? .trailing : .leading, spacing: 12) {
                    if chinese {
                        let displayLines = art.localizedLines(locale)
                        VStack(alignment: right ? .trailing : .leading, spacing: font * 0.09) {
                            ForEach(displayLines.indices, id: \.self) { index in
                                Text(verbatim: displayLines[index])
                            }
                        }
                        .font(theme.type.canvas(size: font, chinese: true, title: true))
                        .foregroundStyle(Color(red: 1, green: 0.97, blue: 0.90))
                        .lineLimit(1).minimumScaleFactor(0.85)
                        Text(verbatim: art.localizedSource(locale))
                            .font(theme.type.canvas(size: 15, chinese: true))
                            .foregroundStyle(Color(red: 1, green: 0.87, blue: 0.68))
                            .lineLimit(1).minimumScaleFactor(0.85)
                    } else {
                        let chars = CGFloat(art.quoteEn.count)
                        let enFont: CGFloat = chars > 110 ? 17 : (chars > 75 ? 19 : 21)
                        Text(verbatim: art.quoteEn)
                            .font(theme.type.canvas(size: enFont, chinese: false, title: true))
                            .foregroundStyle(Color(red: 1, green: 0.97, blue: 0.90))
                            .lineSpacing(enFont * 0.16)
                            .multilineTextAlignment(right ? .trailing : .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: art.sourceEn)
                            .font(theme.type.canvas(size: 13, chinese: false))
                            .foregroundStyle(Color(red: 1, green: 0.87, blue: 0.68))
                            .multilineTextAlignment(right ? .trailing : .leading)
                            .lineLimit(2).minimumScaleFactor(0.8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .shadow(color: .black.opacity(0.85), radius: 2, y: 1)
                .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
                .padding(.horizontal, 24)
                .padding(.bottom, 28 + size.height * art.lift)
                .background {
                    GeometryReader { area in
                        let fade = size.width * 0.3
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: ink.opacity(art.bottomShade), location: fade / (area.size.height + fade)),
                            .init(color: ink.opacity(0.82), location: 1)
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

