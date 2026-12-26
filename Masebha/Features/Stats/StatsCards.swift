import SwiftUI

// The cards of the statistics page and of its detail screen.

/// A card in the azkar cards' style (theme's card color, rounded, soft shadow).
struct StatsCard<Content: View>: View {
    let palette: ThemePalette
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color(argb: palette.card))
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
            )
            .accessibilityElement(children: .contain)
    }
}

/// A bar that fills from the reading side (the right in Arabic).
struct StatsBar: View {
    let value: Int
    let of: Int
    let color: Color

    var body: some View {
        let fraction = of > 0 ? min(1, max(0, Double(value) / Double(of))) : 0
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.2))
                Capsule().fill(color).frame(width: proxy.size.width * fraction)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

enum StatsText {
    /// "3 days in a row" / "3 أيام متتالية".
    static func daysInARow(_ days: Int) -> String {
        let form = PluralForm.of(days, Localizer.shared.language)
        return tr("stats.days_in_a_row.\(form.rawValue)", NumberText.grouped(days))
    }
}

// MARK: - The streak

/// The days in a row with dhikr, the longest run, and the last 7 days.
struct StatsStreakCard: View {
    let days: Set<StatsDay>
    let today: StatsDay
    let names: StatsNames
    let palette: ThemePalette

    /// The flame and the checked days, on every theme.
    private static let orange = Color(argb: 0xFFFF_8F00)

    var body: some View {
        let text = Color(argb: palette.text)
        let countedToday = days.contains(today)
        let streak = DhikrStats.currentStreak(days, today: today)
        let longest = DhikrStats.longestStreak(days)
        StatsCard(palette: palette) {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "flame.fill")   // faded until something is counted today
                        .font(.system(size: 38))
                        .foregroundStyle(countedToday ? Self.orange : text.opacity(0.35))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(streak == 0 ? tr("stats.streak.start") : StatsText.daysInARow(streak))
                            .appFont(23, .bold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .accessibilityIdentifier("stats.streak")
                        if longest > 0 {
                            Text(tr("stats.streak.longest", StatsText.daysInARow(longest)))
                                .appFont(14, .regular)
                                .opacity(0.75)
                                .accessibilityIdentifier("stats.longest")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(alignment: .top, spacing: 0) {
                    ForEach((0..<7).reversed(), id: \.self) { ago in
                        dayColumn(today.adding(-ago), text: text)
                    }
                }
                Text(countedToday ? tr("stats.streak.done") : (streak > 0 ? tr("stats.streak.keep") : tr("stats.streak.how")))
                    .appFont(14, .regular)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("stats.streakMessage")
            }
            .foregroundStyle(text)
        }
        .accessibilityIdentifier("stats.streakCard")
    }

    private func dayColumn(_ day: StatsDay, text: Color) -> some View {
        let counted = days.contains(day)
        let isToday = day == today
        return VStack(spacing: 5) {
            Circle()
                .fill(counted ? Self.orange : text.opacity(0.2))
                .frame(width: 26, height: 26)
                .overlay {
                    if counted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
            Text(isToday ? tr("stats.today") : names.weekday(day))
                .appFont(11, .regular)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .opacity(isToday ? 1 : 0.75)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(counted ? .isSelected : [])
    }
}

// MARK: - The total

/// The total of all azkar, "Reset all", and the way to the next round number.
struct StatsTotalCard: View {
    let total: Int
    let palette: ThemePalette
    let onResetAll: () -> Void

    var body: some View {
        let text = Color(argb: palette.text)
        StatsCard(palette: palette) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("stats.total"))
                            .appFont(14, .regular)
                            .opacity(0.75)
                        Text(NumberText.grouped(total))
                            .appFont(32, .bold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .accessibilityIdentifier("stats.total")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: onResetAll) {
                        Text(tr("more.reset_all"))
                            .appFont(13, .medium)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color(argb: 0xFFD3_2F2F)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("stats.resetAll")
                }
                if let milestone = DhikrStats.nextMilestone(total) {
                    VStack(alignment: .leading, spacing: 6) {
                        StatsBar(value: total, of: milestone, color: text)
                        Text(tr("stats.milestone", NumberText.grouped(milestone - total), NumberText.grouped(milestone)))
                            .appFont(13, .regular)
                            .opacity(0.75)
                            .accessibilityIdentifier("stats.milestone")
                    }
                }
            }
            .foregroundStyle(text)
        }
    }
}

// MARK: - Numbers

/// What it is, the number, and a detail such as its date.
struct StatsNumber: Identifiable {
    let label: String
    let value: String
    var detail = ""
    let id: String

    static func bestDay(_ daily: [DayCount], _ names: StatsNames) -> StatsNumber {
        let best = DhikrStats.bestDay(daily)
        return StatsNumber(label: tr("stats.best_day"), value: NumberText.grouped(best?.count ?? 0),
                           detail: best.map { names.date($0.day) } ?? "", id: "stats.bestDay")
    }

    /// How many days, and the first of them.
    static func since(_ label: String, days: Set<StatsDay>, _ names: StatsNames, id: String) -> StatsNumber {
        StatsNumber(label: label, value: NumberText.grouped(days.count),
                    detail: days.min().map { tr("stats.since", names.date($0)) } ?? "", id: id)
    }
}

/// Two or four numbers, two per line.
struct StatsNumbersCard: View {
    let numbers: [StatsNumber]
    let palette: ThemePalette

    var body: some View {
        StatsCard(palette: palette) {
            Grid(horizontalSpacing: 8, verticalSpacing: 18) {
                ForEach(Array(stride(from: 0, to: numbers.count, by: 2)), id: \.self) { index in
                    GridRow(alignment: .top) {
                        cell(numbers[index])
                        if index + 1 < numbers.count { cell(numbers[index + 1]) }
                    }
                }
            }
            .foregroundStyle(Color(argb: palette.text))
        }
    }

    private func cell(_ number: StatsNumber) -> some View {
        VStack(spacing: 3) {
            Text(number.label)
                .appFont(13, .regular)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .opacity(0.75)
            Text(number.value)
                .appFont(22, .bold)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier(number.id)
            if !number.detail.isEmpty {
                Text(number.detail)
                    .appFont(12, .regular)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .opacity(0.75)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
