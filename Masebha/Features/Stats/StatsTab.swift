import SwiftUI

/// The Statistics tab (≈ StatsPage on Android), free for everyone: the total of all azkar with
/// "Reset all", and the counts of the last 7 days, 7 weeks and 7 months with this year's count.
struct StatsTab: View {
    var body: some View {
        NavigationStack {
            StatsView()
        }
        .modifier(TabContentTint())
    }
}

/// What the screen shows, read in one go.
private struct StatsData {
    var total = 0
    var days: [StatsPeriods.Bar] = []
    var weeks: [StatsPeriods.Bar] = []
    var months = StatsPeriods.Months(bars: [], yearStart: "", year: 0)
    var daySums: [Int] = []
    var weekSums: [Int] = []
    var monthSums: [Int] = []
    var yearTotal = 0
}

struct StatsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase
    @State private var data = StatsData()
    @State private var confirmResetAll = false
    @State private var failed = false

    var body: some View {
        let palette = environment.palette
        let text = Color(argb: palette.text)
        ScrollView {
            VStack(spacing: 14) {
                totalCard(text: text)
                StatsCard(palette: palette) {
                    StatsChart(title: tr("stats.last_7_days"), bars: data.days, sums: data.daySums, color: text)
                }
                .accessibilityIdentifier("stats.days")
                StatsCard(palette: palette) {
                    StatsChart(title: tr("stats.last_7_weeks"), bars: data.weeks, sums: data.weekSums, color: text)
                }
                .accessibilityIdentifier("stats.weeks")
                StatsCard(palette: palette) {
                    monthsCard(text: text)
                }
                .accessibilityIdentifier("stats.months")
                Text(tr("stats.more_coming"))
                    .appFont(14, .regular)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(argb: ColorMath.isLight(palette.background) ? 0xFF1E_1E1E : 0xFFFF_FFFF))
                    .opacity(0.8)
                    .padding(.horizontal, 24)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .background(ThemedBackground(color: palette.background, pattern: environment.showsPattern))
        .navigationTitle(tr("tab.stats"))
        .navigationBarTitleDisplayMode(.inline)
        .themedNavigationBar(palette.tools)
        .alert(tr("more.reset_all.title"), isPresented: $confirmResetAll) {
            Button(tr("common.reset"), role: .destructive, action: resetAll)
            Button(tr("common.cancel"), role: .cancel) {}
        } message: {
            Text(tr("more.reset_all.message"))
        }
        .alert(tr("error.title"), isPresented: $failed) {
            Button(tr("common.ok"), role: .cancel) {}
        } message: {
            Text(tr("error.save"))
        }
        .onAppear(perform: reload)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reload() }
        }
        .onChange(of: environment.settings.statsHijri) { reload() }
    }

    // MARK: Cards

    private func totalCard(text: Color) -> some View {
        StatsCard(palette: environment.palette) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("stats.total"))
                        .appFont(14, .regular)
                        .opacity(0.75)
                    Text(NumberText.grouped(data.total))
                        .appFont(32, .bold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityIdentifier("stats.total")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    confirmResetAll = true
                } label: {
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
            .foregroundStyle(text)
        }
    }

    private func monthsCard(text: Color) -> some View {
        VStack(spacing: 0) {
            StatsChart(title: tr("stats.last_7_months"), bars: data.months.bars, sums: data.monthSums, color: text) {
                Picker(tr("stats.last_7_months"), selection: Bindable(environment.settings).statsHijri) {
                    Text(tr("stats.hijri")).tag(true)
                    Text(tr("stats.gregorian")).tag(false)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                // Apple's control in its dark style on a dark card: both choices stay readable.
                .environment(\.colorScheme, ColorMath.isLight(environment.palette.card) ? .light : .dark)
                .accessibilityIdentifier("stats.calendar")
            }
            HStack {
                Text(tr("stats.this_year", String(data.months.year)))
                    .appFont(14, .regular)
                    .opacity(0.75)
                Spacer(minLength: 8)
                Text(NumberText.grouped(data.yearTotal))
                    .appFont(18, .bold)
                    .lineLimit(1)
                    .accessibilityIdentifier("stats.yearCount")
            }
            .foregroundStyle(text)
            .padding(.top, 16)
        }
    }

    // MARK: Data

    private func reload() {
        let settings = environment.settings
        let now = Date()
        let zone = TimeZone.current
        let language = settings.language
        var next = StatsData()
        next.total = (try? environment.store.grandTotal()) ?? 0
        next.days = StatsPeriods.days(today: now, timeZone: zone, language: language, todayLabel: tr("stats.today"))
        next.weeks = StatsPeriods.weeks(today: now, timeZone: zone, weekLabel: { tr("stats.week_n", String($0)) },
                                        thisWeekLabel: tr("stats.this_week"))
        next.months = settings.statsHijri
            ? StatsPeriods.hijriMonths(today: now, timeZone: zone, offsetDays: settings.hijriOffset, language: language)
            : StatsPeriods.gregorianMonths(today: now, timeZone: zone, language: language)

        // One read, from the earliest day any card needs.
        let from = [next.weeks.first?.start, next.months.bars.first?.start, next.months.yearStart]
            .compactMap { $0 }.min() ?? DayKey.today()
        let daily = (try? environment.store.dailySums(from: from, to: DayKey.of(now))) ?? [:]
        next.daySums = StatsPeriods.sums(daily, starts: next.days.map(\.start))
        next.weekSums = StatsPeriods.sums(daily, starts: next.weeks.map(\.start))
        next.monthSums = StatsPeriods.sums(daily, starts: next.months.bars.map(\.start))
        next.yearTotal = StatsPeriods.total(daily, from: next.months.yearStart)
        data = next
    }

    /// Every lifetime total and today's counts go to 0; earlier days stay on the charts (Android).
    private func resetAll() {
        do {
            try environment.store.resetAll(day: DayKey.today())
        } catch {
            failed = true
        }
        reload()
    }
}

/// A card in the azkar cards' style (theme's card color, rounded, soft shadow).
private struct StatsCard<Content: View>: View {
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

/// One chart: a title (and an optional control beside it), then 7 bars scaled to the biggest
/// count, each with its count above and its name below. The latest bar stands out. In Arabic the
/// row runs right to left, so the latest is on the left, as on Android.
private struct StatsChart<Accessory: View>: View {
    let title: String
    let bars: [StatsPeriods.Bar]
    let sums: [Int]
    let color: Color
    @ViewBuilder var accessory: Accessory

    private static var maxBarHeight: CGFloat { 110 }

    var body: some View {
        let highest = max(1, sums.max() ?? 0)
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Text(title)
                    .appFont(14, .regular)
                    .opacity(0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)
                accessory
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(bars.enumerated()), id: \.offset) { index, bar in
                    let count = index < sums.count ? sums[index] : 0
                    let latest = index == bars.count - 1
                    VStack(spacing: 4) {
                        Text(NumberText.grouped(count))
                            .appFont(11, .regular)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(color)
                            .frame(width: 18, height: max(2, Self.maxBarHeight * CGFloat(count) / CGFloat(highest)))
                            .opacity(latest ? 1 : 0.55)
                        // Every name gets room for two lines ("جمادى الآخرة" wraps instead of
                        // running into its neighbor), so all the bars stay on the same line.
                        ZStack(alignment: .top) {
                            Text(verbatim: "0\n0").hidden()
                            Text(bar.label)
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
        }
        .foregroundStyle(color)
    }
}

extension StatsChart where Accessory == EmptyView {
    init(title: String, bars: [StatsPeriods.Bar], sums: [Int], color: Color) {
        self.init(title: title, bars: bars, sums: sums, color: color) { EmptyView() }
    }
}
