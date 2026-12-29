import Foundation
import Testing
@testable import Masebha

/// The move of the user's database into the folder shared with the widgets. Nothing may ever be
/// lost: every way it can stop or fail is tried here, on real files.
struct DatabaseFilesTests {
    private let folder: URL
    private let defaults: UserDefaults
    private let files: DatabaseFiles
    private let day = "2026-12-26"

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("files-\(UUID().uuidString)")
        defaults = UserDefaults(suiteName: "files-\(UUID().uuidString)")!
        files = DatabaseFiles(shared: folder.appendingPathComponent("group/Database/masebha.sqlite"),
                              original: folder.appendingPathComponent("app/Database/masebha.sqlite"))
    }

    private var shared: URL { files.shared! }
    private var moved: Bool { defaults.bool(forKey: DatabaseFiles.movedKey) }
    /// The same phone when iOS gives no shared folder.
    private var withoutGroup: DatabaseFiles { DatabaseFiles(shared: nil, original: files.original) }

    /// A database as the previous version of the app left it.
    private func fill(_ url: URL, names: [String], count: Int = 7) throws {
        let database = try AppDatabase.open(at: url)
        let store = DhikrStore(database: database)
        for name in names {
            let item = try store.add(name: name, loopSize: 33, initialTotal: 0)
            try store.applyDelta(count, to: item.id, day: day)
        }
        let wirds = WirdStore(database: database)
        try wirds.add(NewWird(name: "Morning", items: [WirdDraft(body: "x", target: 3)]), now: Date())
        try database.close()
    }

    private func names(_ database: AppDatabase) throws -> [String] {
        try DhikrStore(database: database).allDhikr().map(\.name)
    }

    @Test func aNewInstallStartsInTheSharedFolder() throws {
        let database = try files.openDatabase(defaults: defaults)
        #expect(try names(database).isEmpty)
        #expect(moved)
        #expect(DatabaseFiles.exists(shared) && !DatabaseFiles.exists(files.original))
    }

    @Test func anUpdateMovesEverything() throws {
        try fill(files.original, names: ["A", "B"])
        let database = try files.openDatabase(defaults: defaults)
        #expect(try names(database) == ["A", "B"])
        #expect(try DhikrStore(database: database).grandTotal() == 14)
        #expect(try DhikrStore(database: database).dailyCounts(upTo: StatsDay(key: day)!).map(\.count) == [14])
        #expect(try WirdStore(database: database).summaries(day: day).map(\.name) == ["Morning"])
        #expect(moved)
        #expect(!DatabaseFiles.exists(files.original))
        #expect(!FileManager.default.fileExists(atPath: shared.path + ".copy"))

        // The next launches open the moved file, with what was counted since.
        try DhikrStore(database: database).applyDelta(1, to: 1, day: day)
        try database.close()
        let again = try files.openDatabase(defaults: defaults)
        #expect(try DhikrStore(database: again).grandTotal() == 15)
    }

    /// Stopped after the copy, before the move was confirmed: the old file is the one that counts.
    @Test func aMoveThatDidNotFinishStartsOver() throws {
        try fill(files.original, names: ["Mine"])
        try fill(shared, names: ["Leftover", "Leftover 2"])
        let database = try files.openDatabase(defaults: defaults)
        #expect(try names(database) == ["Mine"])
        #expect(moved && !DatabaseFiles.exists(files.original))
    }

    /// Stopped after the move was confirmed, before the old file was deleted: the new one counts.
    @Test func anOldFileLeftAfterTheMoveIsIgnored() throws {
        try fill(files.original, names: ["Old"])
        try fill(shared, names: ["Moved"])
        defaults.set(true, forKey: DatabaseFiles.movedKey)
        #expect(try names(files.openDatabase(defaults: defaults)) == ["Moved"])
        #expect(!DatabaseFiles.exists(files.original))
    }

    /// The copy cannot be written (here a file stands where the folder should be): the app goes on
    /// with the old file, and moves it at a later launch.
    @Test func ifTheCopyFailsTheOldFileIsKept() throws {
        try fill(files.original, names: ["Mine"])
        let blocked = folder.appendingPathComponent("group")
        try Data("x".utf8).write(to: blocked)
        let database = try files.openDatabase(defaults: defaults)
        #expect(try names(database) == ["Mine"])
        #expect(!moved && DatabaseFiles.exists(files.original))
        _ = try DhikrStore(database: database).add(name: "Later", loopSize: 33, initialTotal: 0)
        try database.close()

        try FileManager.default.removeItem(at: blocked)
        #expect(try names(files.openDatabase(defaults: defaults)) == ["Mine", "Later"])
        #expect(moved && !DatabaseFiles.exists(files.original))
    }

    @Test func withoutASharedFolderTheAppKeepsItsOwnFile() throws {
        try fill(files.original, names: ["Mine"])
        #expect(try names(withoutGroup.openDatabase(defaults: defaults)) == ["Mine"])
        #expect(!moved && DatabaseFiles.exists(files.original))
    }

    /// After the move, no shared folder means the data cannot be reached: an error screen, never an
    /// empty app that would count into a new database.
    @Test func afterTheMoveTheAppNeverStartsEmpty() throws {
        defaults.set(true, forKey: DatabaseFiles.movedKey)
        #expect(throws: DatabaseFilesError.sharedFolderMissing) { try withoutGroup.openDatabase(defaults: defaults) }
        #expect(!DatabaseFiles.exists(files.original))
    }

    /// The phone was just restarted and is still locked: the file cannot be opened, and iOS hides
    /// that it was moved. An error (the app tries again), never a new empty database.
    @Test func aSharedFileThatCannotBeOpenedIsNeverReplaced() throws {
        let unreadable = Data("not a database, cannot be opened".utf8)
        try FileManager.default.createDirectory(at: shared.deletingLastPathComponent(), withIntermediateDirectories: true)
        try unreadable.write(to: shared)
        #expect(throws: (any Error).self) { try files.openDatabase(defaults: defaults) }
        #expect(!DatabaseFiles.exists(files.original))
        #expect(try Data(contentsOf: shared) == unreadable)
        #expect(!moved)
    }

    // MARK: The widgets' side

    @Test func aWidgetNeverCreatesTheDatabase() throws {
        #expect(try AppDatabase.openForWidgets(at: shared) == nil)
        #expect(try AppDatabase.openForWidgets(at: nil) == nil)
        #expect(!DatabaseFiles.exists(shared))
    }

    /// An update added a table: only the app changes the tables, the widget asks to open it.
    @Test func aWidgetWaitsForTheAppToUpdateTheTables() throws {
        try FileManager.default.createDirectory(at: shared.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: shared)   // a database where no migration ran yet
        #expect(try AppDatabase.openForWidgets(at: shared) == nil)
    }

    /// The app has the database open while a widget counts in it: both see every count.
    @Test func theAppAndAWidgetCountInTheSameDatabase() throws {
        let app = DhikrStore(database: try files.openDatabase(defaults: defaults))
        let item = try app.add(name: "A", loopSize: 33, initialTotal: 0)
        for _ in 0..<20 {
            try app.applyDelta(1, to: item.id, day: day)
            let widget = try #require(try AppDatabase.openForWidgets(at: shared))
            try DhikrStore(database: widget).applyDelta(1, to: item.id, day: day)
            #expect(try WidgetCounts(widget, day: day).adhkar.first?.today == app.todayCount(id: item.id, day: day))
            try widget.close()
        }
        #expect(try app.counts(of: item.id, day: day) == CountSnapshot(total: 40, today: 40))
    }

    /// The work of one widget tap (open, save, read all counts, close) must be far below what a
    /// finger notices. Generous limit: CI machines are slow.
    @Test func aWidgetTapIsQuick() throws {
        let app = DhikrStore(database: try files.openDatabase(defaults: defaults))
        for index in 0..<40 { _ = try app.add(name: "Dhikr \(index)", loopSize: 33, initialTotal: 0) }
        let id = try #require(try app.allDhikr().first?.id)
        let clock = ContinuousClock()
        let time = try clock.measure {
            for _ in 0..<10 {
                let widget = try #require(try AppDatabase.openForWidgets(at: shared))
                try DhikrStore(database: widget).applyDelta(1, to: id, day: day)
                _ = try WidgetCounts(widget, day: day)
                try widget.close()
            }
        }
        print("One widget tap: \(time / 10)")
        #expect(time / 10 < .milliseconds(250))
    }
}
