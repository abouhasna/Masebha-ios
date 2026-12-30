import SwiftUI

/// One wird on the list (≈ WirdAdapter): name, number of azkar (or progress), today's status.
struct WirdCard: View {
    let wird: WirdSummary
    let palette: ThemePalette
    var isReordering = false
    let onEdit: () -> Void
    let onReorderItems: () -> Void
    let onReminder: () -> Void
    let onReset: () -> Void
    let onReorder: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(wird.name)
                    .appFont(22, .medium, relativeTo: .title3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("wird.card.name")
                Text(countText)
                    .appFont(14, .regular)
                    .opacity(0.9)
                    .accessibilityIdentifier("wird.card.count")
            }
            VStack(alignment: .trailing, spacing: 4) {
                StatusChip(state: wird.state, textColor: palette.text, id: "wird.card.status")
                    .padding(.trailing, 8)
                if isReordering {
                    ReorderHandle()
                } else {
                    Menu {
                        Button(tr("common.edit"), systemImage: "pencil", action: onEdit)
                        // Android's order: edit, reorder azkar, daily reminder, reset, delete.
                        Button(tr("wird.menu.reorder_items"), systemImage: "list.number", action: onReorderItems)
                            .disabled(wird.itemCount < 2)
                        Button(reminderLabel, systemImage: wird.reminderMinute == nil ? "bell" : "bell.fill",
                               action: onReminder)
                        Button(tr("common.reset"), systemImage: "arrow.counterclockwise", action: onReset)
                        Button(tr("card.reorder"), systemImage: "arrow.up.arrow.down", action: onReorder)
                        Button(tr("common.delete"), systemImage: "trash", role: .destructive, action: onDelete)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 20, weight: .bold))
                            .rotationEffect(.degrees(90))
                            .frame(width: 44, height: 40)
                            .contentShape(Rectangle())
                    }
                    .readableMenuIcons()
                    .accessibilityLabel(tr("card.menu"))
                    .accessibilityIdentifier("wird.card.menu")
                }
            }
            .fixedSize()
        }
        .foregroundStyle(Color(argb: palette.text))
        .padding(.vertical, 12)
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(argb: palette.card))
                .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wird.card")
    }

    /// "Daily reminder", or "Daily reminder: 08:00" when one is set (Android shows the time too).
    private var reminderLabel: String {
        guard let minute = wird.reminderMinute else { return tr("wird.menu.reminder") }
        return tr("wird.menu.reminder_at", WirdReminder.timeText(minute))
    }

    private var countText: String {
        let count = wird.state == .started ? "\(wird.finishedCount)/\(wird.itemCount)" : "\(wird.itemCount)"
        return tr("wird.card.count", count)
    }
}
