import Foundation
import GRDB

/// Owns the SQLite database file and its schema (≈ DatabaseManager + the ensure…() migrations).
///
/// Unlike the Android app, the schema has numbered migrations: each runs exactly once, in order,
/// and GRDB records which ones already ran. A future version adds "v2", "v3", … and never edits
/// an existing migration.
///
/// The app and its widgets share one file (see `DatabaseFiles`): each opens it on its own, with the
/// same code. SQLite lets one of them write at a time; the other waits (a write takes milliseconds).
nonisolated final class AppDatabase: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try AppDatabase.migrator.migrate(writer)
    }

    /// A database whose tables are already up to date (the widgets never change them).
    private init(upToDate writer: any DatabaseWriter) {
        self.writer = writer
    }

    static func open(at url: URL) throws -> AppDatabase {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let queue = try DatabaseQueue(path: url.path, configuration: configuration())
        return try AppDatabase(queue)
    }

    /// For the widgets: the app's database, or nil when the app has to be opened first (it has not
    /// moved its database to the shared folder yet, or an update still has to change the tables).
    /// Never creates a database. Call `close` when done.
    static func openForWidgets(at url: URL?) throws -> AppDatabase? {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return nil }
        let queue = try DatabaseQueue(path: url.path, configuration: configuration())
        guard try queue.read(migrator.hasCompletedMigrations) else {
            try queue.close()
            return nil
        }
        return AppDatabase(upToDate: queue)
    }

    func close() throws {
        try writer.close()
    }

    /// Copies the database at `source`, checks the copy, then puts it at `destination` in one step:
    /// a file at `destination` is always complete. `source` is not changed.
    static func copy(from source: URL, to destination: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temporary = destination.appendingPathExtension("copy")
        DatabaseFiles.remove(temporary)
        let original = try DatabaseQueue(path: source.path, configuration: configuration())
        let copy = try DatabaseQueue(path: temporary.path, configuration: configuration())
        try original.backup(to: copy)
        let check = try copy.read { db in try String.fetchOne(db, sql: "PRAGMA integrity_check") }
        try copy.close()
        try original.close()
        guard check == "ok" else {
            DatabaseFiles.remove(temporary)
            throw DatabaseFilesError.copyFailed
        }
        try files.moveItem(at: temporary, to: destination)
    }

    /// A fresh database in memory, for unit tests.
    static func inMemory() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue(configuration: configuration()))
    }

    #if DEBUG
    /// Tests only: a database stopped at an older migration, filled by `sql` as an older app
    /// version would have left it, then opened like the app does (the newer migrations run).
    static func upgraded(from migration: String, filledWith sql: String) throws -> AppDatabase {
        let queue = try DatabaseQueue(configuration: configuration())
        try migrator.migrate(queue, upTo: migration)
        try queue.write { db in try db.execute(sql: sql) }
        return try AppDatabase(queue)
    }
    #endif

    private static func configuration() -> Configuration {
        var config = Configuration()
        config.foreignKeysEnabled = true  // the links between tables are enforced (a wird's azkar)
        config.label = "Masebha"
        config.busyMode = .timeout(5)     // the app and a widget may write at the same moment: wait, do not fail
        return config
    }

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1") { db in
            try db.execute(sql: """
                CREATE TABLE dhikr (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL,
                    total INTEGER NOT NULL DEFAULT 0 CHECK (total >= 0),
                    loopSize INTEGER NOT NULL CHECK (loopSize > 0),
                    position INTEGER NOT NULL,
                    lastOpenedAt INTEGER,
                    timerDelayMs INTEGER NOT NULL DEFAULT 1000 CHECK (timerDelayMs >= 100)
                );
                CREATE TABLE dailyCount (
                    dhikrId INTEGER NOT NULL REFERENCES dhikr(id) ON DELETE CASCADE,
                    day TEXT NOT NULL,
                    count INTEGER NOT NULL DEFAULT 0 CHECK (count >= 0),
                    PRIMARY KEY (dhikrId, day)
                ) WITHOUT ROWID;
                """)
        }

        // Wird (supporter feature): same tables and meaning as Android's wird / wird_item / wird_day,
        // so backups map one to one. Times are epoch milliseconds (0 = never).
        migrator.registerMigration("v2") { db in
            try db.execute(sql: """
                CREATE TABLE wird (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL,
                    position INTEGER NOT NULL DEFAULT 0,
                    createdAt INTEGER NOT NULL DEFAULT 0,
                    lastOpenedAt INTEGER NOT NULL DEFAULT 0,
                    deleted INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0, 1))
                );
                CREATE TABLE wirdItem (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    wirdId INTEGER NOT NULL REFERENCES wird(id) ON DELETE CASCADE,
                    position INTEGER NOT NULL DEFAULT 0,
                    body TEXT NOT NULL,
                    target INTEGER NOT NULL CHECK (target > 0),
                    timerDelayMs INTEGER NOT NULL DEFAULT 1000 CHECK (timerDelayMs >= 100),
                    totalTaps INTEGER NOT NULL DEFAULT 0 CHECK (totalTaps >= 0),
                    count INTEGER NOT NULL DEFAULT 0 CHECK (count >= 0),
                    status INTEGER NOT NULL DEFAULT 0 CHECK (status IN (0, 1, 2))
                );
                CREATE INDEX wirdItem_wirdId ON wirdItem(wirdId);
                CREATE TABLE wirdDay (
                    wirdId INTEGER NOT NULL REFERENCES wird(id) ON DELETE CASCADE,
                    day TEXT NOT NULL,
                    state INTEGER NOT NULL DEFAULT 0 CHECK (state IN (0, 1, 2)),
                    taps INTEGER NOT NULL DEFAULT 0 CHECK (taps >= 0),
                    completedAt INTEGER NOT NULL DEFAULT 0,
                    lastActivityAt INTEGER NOT NULL DEFAULT 0,
                    PRIMARY KEY (wirdId, day)
                ) WITHOUT ROWID;
                """)
        }

        // A daily reminder per wird (Android 2026-11-23): minutes after midnight, NULL = none.
        // Android keeps them in a preferences file keyed by the wird id; the backup carries them the
        // same way ("reminders" inside the wird section).
        migrator.registerMigration("v3") { db in
            try db.execute(sql: """
                ALTER TABLE wird ADD COLUMN reminderMinute INTEGER
                    CHECK (reminderMinute IS NULL OR (reminderMinute >= 0 AND reminderMinute < 1440))
                """)
        }

        // Statistics (Android 2026-12-01): a deleted dhikr's past counts stay in the statistics, since
        // those taps were made (Android's daily_dhikr_stats has no link to the adhkar table either).
        // The table is rebuilt without the "delete with the dhikr" link, rows copied as they are,
        // and indexed by day for the charts' date ranges.
        migrator.registerMigration("v4") { db in
            try db.execute(sql: """
                CREATE TABLE dailyCountNew (
                    dhikrId INTEGER NOT NULL,
                    day TEXT NOT NULL,
                    count INTEGER NOT NULL DEFAULT 0 CHECK (count >= 0),
                    PRIMARY KEY (dhikrId, day)
                ) WITHOUT ROWID;
                INSERT INTO dailyCountNew (dhikrId, day, count) SELECT dhikrId, day, count FROM dailyCount;
                DROP TABLE dailyCount;
                ALTER TABLE dailyCountNew RENAME TO dailyCount;
                CREATE INDEX dailyCount_day ON dailyCount(day);
                """)
        }

        return migrator
    }
}
