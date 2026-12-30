import SwiftUI
import UIKit
import SunTzuDailyCore

/// Preview and export lay out the same portrait in proportional coordinates.
struct ArtworkWallpaperCanvas: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var locale
    let page: ArtworkPage
    let image: UIImage?
    var showsQuote = true
    var inscriptionTransition: AnyTransition = .opacity

    var body: some View {
        GeometryReader { geometry in
            if let image {
                Image(uiImage: image)
                    .resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .overlay(alignment: .bottom) {
                        if showsQuote {
                            inscription(page.strategy, size: geometry.size)
                                .transition(inscriptionTransition)
                        }
                    }
            } else {
                theme.wallpaper.canvas
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showsQuote ? page.strategy.localizedQuote(locale) : locale.calendarText("仅插画", "Artwork Only"))
    }

    private func inscription(_ art: DailyStrategy, size: CGSize) -> some View {
        // A tablet loses more height to the center crop than a phone.
        let unit = min(size.width, size.height / 1.78)
        let right = art.wallAlign == .right
        let chinese = locale.calendarIsChinese
        let ink = Color(red: 0.055, green: 0.044, blue: 0.035)
        let font = unit * art.font / 100
        return VStack(alignment: right ? .trailing : .leading, spacing: unit * 0.022) {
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
                    .font(theme.type.canvas(size: unit * 0.042, chinese: true))
                    .foregroundStyle(Color(red: 1, green: 0.87, blue: 0.68))
                    .lineLimit(1).minimumScaleFactor(0.85)
            } else {
                let chars = CGFloat(art.quoteEn.count)
                let ratio: CGFloat = chars > 110 ? 0.044 : (chars > 75 ? 0.050 : 0.056)
                let enFont = unit * ratio
                Text(verbatim: art.quoteEn)
                    .font(theme.type.canvas(size: enFont, chinese: false, title: true))
                    .foregroundStyle(Color(red: 1, green: 0.97, blue: 0.90))
                    .lineSpacing(enFont * 0.16)
                    .multilineTextAlignment(right ? .trailing : .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: art.sourceEn)
                    .font(theme.type.canvas(size: unit * 0.034, chinese: false))
                    .foregroundStyle(Color(red: 1, green: 0.87, blue: 0.68))
                    .multilineTextAlignment(right ? .trailing : .leading)
                    .lineLimit(2).minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .shadow(color: .black, radius: unit * 0.003, y: unit * 0.003)
        .shadow(color: .black.opacity(0.65), radius: unit * 0.011, y: unit * 0.006)
        .frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
        .padding(.horizontal, size.width * 0.06)
        .padding(.bottom, size.height * art.wallInset)
        .background {
            GeometryReader { area in
                let fade = unit * 0.28
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: ink.opacity(art.wallShade), location: fade / (fade + area.size.height)),
                    .init(color: ink.opacity(0.58), location: 1)
                ], startPoint: .top, endPoint: .bottom)
                .padding(.top, -fade)
            }
        }
    }
}
