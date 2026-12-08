import SwiftUI
import WidgetKit

/// Two pictures on the Support page that show what supporters get: a wird being read, and the
/// widgets on a Home Screen (the real widget views, with sample data). They are drawn live in the
/// user's theme and language, so there are no image files to keep up to date. They are only
/// pictures: nothing in them can be tapped, and VoiceOver reads the text under each.
///
/// Everything comes from the arguments (no environment), so the unit tests can draw it too.
struct SupporterShowcase: View {
    let palette: ThemePalette
    let pattern: Bool
    let language: AppLanguage
    /// Supporters also read how to add a widget (iOS has no way for an app to add one itself).
    let isSupporter: Bool

    var body: some View {
        let look = ShowcaseSample.look(language: language, palette: palette)
        let sample = ShowcaseSample(look)
        VStack(spacing: 16) {
            ShowcaseCard(icon: "list.number", title: look.tr("support.showcase.wird.title"),
                         text: look.tr("support.showcase.wird.text"), id: "support.showcase.wird") {
                WirdPicture(wird: sample.wird, palette: palette, pattern: pattern)
            }
            ShowcaseCard(icon: "square.grid.2x2.fill", title: look.tr("support.showcase.widgets.title"),
                         text: look.tr("support.showcase.widgets.text"),
                         footnote: isSupporter ? look.tr("support.showcase.widgets.howto") : nil,
                         id: "support.showcase.widgets") {
                WidgetsPicture(sample: sample, look: look, wallpaper: palette.tools)
            }
        }
    }
}

/// What the pictures show: two adhkar, and a zikr of the built-in morning wird (Arabic in both
/// languages, like the built-in wirds), where a user who is part-way through it would be.
struct ShowcaseSample {
    let adhkar: [WidgetSnapshot.Dhikr]
    let wird: WidgetSnapshot.Wird

    init(_ look: WidgetLook) {
        adhkar = [
            WidgetSnapshot.Dhikr(id: 1, name: look.tr("seed.subhan_allah"), loopSize: 33, total: 4_521, today: 21),
            WidgetSnapshot.Dhikr(id: 2, name: look.tr("seed.istighfar"), loopSize: 100, total: 12_480, today: 70),
        ]
        let item = WidgetSnapshot.Item(index: 10, body: look.tr("support.sample.zikr"), count: 4, target: 7)
        wird = WidgetSnapshot.Wird(id: 3, name: look.tr("widget.sample.wird"), itemCount: 23, finished: 10,
                                   current: item, inProgress: true, first: nil)
    }

    /// The widgets' look in this language and theme (the same colors the app gives the real ones).
    static func look(language: AppLanguage, palette: ThemePalette) -> WidgetLook {
        WidgetLook(WidgetSnapshot(day: "", isSupporter: true, language: language.rawValue,
                                  colors: .init(background: palette.counterBackground, text: palette.counterText,
                                                ring: palette.ring),
                                  adhkar: [], wirds: []))
    }
}

/// A picture with a title and a short text under it, on the Support page's card color.
struct ShowcaseCard<Picture: View>: View {
    let icon: String
    let title: String
    let text: String
    var footnote: String? = nil
    let id: String
    @ViewBuilder let picture: Picture

    var body: some View {
        VStack(spacing: 0) {
            picture
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(argb: SupportStyle.gold))
                    Text(title)
                        .appFont(18, .bold)
                }
                Text(text)
                    .appFont(14, .regular)
                    .opacity(0.75)
                if let footnote {
                    Text(footnote)
                        .appFont(13, .medium)
                        .foregroundStyle(Color(argb: SupportStyle.gold))
                        .padding(.top, 4)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .background(Color(argb: SettingsStyle.row))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

/// The wird screen in small, in the theme's counter colors: the wird's progress and the position
/// of the zikr, the zikr, and its ring.
struct WirdPicture: View {
    let wird: WidgetSnapshot.Wird
    let palette: ThemePalette
    let pattern: Bool
    @Environment(\.appFontFamily) private var family

    var body: some View {
        let color = Color(argb: palette.counterText)
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                // Fills from the start side (the right in Arabic), like the wird screen's bar.
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(color.opacity(0.18))
                        Capsule().fill(Color(argb: palette.ring))
                            .frame(width: geometry.size.width * Double(wird.finished) / Double(max(1, wird.itemCount)))
                    }
                }
                .frame(height: 6)
                Text(verbatim: "\((wird.current?.index ?? 0) + 1) / \(wird.itemCount)")
                    .font(.custom(family.postScriptName(.medium), fixedSize: 14))
                    .fixedSize()
            }
            if let item = wird.current {
                Text(item.body)
                    .font(.custom(family.postScriptName(.light), fixedSize: 21))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                ProgressRing(progress: Double(item.count) / Double(max(1, item.target)),
                             number: NumberText.grouped(item.count), detail: "/ " + NumberText.grouped(item.target),
                             palette: palette, numberSize: 38)
                    .frame(width: 140, height: 140)
            }
        }
        .foregroundStyle(color)
        .frame(maxWidth: 400)   // iPhone Duo's wide screen: no wider than on a phone
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity)
        .background(ThemedBackground(color: palette.counterBackground, pattern: pattern))
    }
}

/// A Home Screen in the theme's color with the widgets on it: two adhkar, and the wird.
struct WidgetsPicture: View {
    let sample: ShowcaseSample
    let look: WidgetLook
    let wallpaper: ARGB

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                ForEach(sample.adhkar) { dhikr in
                    widget(ratio: 1) {
                        DhikrWidgetView(content: .dhikr(dhikr), look: look, family: .systemSmall)
                    }
                }
            }
            widget(ratio: 364.0 / 170) {   // a medium widget's shape
                WirdWidgetView(content: .wird(sample.wird), look: look, family: .systemMedium)
            }
        }
        .frame(maxWidth: 400)   // iPhone Duo's wide screen: no wider than on a phone
        .padding(18)
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                Color(argb: wallpaper)
                LinearGradient(colors: [.white.opacity(0.16), .clear, .black.opacity(0.5)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    /// One widget as iOS shows it: the theme's background, rounded corners and margins.
    private func widget<Content: View>(ratio: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .overlay {
                content()
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(look.background)
                    .foregroundStyle(look.text)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
    }
}
