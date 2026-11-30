import SwiftUI
import UIKit

/// ⋮ → Daily reminder (≈ Android's time picker): a time for this wird's daily notification, which
/// opens the wird when tapped. "Turn off" appears once a reminder is set.
struct WirdReminderSheet: View {
    let wirdName: String
    let currentMinute: Int?
    /// Saves (minutes after midnight, nil = off) and returns what iOS has, or nil if saving failed.
    let onSave: (Int?) async -> ReminderStatus?

    @Environment(\.dismiss) private var dismiss
    @State private var time: Date
    @State private var saving = false
    @State private var problem: String?
    @State private var showPermissionAlert = false

    init(wirdName: String, currentMinute: Int?, onSave: @escaping (Int?) async -> ReminderStatus?) {
        self.wirdName = wirdName
        self.currentMinute = currentMinute
        self.onSave = onSave
        let minute = currentMinute ?? 8 * 60   // 08:00 for a new reminder, like the daily reminder
        var components = DateComponents()
        components.hour = minute / 60
        components.minute = minute % 60
        _time = State(initialValue: Calendar.current.date(from: components) ?? Date())
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DatePicker(tr("reminder.time"), selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .environment(\.locale, Locale(identifier: "en_GB"))   // 24-hour clock, ASCII digits
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("wird.reminder.time")
                } header: {
                    Text(wirdName)
                } footer: {
                    Text(tr("wird.reminder.hint"))
                }

                if currentMinute != nil {
                    Section {
                        Button(role: .destructive) {
                            save(nil)
                        } label: {
                            Text(tr("wird.reminder.off")).frame(maxWidth: .infinity)
                        }
                        .disabled(saving)
                        .accessibilityIdentifier("wird.reminder.off")
                    }
                }

                if let problem {
                    Section {
                        Text(problem).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(tr("wird.menu.reminder"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("common.cancel")) { dismiss() }
                        .accessibilityIdentifier("wird.reminder.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("common.save")) { save(selectedMinute) }
                        .bold()
                        .disabled(saving)
                        .accessibilityIdentifier("wird.reminder.save")
                }
            }
            // Saved, but iOS does not allow the app's notifications: the same choice as the daily reminder.
            .alert(tr("reminder.permission"), isPresented: $showPermissionAlert) {
                Button(tr("reminder.open_settings")) {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                    dismiss()
                }
                Button(tr("common.cancel"), role: .cancel) { dismiss() }
            }
        }
        .tint(Color(argb: SettingsStyle.accent))
        .presentationDetents([.medium, .large])
    }

    private var selectedMinute: Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        return (parts.hour ?? 8) * 60 + (parts.minute ?? 0)
    }

    private func save(_ minute: Int?) {
        saving = true
        problem = nil
        Task {
            let status = await onSave(minute)
            saving = false
            switch status {
            case nil: problem = tr("error.save")
            case .notAllowed?: showPermissionAlert = true
            default: dismiss()
            }
        }
    }
}
