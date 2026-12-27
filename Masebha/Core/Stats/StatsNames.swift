import Foundation

/// The names of days, months and counts on the statistics page, in the app's language. The digits
/// stay ASCII, like everywhere in the app.
nonisolated struct StatsNames {
    let language: AppLanguage
    /// The Hijri offset setting.
    let hijriOffset: Int
    private let weekdays: DateFormatter
    private let months: DateFormatter

    init(language: AppLanguage, hijriOffset: Int) {
        self.language = language
        self.hijriOffset = hijriOffset
        // Android's names: "الجمعة" in full (iOS would shorten it), "Fri" in English.
        weekdays = Self.formatter(language == .arabic ? "EEEE" : "EEE", language)
        months = Self.formatter("MMM", language)
    }

    /// "Fri" / "الجمعة".
    func weekday(_ day: StatsDay) -> String { weekdays.string(from: day.date) }

    /// The full name of a weekday number (1 = Sunday): "Friday" / "الجمعة".
    func fullWeekday(_ number: Int) -> String {
        let names = weekdays.standaloneWeekdaySymbols ?? weekdays.weekdaySymbols ?? []
        return names.indices.contains(number - 1) ? names[number - 1] : ""
    }

    /// The first day of a week: "18/12".
    func dayAndMonth(_ day: StatsDay) -> String {
        let parts = day.parts
        return "\(parts.day)/\(parts.month)"
    }

    /// The month that starts on `day`: "Dec", "Rajab", or with its year.
    func month(_ day: StatsDay, hijri: Bool, withYear: Bool = false) -> String {
        let name: String
        let year: Int
        if hijri {
            let parts = DhikrStats.hijri(day, offset: hijriOffset)
            let names = language == .arabic ? HijriDate.arabicMonthNames : HijriDate.englishMonthNames
            name = names[min(max(parts.month, 1), 12) - 1]
            year = parts.year
        } else {
            name = months.string(from: day.date)
            year = day.parts.year
        }
        return withYear ? "\(name) \(year)" : name
    }

    /// "18 Dec 2026" / "18 ديسمبر 2026".
    func date(_ day: StatsDay) -> String {
        let parts = day.parts
        return "\(parts.day) \(months.string(from: day.date)) \(parts.year)"
    }

    private static func formatter(_ format: String, _ language: AppLanguage) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.calendar = StatsDay.calendar
        formatter.timeZone = StatsDay.calendar.timeZone
        formatter.dateFormat = format
        return formatter
    }
}

/// Which form of a word goes with a number (≈ Android's plurals). Arabic has a form for 1, for 2,
/// for 3–10 and for 11–99.
nonisolated enum PluralForm: String {
    case one, two, few, many, other

    static func of(_ count: Int, _ language: AppLanguage) -> PluralForm {
        guard language == .arabic else { return count == 1 ? .one : .other }
        switch count {
        case 1: return .one
        case 2: return .two
        default:
            switch count % 100 {
            case 3...10: return .few
            case 11...99: return .many
            default: return .other
            }
        }
    }
}
