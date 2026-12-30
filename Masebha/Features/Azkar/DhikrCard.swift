import SwiftUI

/// One card of the Azkar list (≈ custom_cardview.xml).
struct DhikrCard: View {
    let dhikr: Dhikr
    let palette: ThemePalette
    let now: Date
    /// Goal mode: today's count, for the status shown instead of the date. nil = goal mode is off.
    var goalToday: Int?
    var isReordering = false
    let onEdit: () -> Void
    let onOutsideCount: () -> Void
    let onReset: () -> Void
    let onReorder: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(dhikr.name)
                    .appFont(25, .medium, relativeTo: .title2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("card.name")
                Text(NumberText.grouped(dhikr.total))
                    .appFont(14, .regular)
                    .opacity(0.9)
                    .accessibilityIdentifier("card.total")
            }
            // Both pinned to the card's edge: the ⋮ stays in the same place whatever the label says.
            VStack(alignment: .trailing, spacing: goalToday == nil ? 0 : 4) {
                if let goalToday {
                    StatusChip(state: .ofGoal(today: goalToday, loopSize: dhikr.loopSize), textColor: palette.text,
                               id: "card.goalStatus")
                        .padding(.trailing, 8)
                } else {
                    Text(lastOpenedText)
                        .appFont(12, .light)
                        .opacity(0.75)
                        .lineLimit(1)
                        .padding(.trailing, 8)
                        .accessibilityIdentifier("card.lastOpened")
                }
                if isReordering {
                    // Our own ≡ (iOS's built-in handles are always gray and could vanish on some
                    // colors). Card text color: as visible as the dhikr name on every theme.
                    ReorderHandle()
                } else {
                    Menu {
                        Button(tr("common.edit"), systemImage: "pencil", action: onEdit)
                        Button(tr("card.outside_count"), systemImage: "plus.circle", action: onOutsideCount)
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
                    .accessibilityIdentifier("card.menu")
                }
            }
            .fixedSize()
        }
        .foregroundStyle(Color(argb: palette.text))
        .padding(.vertical, 11)
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(argb: palette.card))
                .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card")
    }

    private var lastOpenedText: String {
        switch LastOpened.describe(dhikr.lastOpenedAt, now: now) {
        case .never: tr("card.opened.never")
        case .justNow: tr("card.opened.recent")
        case .today(let time): tr("card.opened.today", time)
        case .yesterday(let time): tr("card.opened.yesterday", time)
        case .date(let date): date
        }
    }
}
