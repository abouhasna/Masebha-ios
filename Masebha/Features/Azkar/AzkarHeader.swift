import SwiftUI

/// The top bar of the Azkar screen, as on Android: the weekday and the Hijri date on the reading
/// side, "Support us" on the other side.
struct AzkarToolbar: ViewModifier {
    let palette: ThemePalette
    let hijriOffset: Int
    let language: AppLanguage
    let now: Date
    let onSupport: () -> Void
    @State private var hasSideStrip = false

    func body(content: Content) -> some View {
        bar(content)
            // iPhone Duo's inner screen: a strip along the side (see `SideStripBar`). Never on a normal iPhone.
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.safeAreaInsets.leading > 0 || proxy.safeAreaInsets.trailing > 0
            } action: { hasSideStrip = $0 }
    }

    /// With a side strip, iOS moves the bar's buttons into it: the date then stays in the bar's
    /// middle, and the button is its heart alone.
    @ViewBuilder
    private func bar(_ content: Content) -> some View {
        let color = ColorMath.readableIcon(accent: palette.toolsAccent, on: palette.tools)
        if #available(iOS 26.0, *) {
            content.toolbar {
                if hasSideStrip {
                    ToolbarItem(placement: .principal) { date(color, centered: true) }
                }
                if !hasSideStrip {
                    ToolbarItem(placement: .topBarLeading) { date(color, centered: false) }
                        .sharedBackgroundVisibility(.hidden)   // text, not a button: no glass capsule
                }
                ToolbarItem(placement: .topBarTrailing) {
                    SupportPill(color: color, showsText: !hasSideStrip, action: onSupport)
                }
                .sharedBackgroundVisibility(BarGlass.isReadable ? .automatic : .hidden)
            }
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) { date(color, centered: false) }
                ToolbarItem(placement: .topBarTrailing) {
                    SupportPill(color: color, showsText: true, action: onSupport)
                }
            }
        }
    }

    private func date(_ color: ARGB, centered: Bool) -> some View {
        HijriHeader(color: color, offset: hijriOffset, language: language, now: now, centered: centered)
    }
}

/// Weekday and Hijri date in the toolbar (≈ the Android toolbar header).
struct HijriHeader: View {
    let color: ARGB
    let offset: Int
    let language: AppLanguage
    let now: Date
    let centered: Bool

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 0) {
            Text(HijriDate.weekday(for: now, language: language))
                .appFont(13, .medium)
                .opacity(0.9)
            Text(HijriDate.text(for: now, offsetDays: offset, language: language))
                .appFont(17, .bold)
                .accessibilityIdentifier("list.hijriDate")
        }
        .foregroundStyle(Color(argb: color))
        .fixedSize()
        // Bars do not grow with the system text size: the date and the button always fit side by side.
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

/// "Support us" with its red heart: opens the Support screen.
struct SupportPill: View {
    let color: ARGB
    let showsText: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(argb: 0xFFE5_3935))
                if showsText {
                    Text(tr("list.support"))
                        .appFont(15, .medium)
                        .foregroundStyle(Color(argb: color))
                }
            }
            .fixedSize()
            .padding(.horizontal, showsText ? 10 : 4)
            .frame(height: 34)
            .background { background }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityLabel(tr("list.support"))
        .accessibilityIdentifier("list.support")
    }

    /// iOS 27 draws a glass capsule around toolbar items; earlier versions get ours (see `BarGlass`).
    @ViewBuilder
    private var background: some View {
        if !BarGlass.isReadable {
            Capsule().fill(Color(argb: color).opacity(0.15))
                .overlay(Capsule().stroke(Color(argb: color).opacity(0.2), lineWidth: 1))
        }
    }
}

/// The tip above the azkar about goal mode (≈ page_tip.xml): a tap opens Settings, the X hides it
/// for good. Turning goal mode on hides it for good too.
struct GoalTip: View {
    let palette: ThemePalette
    let onOpen: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    Image(systemName: "target")
                        .font(.system(size: 18, weight: .semibold))
                        .accessibilityHidden(true)
                    Text(tr("goal.tip"))
                        .appFont(14, .medium)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("goal.tip")
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(tr("common.close"))
            .accessibilityIdentifier("goal.tip.close")
        }
        .buttonStyle(.plain)   // two buttons in one list row: each takes only its own taps
        .foregroundStyle(Color(argb: ColorMath.readableIcon(accent: palette.toolsAccent, on: palette.tools)))
        .padding(.leading, 14)
        .padding(.trailing, 2)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(argb: palette.tools)))
    }
}
