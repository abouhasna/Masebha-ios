import SwiftUI

/// The Statistics tab (≈ StatsPage on Android), free for everyone. From the top: the streak, the
/// total with the next milestone, a chart, four numbers, and the azkar by total; a tap on one of
/// them opens its own statistics. Supporters can switch the cards below the streak to their wirds:
/// the days each was completed. It only reads; the numbers come from `StatsPageData`.
struct StatsTab: View {
    var body: some View {
        NavigationStack {
            StatsView()
        }
        .modifier(TabContentTint())
    }
}

struct StatsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase
    @State private var data = StatsPageData()
    @State private var subject: Subject = .azkar
    @State private var chart = StatsChartPosition()
    @State private var showsAll = false
    @State private var detail: StatsDetail?
    @State private var confirmResetAll = false
    @State private var errorMessage: String?

    enum Subject: Hashable {
        case azkar, wirds
    }

    /// Rows listed before "Show all".
    private static let top = 5

    var body: some View {
        let palette = environment.palette
        let isSupporter = environment.entitlements.isSupporter
        ScrollView {
            VStack(spacing: 14) {
                StatsStreakCard(days: data.activeDays, today: data.today, names: names, palette: palette)
                if isSupporter { subjectPicker(palette) }
                if isSupporter && subject == .wirds {
                    wirdCards(palette)
                } else {
                    azkarCards(palette)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .background(ThemedBackground(color: palette.background, pattern: environment.showsPattern))
        .navigationTitle(tr("tab.stats"))
        .navigationBarTitleDisplayMode(.inline)
        .themedNavigationBar(palette.tools)
        .tabBar(over: palette.background)
        .sheet(item: $detail) { detail in
            StatsDetailSheet(detail: detail, today: data.today)
                .appLanguageAndFont(environment)
        }
        .alert(tr("more.reset_all.title"), isPresented: $confirmResetAll) {
            Button(tr("common.reset"), role: .destructive, action: resetAll)
            Button(tr("common.cancel"), role: .cancel) {}
        } message: {
            Text(tr("more.reset_all.message"))
        }
        .alert(tr("error.title"), isPresented: isPresented($errorMessage)) {
            Button(tr("common.ok"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear(perform: reload)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reload() }
        }
        .onChange(of: subject) {
            showsAll = false
            chart.page = 0
        }
    }

    private var names: StatsNames {
        StatsNames(language: environment.settings.language, hijriOffset: environment.settings.hijriOffset)
    }

    private func subjectPicker(_ palette: ThemePalette) -> some View {
        Picker(tr("tab.stats"), selection: $subject) {
            Text(tr("tab.azkar")).tag(Subject.azkar)
            Text(tr("stats.subject.wirds")).tag(Subject.wirds)
        }
        .pickerStyle(.segmented)
        // Apple's control in its dark style on a dark page: both choices stay readable.
        .environment(\.colorScheme, ColorMath.isLight(palette.background) ? .light : .dark)
        .accessibilityIdentifier("stats.subject")
    }

    // MARK: Azkar

    @ViewBuilder
    private func azkarCards(_ palette: ThemePalette) -> some View {
        StatsTotalCard(total: data.total, palette: palette) { confirmResetAll = true }
        StatsChartCard(daily: data.daily, heading: nil, today: data.today, position: $chart, palette: palette)
        if DhikrStats.bestDay(data.daily) != nil {   // hidden until something is counted
            StatsNumbersCard(numbers: azkarNumbers, palette: palette)
        }
        if !data.azkar.isEmpty {
            listCard(title: tr("stats.top"), hint: tr("stats.top.hint"), palette: palette,
                     rows: data.azkar.map { dhikr in
                         StatsRow(id: dhikr.id, name: dhikr.name, count: dhikr.total) { open(dhikr) }
                     })
        }
    }

    private var azkarNumbers: [StatsNumber] {
        let names = self.names
        let best = DhikrStats.bestWeekday(data.daily)
        return [
            .bestDay(data.daily, names),
            StatsNumber(label: tr("stats.average"), value: NumberText.grouped(DhikrStats.average(data.daily)),
                        detail: tr("stats.average.detail"), id: "stats.average"),
            .since(tr("stats.active_days"), days: data.activeDays, names, id: "stats.activeDays"),
            StatsNumber(label: tr("stats.best_weekday"), value: names.fullWeekday(best.weekday),
                        detail: NumberText.grouped(best.count), id: "stats.bestWeekday"),
        ]
    }

    private func open(_ dhikr: Dhikr) {
        guard let daily = try? environment.store.dailyCounts(of: dhikr.id, upTo: data.today) else {
            errorMessage = tr("error.load")
            return
        }
        let today = daily.last { $0.day == data.today }?.count ?? 0
        detail = StatsDetail(name: dhikr.name, heading: nil, daily: daily, numbers: [
            StatsNumber(label: tr("stats.total"), value: NumberText.grouped(dhikr.total), id: "stats.detail.total"),
            StatsNumber(label: tr("stats.today"), value: NumberText.grouped(today), id: "stats.detail.today"),
            .bestDay(daily, names),
            .since(tr("stats.active_days"), days: Set(daily.map(\.day)), names, id: "stats.detail.days"),
        ])
    }

    // MARK: Wirds

    @ViewBuilder
    private func wirdCards(_ palette: ThemePalette) -> some View {
        StatsChartCard(daily: data.wirdDaily, heading: tr("stats.wirds.completed"), today: data.today, position: $chart,
                       palette: palette)
        if !data.wirds.isEmpty {
            StatsNumbersCard(numbers: [
                StatsNumber(label: tr("stats.today"), value: "\(data.wirdsDoneToday)/\(data.wirds.count)",
                            detail: tr("stats.wirds.today"), id: "stats.wirdsToday"),
                StatsNumber(label: tr("stats.in_a_row"), value: NumberText.grouped(data.allWirdsStreak),
                            detail: tr("stats.wirds.all"), id: "stats.wirdsInARow"),
            ], palette: palette)
            listCard(title: tr("stats.wirds"), hint: tr("stats.wirds.hint"), palette: palette,
                     rows: data.wirds.map { wird in
                         StatsRow(id: wird.id, name: wird.name, count: wird.completed.count) { open(wird) }
                     })
        }
    }

    private func open(_ wird: StatsPageData.Wird) {
        let names = self.names
        let days = wird.completed
        let recent = days.filter { $0 >= data.today.adding(-29) }.count
        let last = days.max()
        let longest = DhikrStats.longestStreak(days)
        detail = StatsDetail(
            name: wird.name, heading: tr("stats.wird_days"),
            daily: days.sorted().map { DayCount(day: $0, count: 1) },
            numbers: [
                .since(tr("stats.wird_days"), days: days, names, id: "stats.detail.days"),
                StatsNumber(label: tr("stats.last_30_days"), value: NumberText.grouped(recent), id: "stats.detail.last30"),
                StatsNumber(label: tr("stats.in_a_row"),
                            value: NumberText.grouped(DhikrStats.currentStreak(days, today: data.today)),
                            detail: longest == 0 ? "" : tr("stats.streak.longest", StatsText.daysInARow(longest)),
                            id: "stats.detail.inARow"),
                StatsNumber(label: tr("stats.last_completed"),
                            value: last.map { $0 == data.today ? tr("stats.today") : names.date($0) } ?? "–",
                            id: "stats.detail.last"),
            ])
    }

    // MARK: The list

    private func listCard(title: String, hint: String, palette: ThemePalette, rows: [StatsRow]) -> some View {
        let text = Color(argb: palette.text)
        let highest = rows.first?.count ?? 0
        return StatsCard(palette: palette) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .appFont(17, .bold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(hint)
                    .appFont(13, .regular)
                    .opacity(0.75)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 2)
                    .padding(.bottom, 8)
                ForEach(showsAll ? rows : Array(rows.prefix(Self.top))) { row in
                    StatsRowView(row: row, highest: highest, color: text)
                }
                if rows.count > Self.top {
                    Button {
                        withAnimation { showsAll.toggle() }
                    } label: {
                        Text(showsAll ? tr("stats.show_less") : tr("stats.show_all", NumberText.grouped(rows.count)))
                            .appFont(15, .medium)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("stats.showAll")
                }
            }
            .foregroundStyle(text)
        }
    }

    // MARK: Data

    private func reload() {
        do {
            data = try StatsPageData.load(environment.store, environment.wirdStore, today: .today())
        } catch {
            errorMessage = tr("error.load")
        }
    }

    /// Every lifetime total and today's counts go to 0; earlier days stay on the charts (Android).
    private func resetAll() {
        do {
            try environment.store.resetAll(day: DayKey.today())
        } catch {
            errorMessage = tr("error.save")
        }
        reload()
    }
}

/// A line of the list: a dhikr with its total, or a wird with the days it was completed.
struct StatsRow: Identifiable {
    let id: Int64
    let name: String
    let count: Int
    let open: () -> Void
}

private struct StatsRowView: View {
    let row: StatsRow
    let highest: Int
    let color: Color

    var body: some View {
        Button(action: row.open) {
            VStack(spacing: 5) {
                HStack(spacing: 12) {
                    Text(row.name)
                        .appFont(15, .medium)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(NumberText.grouped(row.count))
                        .appFont(15, .bold)
                        .lineLimit(1)
                }
                StatsBar(value: row.count, of: highest, color: color)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("stats.row")
    }
}
