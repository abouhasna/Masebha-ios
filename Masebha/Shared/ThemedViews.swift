import SwiftUI
import UIKit

/// Screen background: the theme color, plus the geometric pattern on supporter themes.
struct ThemedBackground: View {
    let color: ARGB
    let pattern: Bool

    var body: some View {
        Group {
            if pattern {
                Image(uiImage: KhatamPattern.tile(base: color))
                    .resizable(resizingMode: .tile)
            } else {
                Color(argb: color)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension View {
    /// Colors the navigation bar (and the status bar text) like the Android toolbar.
    /// `barShown`: false while the screen hides its bar (power mode).
    func themedNavigationBar(_ color: ARGB, barShown: Bool = true) -> some View {
        modifier(ThemedNavigationBar(color: color, barShown: barShown))
    }

    /// The ⋮ menu of a card, on older iOS versions (iOS 26 and later need nothing).
    /// - iOS 17 and 18 draw its icons in the color of the screen's buttons: white on most themes, on a
    ///   light menu. Here they get the color of the menu's text.
    /// - iOS 17 also gives a tap on ⋮ to the card, which opened the counter on top of the menu. An
    ///   empty tap action on the menu keeps the tap away from the card; the menu still opens.
    @ViewBuilder
    func cardMenu() -> some View {
        if #available(iOS 26.0, *) {
            self
        } else if #available(iOS 18.0, *) {
            tint(.primary)
        } else {
            tint(.primary).onTapGesture {}
        }
    }
}

/// On iPhone Duo, iOS puts the clock in a strip along the side of the screen and draws a dark shape
/// behind it; a colored bar running into that strip looked blurred there (owner's review). When the
/// screen has such a side strip, the app paints the bar's color itself, stopping where the strip
/// starts. A normal iPhone in portrait has no side strip: its bar is exactly as before.
private struct ThemedNavigationBar: ViewModifier {
    let color: ARGB
    let barShown: Bool
    @State private var hasSideStrip = false

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.safeAreaInsets.leading > 0 || proxy.safeAreaInsets.trailing > 0
            } action: { hasSideStrip = $0 }
            .overlay(alignment: .top) {
                if hasSideStrip && barShown {
                    // From the top of the screen down to the content: the bar's area, minus the strip.
                    // The reader itself stays inside the safe area (a reader that ignores it measures
                    // a zero inset); only the color reaches up into the bar's area.
                    GeometryReader { proxy in
                        Color(argb: color)
                            .frame(height: proxy.safeAreaInsets.top)
                            .ignoresSafeArea(.container, edges: .top)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .toolbarBackground(Color(argb: color), for: .navigationBar)
            .toolbarBackground(hasSideStrip ? .hidden : .visible, for: .navigationBar)
            .toolbarColorScheme(ColorMath.isLight(color) ? .light : .dark, for: .navigationBar)
    }
}

/// The dark grouped style of the Android Settings screen.
enum SettingsStyle {
    static let background: ARGB = 0xFF12_1212
    static let row: ARGB = 0xFF2E_2E2E
    static let accent: ARGB = 0xFF00_9736
}

extension View {
    func settingsListStyle() -> some View {
        scrollContentBackground(.hidden)
            .background(Color(argb: SettingsStyle.background).ignoresSafeArea())
            .environment(\.colorScheme, .dark)
            .tint(Color(argb: SettingsStyle.accent))
    }

    func settingsRowBackground() -> some View {
        listRowBackground(Color(argb: SettingsStyle.row))
    }
}

/// One settings row: an icon, a title and an optional summary line (like the Android preference rows).
struct SettingsRowLabel: View {
    let icon: String
    let title: String
    var subtitle: String?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .frame(width: 26)
                .foregroundStyle(.white.opacity(0.9))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .appFont(16, .medium)
                    .foregroundStyle(.white)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .appFont(13, .regular)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .padding(.vertical, 4)
    }
}
