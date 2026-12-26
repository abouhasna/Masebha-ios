import Foundation

/// Everything the statistics page shows, read in one go (≈ StatsPage.refresh on Android).
nonisolated struct StatsPageData: Sendable {
    /// A wird of the list and the days it was completed.
    struct Wird: Identifiable, Sendable {
        let id: Int64
        let name: String
        let completed: Set<StatsDay>
    }

    var today = StatsDay.today()
    /// The days he counted something, a dhikr or a wird. Even once is enough, and a count reset or
    /// undone later still counts (its day is there with 0).
    var activeDays: Set<StatsDay> = []

    // The azkar
    var total = 0
    var daily: [DayCount] = []
    /// The azkar of the list, the biggest total first.
    var azkar: [Dhikr] = []

    // The wirds as a whole (not their azkar): a wird counts on the days it was completed.
    /// The biggest number of days first.
    var wirds: [Wird] = []
    /// How many wirds were completed each day, deleted wirds included.
    var wirdDaily: [DayCount] = []
    var wirdsDoneToday = 0
    /// The days in a row with every wird he had completed.
    var allWirdsStreak = 0

    static func load(_ store: DhikrStore, _ wirdStore: WirdStore, today: StatsDay) throws -> StatsPageData {
        var data = StatsPageData()
        data.today = today
        data.total = try store.grandTotal()
        data.daily = try store.dailyCounts(upTo: today)
        data.azkar = try store.allDhikr().sorted { $0.total > $1.total }
        data.activeDays = Set(data.daily.map(\.day)).union(try wirdStore.activeDays())
            .filter { $0 <= today }   // the phone's date was ahead once

        let completed = try wirdStore.completedDays(upTo: today)
        var perDay: [StatsDay: Int] = [:]
        for days in completed.values {
            for day in days { perDay[day, default: 0] += 1 }
        }
        data.wirdDaily = perDay.map { DayCount(day: $0.key, count: $0.value) }.sorted { $0.day < $1.day }

        let summaries = try wirdStore.summaries(day: today.key)
        data.wirdsDoneToday = summaries.filter { $0.state == .done }.count
        var allDone = Set(perDay.keys)
        for wird in summaries {
            allDone = DhikrStats.keepCompleted(allDone, completed[wird.id] ?? [], added: StatsDay(of: wird.createdAt))
        }
        data.allWirdsStreak = DhikrStats.currentStreak(allDone, today: today)
        data.wirds = summaries.map { Wird(id: $0.id, name: $0.name, completed: completed[$0.id] ?? []) }
            .sorted { $0.completed.count > $1.completed.count }
        return data
    }
}
