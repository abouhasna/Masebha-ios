import SwiftUI

enum DhikrEditorMode: Identifiable {
    case add
    case edit(Dhikr)

    var id: String {
        switch self {
        case .add: "add"
        case .edit(let dhikr): "edit-\(dhikr.id)"
        }
    }

    var isEdit: Bool {
        if case .edit = self { return true }
        return false
    }
}

/// Add or edit a dhikr: text, beads per loop, and the count (≈ add_dialog.xml).
struct DhikrEditorSheet: View {
    let mode: DhikrEditorMode
    let onSave: (DhikrForm.Output) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var loopSize: String
    @State private var total: String
    /// The error message and the field it is shown under (so it is never hidden by the keyboard).
    @State private var problem: String?
    @State private var problemField: Field = .name

    private enum Field {
        case name, loop, total
    }

    init(mode: DhikrEditorMode, onSave: @escaping (DhikrForm.Output) throws -> Void) {
        self.mode = mode
        self.onSave = onSave
        switch mode {
        case .add:
            _name = State(initialValue: "")
            _loopSize = State(initialValue: "")
            _total = State(initialValue: "")
        case .edit(let dhikr):
            _name = State(initialValue: dhikr.name)
            _loopSize = State(initialValue: String(dhikr.loopSize))
            _total = State(initialValue: String(dhikr.total))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(tr("editor.name"), text: $name, axis: .vertical)
                        .lineLimit(1...6)
                        .appFont(18, .regular)
                        .accessibilityIdentifier("editor.name")
                } header: {
                    Text(tr("editor.name"))
                } footer: {
                    problemText(under: .name)
                }
                Section {
                    // Number pad with English digits only; Arabic digits pasted in are converted.
                    PlainTextField(placeholder: tr("editor.loop_size"), text: $loopSize, identifier: "editor.loopSize",
                                   keyboard: .asciiCapableNumberPad)
                        .onChange(of: loopSize) { _, value in
                            let clean = DhikrForm.digitsOnly(value, maxDigits: DhikrForm.maxLoopDigits)
                            if clean != value { loopSize = clean }
                        }
                } header: {
                    Text(tr("editor.loop_size"))
                } footer: {
                    problemText(under: .loop)
                }
                Section {
                    PlainTextField(placeholder: mode.isEdit ? tr("editor.total") : tr("editor.previous_count"),
                                   text: $total, identifier: "editor.total", keyboard: .asciiCapableNumberPad)
                        .onChange(of: total) { _, value in
                            let clean = DhikrForm.digitsOnly(value, maxDigits: DhikrForm.maxTotalDigits)
                            if clean != value { total = clean }
                        }
                } header: {
                    Text(mode.isEdit ? tr("editor.total") : tr("editor.previous_count"))
                } footer: {
                    problemText(under: .total)
                }
            }
            .navigationTitle(mode.isEdit ? tr("editor.title.edit") : tr("editor.title.add"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("common.cancel")) { dismiss() }
                        .accessibilityIdentifier("editor.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(mode.isEdit ? tr("common.save") : tr("common.add")) { save() }
                        .bold()
                        .accessibilityIdentifier("editor.save")
                }
            }
        }
        .tint(Color(argb: SettingsStyle.accent))
        .presentationDetents([.large])
        // An old error message disappears as soon as the user corrects a field.
        .onChange(of: name) { problem = nil }
        .onChange(of: loopSize) { problem = nil }
        .onChange(of: total) { problem = nil }
    }

    @ViewBuilder
    private func problemText(under field: Field) -> some View {
        if let problem, problemField == field {
            Text(problem)
                .appFont(15, .medium)
                .foregroundStyle(.red)
                .accessibilityIdentifier("editor.problem")
        }
    }

    private func save() {
        switch DhikrForm.validate(name: name, loopSize: loopSize, total: total, isEdit: mode.isEdit) {
        case .failure(.missingFields):
            show(tr("editor.error.fill"), under: firstEmptyField)
        case .failure(.zeroLoop):
            show(tr("editor.error.zero"), under: .loop)
        case .success(let output):
            do {
                try onSave(output)
                dismiss()
            } catch {
                show(tr("error.save"), under: .total)
            }
        }
    }

    private func show(_ message: String, under field: Field) {
        problemField = field
        problem = message
    }

    /// The field the "fill in the fields" message goes under: the first one that is missing.
    private var firstEmptyField: Field {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .name }
        if Int(loopSize) == nil { return .loop }
        return .total
    }
}
