import SwiftUI

/// Today's status on a card: "Not started", "In progress" or "Done" (≈ WirdAdapter.bindStatus).
/// Used by the wird cards, and by the azkar cards in goal mode. It uses the card's text color with
/// a different icon per state, so it is readable on every theme.
struct StatusChip: View {
    let state: WirdDayState
    let textColor: ARGB
    let id: String

    var body: some View {
        let text = Color(argb: textColor)
        let (icon, label): (String, String) = switch state {
        case .notStarted: ("circle", tr("wird.status.not_started"))
        case .started: ("circle.lefthalf.filled", tr("wird.status.started"))
        case .done: ("checkmark.circle.fill", tr("wird.status.done"))
        }
        let done = state == .done
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)
            Text(label)
                .appFont(12, .medium)
        }
        // "Done" is white on green, clear at a glance on every theme (a light outline keeps it
        // visible on green cards too); the other states use the card's text color.
        .foregroundStyle(done ? Color.white : text)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(done ? Color(argb: 0xFF1E_8E3E) : text.opacity(state == .started ? 0.14 : 0)))
        .overlay(Capsule().stroke(done ? Color.white.opacity(0.55) : text.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}
