#if os(iOS)
import SwiftUI

@available(iOS 17, *)
public extension SunTzuTheme {
    struct Navigation: Sendable {
        public var scheme = ColorScheme.light
        public var titleScale: CGFloat = 0.8
        public var yearIconGap: CGFloat = 9
        public var yearIcon: CGFloat = 10
        public var yearInset: CGFloat = 13
        public var yearHeight: CGFloat = 38
        public var yearList = CGSize(width: 176, height: 308)
        public var dividerHeight: CGFloat = 22
        public var dividerOpacity = 0.8
    }

    struct ListStyle: Sendable {
        public var badge: CGFloat = 34
        public var badgeOpacity = 0.10
        public var guideIcon: CGFloat = 40
        public var guideOpacity = 0.85
        public var guideLineSpacing: CGFloat = 3
        public var dateSheetHeight: CGFloat = 440
        public var galleryGap: CGFloat = 22
        public var thumbnailGap: CGFloat = 5
        public var documentWidth: CGFloat = 680
        public var previewOverlay = Color.white.opacity(0.45)
    }

    struct Card: Sendable {
        public var vermilion = Color(red: 0.467, green: 0.06, blue: 0.035)
        public var quoteInk = Color(red: 1, green: 0.97, blue: 0.90)
        public var sourceInk = Color(red: 1, green: 0.87, blue: 0.68)
        public var lockBlur: CGFloat = 3
        public var lockIcon: CGFloat = 14
        public var lockSize: CGFloat = 32
        public var lockStroke: CGFloat = 0.75
        public var toastInset: CGFloat = 80
    }

    struct Paywall: Sendable {
        public var sectionGap: CGFloat = 26
        public var calendar: CGFloat = 42
        public var introCalendar: CGFloat = 26
        public var benefit = CGSize(width: 30, height: 34)
        public var introBenefit = CGSize(width: 25, height: 25)
        public var ruleHeight: CGFloat = 26
        public var ruleOpacity = 0.55
        public var leftPageGap: CGFloat = 34
        public var rightPageGap: CGFloat = 32
    }

    struct Onboarding: Sendable {
        public var dot: CGFloat = 8
        public var inactiveOpacity = 0.27
        public var skipWidth: CGFloat = 64
        public var wideInset: CGFloat = 32
        public var contentInset: CGFloat = 30
        public var pageWidth: CGFloat = 560
        public var modePadding: CGFloat = 3
        public var footerGap: CGFloat = 15
        public var modeInset: CGFloat = 35
        public var footerWidth: CGFloat = 440
        public var demoRadius: CGFloat = 4
        public var widgetRadius: CGFloat = 23
        public var tabletRadius: CGFloat = 28
        public var dateRatio: CGFloat = 0.21
        public var monthRatio: CGFloat = 0.066
        public var lunarRatio: CGFloat = 0.052
        public var demoDay: CGFloat = 43
        public var demoMonth: CGFloat = 11
        public var demoLunar: CGFloat = 9
        public var caption: CGFloat = 12
        public var phoneTime: CGFloat = 88
        public var phoneDate: CGFloat = 21
        public var tabletTime: CGFloat = 60
        public var tabletDate: CGFloat = 17
        public var illustration = Illustration()
    }

    struct Shadow: Sendable {
        public var opacity: Double
        public var radius: CGFloat
        public var x: CGFloat = 0
        public var y: CGFloat = 0
    }

    struct TextHalo: Sendable {
        public var offset: CGFloat
        public var radius: CGFloat
        public var blur: CGFloat = 1.4
    }

    /// Artwork inside the simulated iOS screens has its own color space and fixed design grid.
    struct Illustration: Sendable {
        public var widgetShadow = Shadow(opacity: 0.16, radius: 2, y: 2)
        public var phoneShadow = Shadow(opacity: 0.18, radius: 3, x: 1, y: 4)
        public var captionShadow = Shadow(opacity: 0.8, radius: 1.5, y: 1)
        public var frontShadow = Shadow(opacity: 0.32, radius: 0.9, y: 1.1)
        public var backShadow = Shadow(opacity: 0.23, radius: 0.6, y: 0.75)
        public var dateHalo = TextHalo(offset: 0.85, radius: 0.45)
        public var quoteBlur: CGFloat = 1
        public var phoneIcon: CGFloat = 20
        public var statusTime: CGFloat = 16
        public var statusIcon: CGFloat = 13
        public var appGlyph: CGFloat = 37
        public var dayLabel: CGFloat = 10
        public var dayNumber: CGFloat = 36
        public var cameraGlyph: CGFloat = 39
        public var locationGlyph: CGFloat = 28
        public var dialNumber: CGFloat = 6.5
        public var weatherGlyph: CGFloat = 32
        public var tabletClockOpacity = 0.80
        public var phoneClockOpacity = 0.84
        public var shortcutOpacity = 0.38
        public var rimOpacity = 0.08
        public var petalOpacity = 0.79
        public var inactiveDotOpacity = 0.5
        public var tabletScreenRadius: CGFloat = 17
        public var largeWidgetRadius: CGFloat = 18
        public var caseRadius: CGFloat = 40
        public var displayRadius: CGFloat = 38
        public var iconRadius: CGFloat = 13.5
        public var light = Color.white
        public var dark = Color.black
        public var blue = Color.blue
        public var cyan = Color.cyan
        public var yellow = Color.yellow
        public var orange = Color.orange
        public var red = Color.red
        public var petals: [Color] = [.yellow, .orange, .red, .pink, .purple, .blue, .teal, .green]
        public var cameraTop = Color(white: 0.9)
        public var cameraBottom = Color(white: 0.52)
        public var lens = Color(white: 0.4)
        public var pupil = Color(white: 0.1)
        public var map = Color(red: 0.73, green: 0.85, blue: 0.59)
        public var rule = Color(white: 0.84)
        public var phoneTop = Color(red: 0.40, green: 0.95, blue: 0.49)
        public var phoneBottom = Color(red: 0.02, green: 0.69, blue: 0.19)
        public var musicTop = Color(red: 1, green: 0.39, blue: 0.48)
        public var musicBottom = Color(red: 0.95, green: 0.08, blue: 0.24)
        public var dock = Material.ultraThin
        public var tabletDock = Material.thin
        public var shell = "IntroTitaniumPhone"
        public var flashlight = "flashlight.on.fill"
        public var camera = "camera.fill"
        public var cellular = "cellularbars"
        public var wifi = "wifi"
        public var battery = "battery.100percent"
        public var envelope = "envelope.fill"
        public var location = "location.north.circle.fill"
        public var cloud = "cloud.fill"
        public var phone = "phone.fill"
        public var message = "message.fill"
    }

    struct Wallpaper: Sendable {
        public var radius: CGFloat = 18
        public var rim = Color.white.opacity(0.85)
        public var rimWidth: CGFloat = 1.2
        public var innerInset: CGFloat = 1.5
        public var innerOpacity = 0.3
        public var nearOpacity = 0.24
        public var farOpacity = 0.18
        public var nearBlur: CGFloat = 3
        public var farBlur: CGFloat = 9
        public var nearOffset: CGFloat = 2
        public var farOffset: CGFloat = 7
        public var canvas = Color.white
    }

    struct Widget: Sendable {
        public var canvas = Color.white
        // Match the date ink in ArtworkCardFace.
        public var date = Color(red: 0.467, green: 0.06, blue: 0.035)
        public var ink = Color.black
        public var mediumSourceInk = Color(red: 0.48, green: 0.31, blue: 0.12)
        public var halo = Color.white
        public var previewRadius: CGFloat = 24
        public var lockRadius: CGFloat = 8
        public var padding: CGFloat = 12
        public var compactPadding: CGFloat = 9
        public var lineGap: CGFloat = 5
        public var compactGap: CGFloat = 3
        public var minimumScale: CGFloat = 0.72
        public var dateScale: CGFloat = 0.75
        public var dateShadow = Shadow(opacity: 0.9, radius: 2.1)
        public var textShadow = Shadow(opacity: 0.72, radius: 1.5)
        public var fade: [Gradient.Stop] {
            [.init(color: canvas, location: 0), .init(color: canvas.opacity(0.85), location: 0.1),
             .init(color: canvas.opacity(0.15), location: 0.3), .init(color: canvas.opacity(0), location: 0.4)]
        }
        public var maskInk = Color.primary
        public var maskOpacity = 0.18
        public var maskContrast = 8.0
        public var maskBrightness = 0.17
        public var previewInk = Color.white
        public var previewBackground = Color.black.opacity(0.8)
        public var daySmall: CGFloat = 31
        public var dayLarge: CGFloat = 64
        public var dayRegular: CGFloat = 41
        public var dayPortrait: CGFloat = 78
        public var monthSmall: CGFloat = 12
        public var monthLarge: CGFloat = 25
        public var monthRegular: CGFloat = 16
        public var monthPortrait: CGFloat = 23
        public var lunarSmall: CGFloat = 10
        public var lunarRegular: CGFloat = 13
        public var lunarPortrait: CGFloat = 20
        public var quoteSmall: CGFloat = 12
        public var quoteRegular: CGFloat = 16
        public var quotePortrait: CGFloat = 23
        public var lockDay: CGFloat = 28
        public var lockMonth: CGFloat = 9
        public var lockQuote: CGFloat = 11
        public var lockAlternatives: [CGFloat] = [10, 9, 8, 7, 6.5]
        public var inline: CGFloat = 12
    }
}
#endif
