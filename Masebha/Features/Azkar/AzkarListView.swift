import SwiftUI

/// The home screen: the user's adhkar as cards (≈ MainActivity + MyAdapter on Android).
/// Tap a card to count, ⋮ for edit / a count made outside the app / reset / reorder / delete.
/// Reordering: press and hold a card, then drag it (iOS lifts it, like Android), at any time.
/// "⋮ → Reorder" opens a reorder mode that makes this visible: a ≡ on every card, a hint, and
/// cards that do not open while it is on. Every move is saved immediately.
struct AzkarListView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase
    let onOpen: (Int64) -> Void
    let onSupport: () -> Void
    let onSettings: () -> Void

    @State private var items: [Dhikr] = []
    @State private var todayCounts: [Int64: Int] = [:]
    @State private var now = Date()
    @State private var editor: DhikrEditorMode?
    @State private var outsideCount: Dhikr?
    @State private var pendingReset: Dhikr?
    @State private var pendingDelete: Dhikr?
    @State private var errorMessage: String?
    @State private var reordering = false

    var body: some View {
        let palette = environment.palette
        let settings = environment.settings
        List {
            if !settings.goalTipDone && !reordering {
                GoalTip(palette: palette, onOpen: onSettings) { withAnimation { settings.goalTipDone = true } }
                    .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            ForEach(items) { item in
                DhikrCard(dhikr: item, palette: palette, now: now,
                          goalToday: settings.goalMode ? todayCounts[item.id] ?? 0 : nil, isReordering: reordering,
                          onEdit: { editor = .edit(item) },
                          onOutsideCount: { outsideCount = item },
                          onReset: { pendingReset = item },
                          onReorder: startReordering,
                          onDelete: { pendingDelete = item })
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if !reordering { onOpen(item.id) }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            // Press and hold, then drag (no edit mode needed since iOS 16).
            .onMove(perform: move)
        }
        .listStyle(.plain)
        // No forced light/dark mode here: iOS 26 would pass it on to the glass buttons of the
        // toolbar ("Done" became a pale capsule with white text on light themes).
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 88, for: .scrollContent)   // the last card is never hidden by "+"
        .background(ThemedBackground(color: palette.background, pattern: environment.showsPattern))
        .overlay {
            if items.isEmpty {
                Text(tr("list.empty"))
                    .appFont(17, .regular)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(argb: ColorMath.isLight(palette.background) ? 0xFF1E_1E1E : 0xFFFF_FFFF))
                    .opacity(0.7)
                    .padding(40)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if !reordering {
                FloatingAddButton(palette: palette, label: tr("list.add"), id: "list.add") { editor = .add }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if reordering {
                ReorderBar(palette: palette) { withAnimation { reordering = false } }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .modifier(AzkarToolbar(palette: palette, hijriOffset: settings.hijriOffset, language: settings.language,
                               now: now, onSupport: onSupport))
        .themedNavigationBar(palette.tools)
        .tabBar(over: palette.background)
        .sheet(item: $editor) { mode in
            DhikrEditorSheet(mode: mode) { output in
                try save(output, mode: mode)
            }
            .appLanguageAndFont(environment)
        }
        .sheet(item: $outsideCount) { item in
            OutsideCountSheet(dhikr: item) { count in
                try environment.store.applyDelta(count, to: item.id, day: DayKey.today())
                reload()
            }
            .appLanguageAndFont(environment)
        }
        .alert(tr("common.reset"), isPresented: isPresented($pendingReset), presenting: pendingReset) { item in
            Button(tr("common.reset"), role: .destructive) { reset(item) }
            Button(tr("common.cancel"), role: .cancel) {}
        } message: { _ in
            Text(tr("list.reset.message"))
        }
        .alert(tr("common.delete"), isPresented: isPresented($pendingDelete), presenting: pendingDelete) { item in
            Button(tr("common.delete"), role: .destructive) { delete(item) }
            Button(tr("common.cancel"), role: .cancel) {}
        } message: { _ in
            Text(tr("list.delete.message"))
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
    }

    // MARK: Actions

    private func startReordering() {
        guard items.count > 1 else { return }
        withAnimation { reordering = true }
    }

    private func reload() {
        now = Date()
        do {
            items = try environment.store.allDhikr()
            todayCounts = try environment.store.counts(on: DayKey.today())
        } catch {
            errorMessage = tr("error.load")
        }
    }

    private func save(_ output: DhikrForm.Output, mode: DhikrEditorMode) throws {
        switch mode {
        case .add:
            _ = try environment.store.add(name: output.name, loopSize: output.loopSize, initialTotal: output.total)
        case .edit(let dhikr):
            try environment.store.update(id: dhikr.id, name: output.name, loopSize: output.loopSize, total: output.total)
        }
        reload()
    }

    private func reset(_ item: Dhikr) {
        do {
            try environment.store.resetCount(of: item.id, day: DayKey.today())
        } catch {
            errorMessage = tr("error.save")
        }
        reload()
    }

    private func delete(_ item: Dhikr) {
        do {
            try environment.store.delete(id: item.id)
        } catch {
            errorMessage = tr("error.save")
        }
        reload()
    }

    private func move(from source: IndexSet, to destination: Int) {
        var reordered = items
        reordered.move(fromOffsets: source, toOffset: destination)
        items = reordered
        do {
            try environment.store.reorder(reordered.map(\.id))
        } catch {
            errorMessage = tr("error.save")
        }
        reload()
    }
}

/// Turns an optional into the Bool binding an alert needs.
func isPresented<T>(_ value: Binding<T?>) -> Binding<Bool> {
    Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
}
