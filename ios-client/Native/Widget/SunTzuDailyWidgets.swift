import SwiftUI
import WidgetKit
import SunTzuDailyCore

struct SunTzuEntry: TimelineEntry {
    let date: Date
    let calendarDate: CalendarDate
    let display: DesktopWidgetDisplayPreferences
    var languageCode = ContentLanguagePreference.system.resolvedLanguage()
}

struct SunTzuProvider: TimelineProvider {
    func placeholder(in context: Context) -> SunTzuEntry { entry(at: Date()) }

    func getSnapshot(in context: Context, completion: @escaping (SunTzuEntry) -> Void) {
        completion(entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SunTzuEntry>) -> Void) {
        let now = Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let nextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(3600)
        let current = entry(at: now)
        var entries = [current]
        // Keep tomorrow ready even if WidgetKit defers the midnight reload.
        switch context.family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            break
        default:
            if let tomorrow = try? CalendarDate.localDate(at: nextDay) {
                entries.append(SunTzuEntry(date: nextDay, calendarDate: tomorrow,
                                           display: current.display, languageCode: current.languageCode))
            }
        }
        completion(Timeline(entries: entries, policy: .after(nextDay)))
    }

    private func entry(at instant: Date) -> SunTzuEntry {
        let fallbackDate = try! CalendarDate(year: 2026, month: 1, day: 1)
        let localDate = (try? CalendarDate.localDate(at: instant)) ?? fallbackDate
        let defaults = DesktopWidgetDisplayPreferences.sharedDefaults
        let preferences = DesktopWidgetDisplayPreferences(defaults: defaults)
        var languageCode = defaults?.string(forKey: DesktopWidgetDisplayPreferences.languageCodeKey)
            ?? ContentLanguagePreference.system.resolvedLanguage()
        let verifiedFullAccess = defaults?.bool(forKey: DesktopWidgetDisplayPreferences.verifiedFullAccessKey) ?? false
        var hasFullAccess = verifiedFullAccess
        #if DEBUG
        languageCode = defaults?.string(forKey: DesktopWidgetDisplayPreferences.debugLanguageKey) ?? languageCode
        hasFullAccess = hasFullAccess || defaults?.bool(forKey: DesktopWidgetDisplayPreferences.mockFullAccessKey) == true
        #endif
        let display = preferences.resolved(hasFullAccess: hasFullAccess, languageCode: languageCode)
        return SunTzuEntry(date: instant, calendarDate: localDate,
                          display: display, languageCode: languageCode)
    }
}

struct SunTzuWidgetView: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var dateLocale
    @Environment(\.widgetFamily) private var family
    let entry: SunTzuEntry

    var body: some View {
        Group {
            if let page = DailyArtworkCatalog.page(for: entry.calendarDate) {
                ArtworkWidgetView(page: page, date: entry.calendarDate, family: family, display: entry.display)
                    .id("\(family)-\(entry.calendarDate.year)-\(entry.calendarDate.month)-\(entry.calendarDate.day)-\(entry.languageCode)")
            } else {
                theme.type.dateText(entry.calendarDate.displayDate(locale: dateLocale), role: .caption, fixedSize: theme.widget.inline)
            }
        }
        .containerBackground(for: .widget) { theme.widget.canvas }
        .widgetURL(AppRoute.date(entry.calendarDate).url)
    }
}

struct DesktopSunTzuWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: DesktopWidgetDisplayPreferences.widgetKind, provider: SunTzuProvider()) {
            SunTzuWidgetView(entry: $0)
                .environment(\.sunTzuTheme, SunTzuTheme())
                .environment(\.locale, Locale(identifier: $0.languageCode))
        }
        .configurationDisplayName(Text(Locale.current.calendarText("孙子兵法日历", "Sun Tzu Daily")))
        .description(Text(Locale.current.calendarText("查看当天日期与《美人计》插画和金句。永久解锁后，可分别开启每日更换。", "See today’s date with art and a quote from The Beauty Stratagem. Unlock daily updates for either or both.")))
        .supportedFamilies(desktopFamilies)
        .contentMarginsDisabled()
    }

    private var desktopFamilies: [WidgetFamily] {
        var families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
        if UIDevice.current.userInterfaceIdiom != .phone {
            families.append(.systemExtraLarge)
        }
        if #available(iOS 27.0, *) {
            families.append(.systemExtraLargePortrait)
        }
        return families
    }

}

struct LockScreenSunTzuWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: DesktopWidgetDisplayPreferences.lockScreenWidgetKind, provider: SunTzuProvider()) { entry in
            LockScreenEntryView(entry: entry)
                .environment(\.sunTzuTheme, SunTzuTheme())
                .environment(\.locale, Locale(identifier: entry.languageCode))
        }
        .configurationDisplayName(Text(Locale.current.calendarText("日历锁屏", "Lock Screen Calendar")))
        .description(Text(Locale.current.calendarText("以单色日期、插画与金句显示当天内容。", "Today’s date, artwork, and quote in monochrome.")))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct LockScreenEntryView: View {
    @Environment(\.sunTzuTheme) private var theme
    @Environment(\.locale) private var dateLocale
    let entry: SunTzuEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let page = DailyArtworkCatalog.page(for: entry.calendarDate) {
                ArtworkLockWidgetView(page: page, date: entry.calendarDate, family: family)
                    .widgetURL(AppRoute.date(entry.calendarDate).url)
            } else { legacyBody }
        }
    }

    private var legacyBody: some View {
        theme.type.dateText(entry.calendarDate.displayDate(locale: dateLocale), role: .caption, fixedSize: theme.widget.inline)
            .widgetURL(AppRoute.date(entry.calendarDate).url)
    }

}

@main
struct SunTzuDailyWidgetBundle: WidgetBundle {
    @WidgetBundleBuilder var body: some Widget {
        DesktopSunTzuWidget()
        LockScreenSunTzuWidget()
    }
}
