import Foundation

public extension Notification.Name {
    static let sunTzuReadingProgressDidChange = Notification.Name("suntzudaily.readingProgressDidChange")
}

public struct ReadingProgressStore: Sendable {
    public static let readCardsKey = "progress.readCards.v1"
    public static let completedComicsKey = "progress.completedComics.v1"
    public static let readingDaysKey = "progress.readingDays.v1"
    public static let freeWallpaperGiftUsedKey = "wallpaper.freeGiftUsed.v1"
    public static let languagePreferenceKey = "settings.languagePreference.v1"
    public static let reminderEnabledKey = "reminder.daily.enabled.v1"
    public static let reminderHourKey = "reminder.daily.hour.v1"
    public static let reminderMinuteKey = "reminder.daily.minute.v1"

    public static let defaultReminderHour = 8
    public static let defaultReminderMinute = 0

    public static func readCardIDs(in defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: readCardsKey) ?? [])
    }

    public static func markCardRead(_ id: String, on date: Date = .now, in defaults: UserDefaults = .standard) {
        guard !id.isEmpty else { return }
        var ids = readCardIDs(in: defaults)
        let inserted = ids.insert(id).inserted
        if inserted {
            defaults.set(ids.sorted(), forKey: readCardsKey)
        }
        let dayAdded = recordReadingDay(date, in: defaults)
        if inserted || dayAdded {
            NotificationCenter.default.post(name: .sunTzuReadingProgressDidChange, object: nil)
        }
    }

    public static func completedComicIDs(in defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: completedComicsKey) ?? [])
    }

    public static func markComicCompleted(_ chapter: ComicChapter, on date: Date = .now, in defaults: UserDefaults = .standard) {
        var ids = completedComicIDs(in: defaults)
        let inserted = ids.insert(chapter.rawValue).inserted
        if inserted {
            defaults.set(ids.sorted(), forKey: completedComicsKey)
        }
        let dayAdded = recordReadingDay(date, in: defaults)
        if inserted || dayAdded {
            NotificationCenter.default.post(name: .sunTzuReadingProgressDidChange, object: nil)
        }
    }

    @discardableResult
    public static func recordReadingDay(_ date: Date = .now, timeZone: TimeZone = .current, in defaults: UserDefaults = .standard) -> Bool {
        let key = dayKey(for: date, timeZone: timeZone)
        var days = defaults.stringArray(forKey: readingDaysKey) ?? []
        guard !days.contains(key) else { return false }
        days.append(key)
        if days.count > 400 {
            days = Array(days.sorted().suffix(400))
        }
        defaults.set(days, forKey: readingDaysKey)
        return true
    }

    /// Consecutive reading days ending today or yesterday so a morning reader keeps their streak before today's read.
    public static func currentStreak(referenceDate: Date = .now, timeZone: TimeZone = .current, in defaults: UserDefaults = .standard) -> Int {
        let daySet = Set(defaults.stringArray(forKey: readingDaysKey) ?? [])
        guard !daySet.isEmpty else { return 0 }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: referenceDate)
        let todayKey = dayKey(for: today, timeZone: timeZone)
        let startDay: Date
        if daySet.contains(todayKey) {
            startDay = today
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
                  daySet.contains(dayKey(for: yesterday, timeZone: timeZone)) {
            startDay = yesterday
        } else {
            return 0
        }
        var streak = 0
        var cursor = startDay
        while daySet.contains(dayKey(for: cursor, timeZone: timeZone)) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }

    public static func hasFreeWallpaperGift(in defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: freeWallpaperGiftUsedKey)
    }

    public static func consumeFreeWallpaperGift(in defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: freeWallpaperGiftUsedKey)
        NotificationCenter.default.post(name: .sunTzuReadingProgressDidChange, object: nil)
    }

    public static func languagePreference(in defaults: UserDefaults = .standard) -> ContentLanguagePreference {
        guard let raw = defaults.string(forKey: languagePreferenceKey),
              let value = ContentLanguagePreference(rawValue: raw) else {
            return .system
        }
        return value
    }

    public static func setLanguagePreference(_ preference: ContentLanguagePreference, in defaults: UserDefaults = .standard) {
        defaults.set(preference.rawValue, forKey: languagePreferenceKey)
    }

    // Check before recording the first card. An explicit off choice also suppresses the offer.
    public static func shouldOfferReminderOnFirstRead(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: reminderEnabledKey) == nil && readCardIDs(in: defaults).isEmpty
    }

    public static func isReminderEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: reminderEnabledKey)
    }

    public static func setReminderEnabled(_ enabled: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: reminderEnabledKey)
    }

    public static func reminderTime(in defaults: UserDefaults = .standard) -> (hour: Int, minute: Int) {
        let hour = defaults.object(forKey: reminderHourKey) as? Int ?? defaultReminderHour
        let minute = defaults.object(forKey: reminderMinuteKey) as? Int ?? defaultReminderMinute
        return (min(23, max(0, hour)), min(59, max(0, minute)))
    }

    public static func setReminderTime(hour: Int, minute: Int, in defaults: UserDefaults = .standard) {
        defaults.set(min(23, max(0, hour)), forKey: reminderHourKey)
        defaults.set(min(59, max(0, minute)), forKey: reminderMinuteKey)
    }

    private static func dayKey(for date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
