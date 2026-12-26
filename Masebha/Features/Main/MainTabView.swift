import SwiftUI
import StoreKit

/// The bottom tabs: Azkar | Wird | More (replaces the Android bottom navigation and side drawer).
///
/// Apple's standard tab bar: iOS colors the bar and its icons itself (on iOS 26 the glass picks
/// dark or light icons from what is behind it), so it stays readable on every theme. Only the
/// selected tab is green: a darker green on light glass, a brighter one on dark glass (the
/// "TabSelected" color has both, and iOS picks).
struct MainTabView: View {
    @State private var selection: Tab = .azkar

    enum Tab: Hashable {
        case azkar, wird, stats, more
    }

    var body: some View {
        TabView(selection: $selection) {
            AzkarTab()
                .tabItem { Label { Text(tr("tab.azkar")) } icon: { Image("TabAzkar") } }
                .tag(Tab.azkar)
                .accessibilityIdentifier("tab.azkar")
            WirdTab()
                .tabItem { Label { Text(tr("tab.wird")) } icon: { Image("TabWird") } }
                .tag(Tab.wird)
            StatsTab()
                .tabItem { Label(tr("tab.stats"), systemImage: "chart.bar.fill") }
                .tag(Tab.stats)
            MoreTab()
                .tabItem { Label(tr("tab.more"), systemImage: "ellipsis.circle.fill") }
                .tag(Tab.more)
        }
        .tint(Color("TabSelected"))
        .modifier(LaunchPopupsPresenter())
        // A tapped reminder or widget: the tab opens the screen (WirdTab, AzkarTab, MoreTab).
        .onChange(of: AppRouting.shared.wirdToOpen, initial: true) { _, wirdID in
            if wirdID != nil { selection = .wird }
        }
        .onChange(of: AppRouting.shared.dhikrToOpen, initial: true) { _, dhikrID in
            if dhikrID != nil { selection = .azkar }
        }
        .onChange(of: AppRouting.shared.openSupport, initial: true) { _, open in
            if open { selection = .more }
        }
    }
}

/// Navigation of the Azkar tab: the list, and on top of it the counter, or the Support screen
/// (the top bar) or Settings (the tip about goal mode).
struct AzkarTab: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.requestReview) private var requestReview
    @State private var path: [AzkarRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            AzkarListView(onOpen: { open(.counter($0)) }, onSupport: { open(.support) },
                          onSettings: { open(.settings) })
                .navigationDestination(for: AzkarRoute.self) { route in
                    switch route {
                    case .counter(let dhikrID): CounterView(dhikrID: dhikrID)
                    case .support: SupportView()
                    case .settings: SettingsView()
                    }
                }
        }
        .modifier(TabContentTint())
        .onChange(of: AppRouting.shared.dhikrToOpen, initial: true) { _, dhikrID in
            // A widget's dhikr name was tapped: open its counter (if it still exists).
            guard let dhikrID else { return }
            AppRouting.shared.dhikrToOpen = nil
            guard (try? environment.store.dhikr(id: dhikrID)) != nil else { return }
            path = [.counter(dhikrID)]
        }
        .onChange(of: path) { old, new in
            // Back from counting, once, from the 7th launch: Apple's own rating prompt (Apple
            // decides whether it really shows; it never shows more than 3 times a year).
            guard case .counter? = old.last, new.isEmpty else { return }
            if environment.takeReviewTurn() { requestReview() }
        }
    }

    /// Replace instead of append: a fast double tap can never open two screens.
    private func open(_ route: AzkarRoute) {
        if path.isEmpty { path = [route] }
    }
}

enum AzkarRoute: Hashable {
    case counter(Int64)
    case support
    case settings
}

/// Buttons inside a tab ("Done", back arrows) use the theme's toolbar accent, made readable on
/// the toolbar color. Applied inside each tab, never on the TabView, so the tab bar keeps iOS's colors.
struct TabContentTint: ViewModifier {
    @Environment(AppEnvironment.self) private var environment

    func body(content: Content) -> some View {
        let palette = environment.palette
        content.tint(Color(argb: ColorMath.readableIcon(accent: palette.toolsAccent, on: palette.tools)))
    }
}
