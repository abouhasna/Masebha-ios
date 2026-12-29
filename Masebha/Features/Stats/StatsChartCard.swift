import SwiftUI

/// Which bars a chart shows: days, weeks or months, and how far back.
struct StatsChartPosition: Equatable {
    enum Unit: Hashable {
        case days, weeks, months
    }

    var unit: Unit = .days
    /// 0 = the latest 7, 1 = the 7 before them, …
    var page = 0
}

/// The counts of 7 days, weeks (from Friday) or months (Hijri or Gregorian), as bars (≈ StatsChart
/// on Android). The arrows go back to the earlier ones, 7 at a time. In Arabic the row runs right
/// to left, so the latest bar is on the left, as on Android.
struct StatsChartCard: View {
    let daily: [DayCount]
    let heading: String?
    let today: StatsDay
    @Binding var position: StatsChartPosition
    let palette: ThemePalette
    @Environment(AppEnvironment.self) private var environment

    private static let maxBarHeight: CGFloat = 100

    var body: some View {
        let settings = environment.settings
        let names = StatsNames(language: settings.language, hijriOffset: settings.hijriOffset)
        let hijri = settings.statsHijri
        let starts = barStarts(hijri: hijri, offset: settings.hijriOffset)
        let counts = DhikrStats.sums(daily, starts: starts)
        StatsCard(palette: palette) {
            VStack(spacing: 12) {
                if let heading {
                    Text(heading)
                        .appFont(17, .bold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                unitPicker
                HStack(spacing: 8) {
                    arrow("chevron.backward", label: tr("stats.older"), id: "stats.older",
                          enabled: (daily.first?.day).map { $0 < starts[0] } ?? false) { position.page += 1 }
                    VStack(spacing: 2) {
                        Text(title(starts, names, hijri: hijri))
                            .appFont(13, .regular)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .opacity(0.75)
                            .accessibilityIdentifier("stats.chartTitle")
                        Text(NumberText.grouped(counts.reduce(0, +)))
                            .appFont(24, .bold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .accessibilityIdentifier("stats.chartSum")
                    }
                    .frame(maxWidth: .infinity)
                    arrow("chevron.forward", label: tr("stats.newer"), id: "stats.newer",
                          enabled: position.page > 0) { position.page -= 1 }
                }
                bars(counts, starts, names, hijri: hijri)
                if position.unit == .months {
                    yearLine(hijri: hijri, offset: settings.hijriOffset)
                }
            }
            .foregroundStyle(Color(argb: palette.text))
        }
        .accessibilityIdentifier("stats.chart")
    }

    // MARK: Parts

    private var unitPicker: some View {
        Picker(tr("tab.stats"), selection: Binding(get: { position.unit },
                                                   set: { position = StatsChartPosition(unit: $0) })) {
            Text(tr("stats.days")).tag(StatsChartPosition.Unit.days)
            Text(tr("stats.weeks")).tag(StatsChartPosition.Unit.weeks)
            Text(tr("stats.months")).tag(StatsChartPosition.Unit.months)
        }
        .pickerStyle(.segmented)
        .environment(\.colorScheme, controlScheme)
        .accessibilityIdentifier("stats.units")
    }

    /// Apple's control in its dark style on a dark card: every choice stays readable.
    private var controlScheme: ColorScheme { ColorMath.isLight(palette.card) ? .light : .dark }

    private func arrow(_ symbol: String, label: String, id: String, enabled: Bool,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.25)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    /// The bars, scaled to the biggest count, each with its count above and its name below. The
    /// current one stands out.
    private func bars(_ counts: [Int], _ starts: [StatsDay], _ names: StatsNames, hijri: Bool) -> some View {
        let highest = max(1, counts.max() ?? 0)
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(counts.indices, id: \.self) { index in
                let latest = position.page == 0 && index == counts.count - 1
                VStack(spacing: 4) {
                    Text(NumberText.grouped(counts[index]))
                        .appFont(11, .regular)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color(argb: palette.text))
                        .frame(width: 18, height: max(2, Self.maxBarHeight * CGFloat(counts[index]) / CGFloat(highest)))
                        .opacity(latest ? 1 : 0.55)
                    // Every name gets room for two lines ("جمادى الآخرة" wraps instead of running
                    // into its neighbor), so all the bars stay on the same line.
                    ZStack(alignment: .top) {
                        Text(verbatim: "0\n0").hidden()
                        Text(name(starts[index], latest: latest, names, hijri: hijri))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .opacity(latest ? 1 : 0.75)
                    }
                    .appFont(11, .regular)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("stats.bar")
            }
        }
        .frame(minHeight: Self.maxBarHeight + 50, alignment: .bottom)   // the card keeps its height on every page
    }

    /// "This year (1448): 1,234" and the calendar of the months.
    private func yearLine(hijri: Bool, offset: Int) -> some View {
        let start = hijri ? DhikrStats.hijriYearStart(today, offset: offset) : DhikrStats.yearStart(today)
        let year = hijri ? DhikrStats.hijri(today, offset: offset).year : today.parts.year
        return HStack(spacing: 8) {
            Text(tr("stats.this_year", String(year), NumberText.grouped(DhikrStats.sum(daily, from: start))))
                .appFont(14, .medium)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("stats.yearCount")
            Picker(tr("stats.months"), selection: Bindable(environment.settings).statsHijri) {
                Text(tr("stats.hijri")).tag(true)
                Text(tr("stats.gregorian")).tag(false)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .environment(\.colorScheme, controlScheme)
            .accessibilityIdentifier("stats.calendar")
        }
    }

    // MARK: Days and names

    private func barStarts(hijri: Bool, offset: Int) -> [StatsDay] {
        switch position.unit {
        case .days: DhikrStats.dayStarts(today, page: position.page)
        case .weeks: DhikrStats.weekStarts(today, page: position.page)
        case .months: hijri ? DhikrStats.hijriMonthStarts(today, offset: offset, page: position.page)
            : DhikrStats.monthStarts(today, page: position.page)
        }
    }

    /// "Last 7 days", or the dates of an earlier page.
    private func title(_ starts: [StatsDay], _ names: StatsNames, hijri: Bool) -> String {
        if position.page == 0 {
            return switch position.unit {
            case .days: tr("stats.last_7_days")
            case .weeks: tr("stats.last_7_weeks")
            case .months: tr("stats.last_7_months")
            }
        }
        if position.unit == .months {
            return names.month(starts[0], hijri: hijri, withYear: true) + " – "
                + names.month(starts[DhikrStats.bars - 1], hijri: hijri, withYear: true)
        }
        return names.date(starts[0]) + " – " + names.date(starts[DhikrStats.bars].adding(-1))
    }

    /// A bar's name: the weekday, the first day of the week (18/12) or the month.
    private func name(_ start: StatsDay, latest: Bool, _ names: StatsNames, hijri: Bool) -> String {
        switch position.unit {
        case .days: latest ? tr("stats.today") : names.weekday(start)
        case .weeks: latest ? tr("stats.this_week") : names.dayAndMonth(start)
        case .months: names.month(start, hijri: hijri)
        }
    }
}

// MARK: - One dhikr or wird

/// The statistics of one dhikr or wird: its four numbers and its own chart.
struct StatsDetail: Identifiable {
    let id = UUID()
    let name: String
    let heading: String?
    let daily: [DayCount]
    let numbers: [StatsNumber]
}

struct StatsDetailSheet: View {
    let detail: StatsDetail
    let today: StatsDay
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @State private var chart = StatsChartPosition()

    var body: some View {
        let palette = environment.palette
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text(detail.name)
                        .appFont(21, .bold)
                        .multilineTextAlignment(.center)
                        .lineLimit(4)
                        .foregroundStyle(Color(argb: ColorMath.isLight(palette.background) ? 0xFF1E_1E1E : 0xFFFF_FFFF))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .accessibilityIdentifier("stats.detail.name")
                    StatsNumbersCard(numbers: detail.numbers, palette: palette)
                    StatsChartCard(daily: detail.daily, heading: detail.heading, today: today, position: $chart,
                                   palette: palette)
                }
                .padding(12)
            }
            .background(ThemedBackground(color: palette.background, pattern: environment.showsPattern))
            .navigationTitle(tr("tab.stats"))
            .navigationBarTitleDisplayMode(.inline)
            .themedNavigationBar(palette.tools)
            .modifier(StatsCloseButton { dismiss() })
        }
        .tint(Color(argb: ColorMath.readableIcon(accent: palette.toolsAccent, on: palette.tools)))
    }
}

/// "Close" in the statistics' colored bar (see `BarGlass`).
private struct StatsCloseButton: ViewModifier {
    let action: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.toolbar {
                ToolbarItem(placement: .cancellationAction) { button }
                    .sharedBackgroundVisibility(BarGlass.isReadable ? .automatic : .hidden)
            }
        } else {
            content.toolbar {
                ToolbarItem(placement: .cancellationAction) { button }
            }
        }
    }

    private var button: some View {
        Button(tr("common.close"), action: action)
            .accessibilityIdentifier("stats.detail.close")
    }
}
