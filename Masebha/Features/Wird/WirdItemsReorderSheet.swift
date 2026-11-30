import SwiftUI

/// ⋮ → Reorder azkar (≈ WirdReorderDialog): the wird's azkar, two lines each, dragged by their
/// ≡ handle. Save writes the new order in one go; Cancel changes nothing. Today's progress stays
/// with each zikr, so a wird in progress continues where it was.
struct WirdItemsReorderSheet: View {
    let title: String
    let onSave: ([Int64]) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var rows: [WirdDraft]
    @State private var problem: String?

    init(title: String, rows: [WirdDraft], onSave: @escaping ([Int64]) throws -> Void) {
        self.title = title
        self.onSave = onSave
        _rows = State(initialValue: rows)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(rows, id: \.itemID) { row in
                        Text(row.body)
                            .appFont(17, .regular)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                            .accessibilityIdentifier("wird.reorder.row")
                    }
                    .onMove { source, destination in
                        rows.move(fromOffsets: source, toOffset: destination)
                    }
                } header: {
                    Text(tr("wird.reorder.hint"))
                }

                if let problem {
                    Section {
                        Text(problem)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("wird.reorder.problem")
                    }
                }
            }
            // Always in move mode: the ≡ handles are there from the start, no extra tap needed.
            .environment(\.editMode, .constant(.active))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("common.cancel")) { dismiss() }
                        .accessibilityIdentifier("wird.reorder.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("common.save")) { save() }
                        .bold()
                        .accessibilityIdentifier("wird.reorder.save")
                }
            }
        }
        .tint(Color(argb: SettingsStyle.accent))
        .presentationDetents([.large])
    }

    private func save() {
        do {
            try onSave(rows.map(\.itemID))
            dismiss()
        } catch {
            problem = tr("error.save")
        }
    }
}
