import SwiftUI
import WidgetKit
import AppIntents

/// iOS 18: a dhikr counter in Control Center, on the Lock Screen, or on the Action Button
/// (iPhone 15 Pro and later): each press counts +1, like a tasbeeh in the hand. The title is the
/// dhikr, the value today's count.
@available(iOS 18.0, *)
struct DhikrControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: WidgetKinds.control, provider: DhikrControlProvider()) { value in
            ControlWidgetButton(value.title, action: CountDhikrIntent(dhikrID: value.dhikrID)) { _ in
                Label(value.detail, systemImage: value.isLocked ? "lock.fill" : "circle.dotted")
            }
        }
        .displayName("widget.control.name")
        .description("widget.control.description")
        .promptsForUserConfiguration()
    }
}

@available(iOS 18.0, *)
nonisolated struct DhikrControlValue: Sendable {
    var dhikrID: Int64
    var title: String
    var detail: String
    /// Not a supporter: a press counts nothing (the app checks it too).
    var isLocked: Bool
}

@available(iOS 18.0, *)
nonisolated struct DhikrControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: SelectDhikrControlIntent) -> DhikrControlValue {
        value(for: configuration)
    }

    func currentValue(configuration: SelectDhikrControlIntent) async throws -> DhikrControlValue {
        value(for: configuration)
    }

    private func value(for configuration: SelectDhikrControlIntent) -> DhikrControlValue {
        let saved = WidgetStore.read()
        let look = WidgetLook(saved)
        guard let saved, saved.isSupporter else {
            return DhikrControlValue(dhikrID: 0, title: look.tr("app.name"), detail: look.tr("widget.locked.title"),
                                     isLocked: true)
        }
        guard saved.needsApp != true else {
            return DhikrControlValue(dhikrID: 0, title: look.tr("app.name"), detail: look.tr("widget.open_app"),
                                     isLocked: false)
        }
        let day = DayKey.today()
        let chosen = configuration.dhikr.flatMap { saved.dhikr(Int64($0.id), on: day) }
        guard let dhikr = chosen ?? saved.adhkar.first.flatMap({ saved.dhikr($0.id, on: day) }) else {
            return DhikrControlValue(dhikrID: 0, title: look.tr("app.name"), detail: look.tr("widget.empty.adhkar"),
                                     isLocked: false)
        }
        return DhikrControlValue(dhikrID: dhikr.id, title: dhikr.name, detail: NumberText.grouped(dhikr.today),
                                 isLocked: false)
    }
}
