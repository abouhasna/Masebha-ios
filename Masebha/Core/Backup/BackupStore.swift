import Foundation
import GRDB

/// The SQL behind backup and restore.
nonisolated final class BackupStore: Sendable {
    private let database: AppDatabase
    private var writer: any DatabaseWriter { database.writer }

    init(database: AppDatabase) {
        self.database = database
    }

    /// What a backup holds: every dhikr, every day's counts (the statistics, deleted adhkar
    /// included), and the wird tables if the user ever had a wird.
    ///
    /// Without any wird row the section is left out, so importing the file on Android never
    /// replaces that phone's wirds with an empty list.
    func read() throws -> (dhikr: [Dhikr], daily: [DailyRow], wird: WirdBackup?) {
        try writer.read { db in
            let dhikr = try Dhikr.fetchAll(db, sql: "SELECT * FROM dhikr ORDER BY position, id")
            let daily = try Row.fetchAll(db, sql: "SELECT dhikrId, day, count FROM dailyCount ORDER BY dhikrId, day").map { row in
                DailyRow(dhikrID: row["dhikrId"], day: row["day"], count: row["count"])
            }
            let wirds = try Row.fetchAll(db, sql: "SELECT * FROM wird ORDER BY id").map { row in
                WirdBackup.Wird(id: row["id"], name: row["name"], position: row["position"], createdAt: row["createdAt"],
                                lastOpenedAt: row["lastOpenedAt"], deleted: row["deleted"])
            }
            guard !wirds.isEmpty else { return (dhikr, daily, nil) }
            let items = try Row.fetchAll(db, sql: "SELECT * FROM wirdItem ORDER BY id").map { row in
                WirdBackup.Item(id: row["id"], wirdID: row["wirdId"], position: row["position"], body: row["body"],
                                target: row["target"], timerDelayMs: row["timerDelayMs"], totalTaps: row["totalTaps"],
                                count: row["count"], status: row["status"])
            }
            let days = try Row.fetchAll(db, sql: "SELECT * FROM wirdDay ORDER BY wirdId, day").map { row in
                WirdBackup.Day(wirdID: row["wirdId"], day: row["day"], state: row["state"], taps: row["taps"],
                               completedAt: row["completedAt"], lastActivityAt: row["lastActivityAt"])
            }
            return (dhikr, daily, WirdBackup(wirds: wirds, items: items, days: days, reminders: try Self.reminders(db)))
        }
    }

    /// The next dhikr added gets an id above `id`: never the id of a dhikr that was deleted before
    /// the backup, whose counts are in the statistics (they would become the new dhikr's).
    private static func reserveIDs(upTo id: Int64, db: Database) throws {
        guard id > 0 else { return }
        try db.execute(sql: "UPDATE sqlite_sequence SET seq = MAX(seq, ?) WHERE name = 'dhikr'", arguments: [id])
        if db.changesCount == 0 {
            try db.execute(sql: "INSERT INTO sqlite_sequence (name, seq) VALUES ('dhikr', ?)", arguments: [id])
        }
    }

    /// Wird id → reminder minute, for the listed wirds that have one.
    private static func reminders(_ db: Database) throws -> [Int64: Int] {
        var map: [Int64: Int] = [:]
        for row in try Row.fetchAll(db, sql: """
            SELECT id, reminderMinute FROM wird WHERE deleted = 0 AND reminderMinute IS NOT NULL
            """) {
            map[row["id"]] = row["reminderMinute"]
        }
        return map
    }

    /// Replaces the adhkar and every day's counts with the backup's (a file without them empties
    /// the statistics, like Android), and all wird data when the backup has a wird section.
    /// One transaction: on any error nothing at all changes.
    func replace(dhikr: [Dhikr], daily: [DailyRow], wird: WirdBackup?) throws {
        try writer.write { db in
            try db.execute(sql: "DELETE FROM dailyCount")
            try db.execute(sql: "DELETE FROM dhikr")
            for item in dhikr {
                try db.execute(sql: """
                    INSERT INTO dhikr (id, name, total, loopSize, position, lastOpenedAt, timerDelayMs)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """, arguments: [item.id, item.name, item.total, item.loopSize, item.position,
                                     item.lastOpenedAt.map(WirdStore.ms), item.timerDelayMs])
            }
            for row in daily {
                try db.execute(sql: "INSERT INTO dailyCount (dhikrId, day, count) VALUES (?, ?, ?)",
                               arguments: [row.dhikrID, row.day, row.count])
            }
            try Self.reserveIDs(upTo: daily.map(\.dhikrID).max() ?? 0, db: db)
            guard let wird else { return }
            // A file without reminders (made before they existed) keeps the current ones, on the
            // same wird ids (Android's rule).
            let reminders = try wird.reminders ?? Self.reminders(db)
            try db.execute(sql: "DELETE FROM wirdDay")
            try db.execute(sql: "DELETE FROM wirdItem")
            try db.execute(sql: "DELETE FROM wird")
            for row in wird.wirds {
                try db.execute(sql: """
                    INSERT INTO wird (id, name, position, createdAt, lastOpenedAt, deleted) VALUES (?, ?, ?, ?, ?, ?)
                    """, arguments: [row.id, row.name, row.position, row.createdAt, row.lastOpenedAt, row.deleted])
            }
            for row in wird.items {
                try db.execute(sql: """
                    INSERT INTO wirdItem (id, wirdId, position, body, target, timerDelayMs, totalTaps, count, status)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, arguments: [row.id, row.wirdID, row.position, row.body, row.target, row.timerDelayMs,
                                     row.totalTaps, row.count, row.status])
            }
            for row in wird.days {
                try db.execute(sql: """
                    INSERT INTO wirdDay (wirdId, day, state, taps, completedAt, lastActivityAt) VALUES (?, ?, ?, ?, ?, ?)
                    """, arguments: [row.wirdID, row.day, row.state, row.taps, row.completedAt, row.lastActivityAt])
            }
            // A reminder whose wird is missing or deleted is skipped.
            for (id, minute) in reminders {
                try db.execute(sql: "UPDATE wird SET reminderMinute = ? WHERE id = ? AND deleted = 0",
                               arguments: [minute, id])
            }
        }
    }
}
