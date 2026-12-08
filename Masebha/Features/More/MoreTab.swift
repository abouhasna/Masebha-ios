import SwiftUI
import StoreKit

/// The More tab (≈ Android's More page): support, settings, ideas and contact, rating, sharing and
/// links. The total and "Reset all" are on the Statistics tab, as on Android.
struct MoreTab: View {
    @State private var path: [MoreRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            MoreView()
                .navigationDestination(for: MoreRoute.self) { route in
                    switch route {
                    case .support: SupportView()
                    }
                }
        }
        .modifier(TabContentTint())
        .onChange(of: AppRouting.shared.openSupport, initial: true) { _, open in
            guard open else { return }
            AppRouting.shared.openSupport = false
            path = [.support]   // a widget's "for supporters" tap
        }
    }
}

enum MoreRoute: Hashable {
    case support
}

struct MoreView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        let isSupporter = environment.entitlements.isSupporter
        List {
            Section {
                NavigationLink {
                    SupportView()
                } label: {
                    SettingsRowLabel(icon: isSupporter ? "checkmark.seal.fill" : "heart.fill", title: tr("more.support"),
                                     subtitle: isSupporter ? tr("more.support.thanks") : tr("more.support.summary"))
                }
                .settingsRowBackground()
                .accessibilityIdentifier("more.support")
            }

            Section {
                NavigationLink {
                    SettingsView()
                } label: {
                    SettingsRowLabel(icon: "gearshape.fill", title: tr("more.settings"))
                }
                .settingsRowBackground()
                .accessibilityIdentifier("more.settings")
            }

            Section {
                link(tr("more.suggest"), subtitle: tr("more.suggest.summary"), icon: "lightbulb.fill",
                     url: AppLinks.suggestions, id: "more.suggest")
                link(tr("more.contact"), icon: "envelope.fill", url: AppLinks.contact, id: "more.contact")
                Button {
                    // The App Store's review page once the app's id is known; Apple's prompt until then.
                    if let page = AppLinks.writeReview { openURL(page) } else { requestReview() }
                } label: {
                    SettingsRowLabel(icon: "star.fill", title: tr("more.rate"))
                }
                .settingsRowBackground()
                .accessibilityIdentifier("more.rate")
                ShareLink(item: tr("share.text", AppLinks.store.absoluteString)) {
                    SettingsRowLabel(icon: "square.and.arrow.up", title: tr("more.share"))
                }
                .settingsRowBackground()
                .accessibilityIdentifier("more.share")
            } header: {
                Text(tr("more.feedback"))
            }

            Section {
                link(tr("more.youtube"), icon: "play.rectangle.fill", url: AppLinks.youtube, id: "more.youtube")
                link(tr("more.telegram"), icon: "paperplane.fill", url: AppLinks.telegram, id: "more.telegram")
            } header: {
                Text(tr("more.follow"))
            }
        }
        .settingsListStyle()
        .navigationTitle(tr("tab.more"))
        .navigationBarTitleDisplayMode(.inline)
        .themedNavigationBar(environment.palette.tools)
    }

    private func link(_ title: String, subtitle: String? = nil, icon: String, url: URL, id: String) -> some View {
        Link(destination: url) {
            SettingsRowLabel(icon: icon, title: title, subtitle: subtitle)
        }
        .settingsRowBackground()
        .accessibilityIdentifier(id)
    }
}
