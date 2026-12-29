import Foundation

/// Where the database file is.
///
/// Until December 2026 it was in the app's own folder, which only the app can read: every widget
/// tap had to start the app, and took seconds. It is now in the App Group folder, shared with the
/// widgets, which count by themselves. `openDatabase` moves an existing database there, once.
nonisolated struct DatabaseFiles: Sendable {
    /// In the App Group folder. nil when iOS gives the app none (a sideloaded build without the
    /// group): the app then stays with `original`, and the widgets cannot count.
    var shared: URL?
    /// In the app's own folder (Application Support), the only place before.
    var original: URL

    /// Both folders are in the phone's backups. The name is the same in both.
    private static let path = "Database/masebha.sqlite"

    static func standard() throws -> DatabaseFiles {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        return DatabaseFiles(shared: sharedURL, original: support.appendingPathComponent(path))
    }

    static var sharedURL: URL? { WidgetStore.folder?.appendingPathComponent(path) }

    /// Set once the app uses the shared file.
    static let movedKey = "ios_database_shared"

    /// Opens the user's database, moving it to the shared folder first if needed.
    ///
    /// - Until the move is confirmed (`movedKey`), the old file is the one that counts: it is
    ///   removed only after its checked copy was opened. Stopped at any moment, or if anything
    ///   fails (no space left…), nothing is lost: the app goes on with the old file and the next
    ///   launch tries again.
    /// - After the move, a missing shared folder is an error: the app never starts with empty data.
    ///   The same when the shared file is there but cannot be opened (the phone was just restarted
    ///   and is still locked: iOS then also hides `movedKey`).
    func openDatabase(defaults: UserDefaults = .standard) throws -> AppDatabase {
        let moved = defaults.bool(forKey: Self.movedKey)
        guard let shared else {
            guard !moved else { throw DatabaseFilesError.sharedFolderMissing }
            return try AppDatabase.open(at: original)
        }
        let database: AppDatabase
        if moved {
            database = try AppDatabase.open(at: shared)
        } else {
            do {
                if Self.exists(original) {
                    Self.remove(shared)   // left by a move that did not finish
                    try AppDatabase.copy(from: original, to: shared)
                }
                database = try AppDatabase.open(at: shared)
            } catch {
                guard Self.exists(original) || !Self.exists(shared) else { throw error }
                return try AppDatabase.open(at: original)
            }
            defaults.set(true, forKey: Self.movedKey)
        }
        if Self.exists(original) { Self.remove(original) }
        return database
    }

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Deletes a database file and SQLite's helper files next to it.
    static func remove(_ url: URL) {
        for suffix in ["", "-journal", "-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: url.path + suffix)
        }
    }
}

nonisolated enum DatabaseFilesError: Error, Equatable {
    /// The database was moved to the App Group folder, and iOS does not give that folder now.
    case sharedFolderMissing
    /// The copy is not a complete, valid database.
    case copyFailed
}
