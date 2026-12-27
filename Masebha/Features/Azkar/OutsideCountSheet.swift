import SwiftUI

/// "Counted outside the app today?" (card ⋮): azkar counted on a real tasbeeh. The number is added
/// to the dhikr's total and to today's count, like taps in the app (Android's rule).
struct OutsideCountSheet: View {
    let dhikr: Dhikr
    let onAdd: (Int) throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var count = ""
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PlainTextField(placeholder: tr("outside.count"), text: $count, identifier: "outside.count",
                                   keyboard: .asciiCapableNumberPad)
                        .onChange(of: count) { _, value in
                            problem = nil
                            let clean = DhikrForm.digitsOnly(value, maxDigits: DhikrForm.maxOutsideDigits)
                            if clean != value { count = clean }
                        }
                } header: {
                    Text(tr("outside.title"))
                        .appFont(17, .bold)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                        .padding(.bottom, 4)
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        if let problem {
                            Text(problem)
                                .appFont(15, .medium)
                                .foregroundStyle(.red)
                                .accessibilityIdentifier("outside.problem")
                        }
                        Text(tr("outside.message"))
                            .appFont(14, .regular)
                    }
                    .padding(.top, 4)
                }
            }
            .navigationTitle(dhikr.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("common.cancel")) { dismiss() }
                        .accessibilityIdentifier("outside.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("common.add")) { add() }
                        .bold()
                        .accessibilityIdentifier("outside.add")
                }
            }
        }
        .tint(Color(argb: SettingsStyle.accent))
        .presentationDetents([.medium, .large])
        // A half-height sheet is see-through on iOS 26: over a dark theme its gray text was hard to read.
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
    }

    private func add() {
        guard let value = DhikrForm.outsideCount(count) else {
            problem = tr("outside.error.positive")
            return
        }
        do {
            try onAdd(value)
            dismiss()
        } catch {
            problem = tr("error.save")
        }
    }
}
