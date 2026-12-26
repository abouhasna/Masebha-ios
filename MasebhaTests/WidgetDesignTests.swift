import XCTest
import SwiftUI
import WidgetKit
@testable import Masebha

/// Draws every widget size, in Arabic and English, in the default theme and a light one, as
/// pictures attached to the test results ("widget-…"): the CI Simulator's Home Screen cannot be
/// photographed with widgets on it. The frames use the widgets' sizes on a 6.3" iPhone.
final class WidgetDesignTests: XCTestCase {
    private let small = CGSize(width: 170, height: 170)
    private let medium = CGSize(width: 364, height: 170)
    private let large = CGSize(width: 364, height: 382)
    private let circular = CGSize(width: 72, height: 72)
    private let rectangular = CGSize(width: 172, height: 76)
    private let inline = CGSize(width: 234, height: 26)

    @MainActor
    func testDrawEveryWidget() throws {
        for language in ["ar", "en"] {
            let look = WidgetLook(snapshot(language: language, theme: ThemeRegistry.defaultTheme.palette))
            let dhikr = WidgetSnapshot.Dhikr(id: 1, name: look.tr("seed.subhan_allah_wabihamdih"), loopSize: 33,
                                             total: 12_480, today: 47)
            let item = WidgetSnapshot.Item(index: 3, body: language == "ar" ? Self.arabicZikr : Self.englishZikr,
                                           count: 41, target: 100)
            let wird = WidgetSnapshot.Wird(id: 1, name: look.tr("widget.sample.wird"), itemCount: 9, finished: 3,
                                           current: item, inProgress: true, first: item)
            var done = wird
            done.current = nil
            done.finished = 9

            draw(DhikrWidgetView(content: .dhikr(dhikr), look: look, family: .systemSmall), small, look, "\(language)-dhikr-small")
            draw(DhikrWidgetView(content: .dhikr(dhikr), look: look, family: .systemMedium), medium, look, "\(language)-dhikr-medium")
            draw(DhikrWidgetView(content: .dhikr(dhikr), look: look, family: .accessoryCircular), circular, look,
                 "\(language)-dhikr-lock-circular", lockScreen: true)
            draw(DhikrWidgetView(content: .dhikr(dhikr), look: look, family: .accessoryRectangular), rectangular, look,
                 "\(language)-dhikr-lock-rectangular", lockScreen: true)
            draw(DhikrWidgetView(content: .dhikr(dhikr), look: look, family: .accessoryInline), inline, look,
                 "\(language)-dhikr-lock-inline", lockScreen: true)
            draw(WirdWidgetView(content: .wird(wird), look: look, family: .systemMedium), medium, look, "\(language)-wird-medium")
            draw(WirdWidgetView(content: .wird(wird), look: look, family: .systemLarge), large, look, "\(language)-wird-large")
            draw(WirdWidgetView(content: .wird(done), look: look, family: .systemMedium), medium, look, "\(language)-wird-done")
            draw(DhikrWidgetView(content: .locked, look: look, family: .systemSmall), small, look, "\(language)-locked-small")
            draw(WirdWidgetView(content: .locked, look: look, family: .systemMedium), medium, look, "\(language)-locked-medium")
            draw(DhikrWidgetView(content: .empty, look: look, family: .systemSmall), small, look, "\(language)-empty-small")
            draw(DhikrWidgetView(content: .openApp, look: look, family: .systemSmall), small, look, "\(language)-open-app-small")
            draw(WirdWidgetView(content: .openApp, look: look, family: .systemMedium), medium, look, "\(language)-open-app-medium")
        }

        // A light supporter theme (Sage Ivory).
        let sage = try XCTUnwrap(ThemeRegistry.theme("theme9")).palette
        let look = WidgetLook(snapshot(language: "en", theme: sage))
        let dhikr = WidgetSnapshot.Dhikr(id: 1, name: "Astaghfirullah", loopSize: 100, total: 3_210, today: 160)
        let item = WidgetSnapshot.Item(index: 0, body: Self.englishZikr, count: 2, target: 3)
        let wird = WidgetSnapshot.Wird(id: 1, name: "Evening azkar", itemCount: 12, finished: 7, current: item,
                                       inProgress: true, first: item)
        draw(DhikrWidgetView(content: .dhikr(dhikr), look: look, family: .systemSmall), small, look, "light-dhikr-small")
        draw(DhikrWidgetView(content: .dhikr(dhikr), look: look, family: .systemMedium), medium, look, "light-dhikr-medium")
        draw(WirdWidgetView(content: .wird(wird), look: look, family: .systemMedium), medium, look, "light-wird-medium")
    }

    /// The two pictures of the Support page (a wird, the widgets) with their texts, as on a 6.3"
    /// iPhone (362 pt wide), and once on a wide screen (iPhone Duo unfolded).
    @MainActor
    func testDrawSupportPictures() throws {
        let theme = ThemeRegistry.defaultTheme.palette
        let sage = try XCTUnwrap(ThemeRegistry.theme("theme9")).palette
        drawShowcase(SupporterShowcase(palette: theme, pattern: false, language: .arabic, isSupporter: false),
                     width: 362, rightToLeft: true, "ar")
        drawShowcase(SupporterShowcase(palette: theme, pattern: false, language: .english, isSupporter: true),
                     width: 362, rightToLeft: false, "en-supporter")
        drawShowcase(SupporterShowcase(palette: sage, pattern: true, language: .english, isSupporter: true),
                     width: 362, rightToLeft: false, "light-pattern")
        drawShowcase(SupporterShowcase(palette: theme, pattern: false, language: .arabic, isSupporter: false),
                     width: 780, rightToLeft: true, "ar-wide")
    }

    @MainActor
    private func drawShowcase(_ showcase: SupporterShowcase, width: CGFloat, rightToLeft: Bool, _ name: String) {
        let page = showcase
            .frame(width: width)
            .foregroundStyle(.white)
            .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
            .padding(20)
            .background(Color(argb: SettingsStyle.background))
        let renderer = ImageRenderer(content: page)
        renderer.scale = 3
        guard let image = renderer.uiImage else {
            XCTFail("Could not draw \(name)")
            return
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "support-pictures-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func snapshot(language: String, theme: ThemePalette) -> WidgetSnapshot {
        WidgetSnapshot(day: "2026-12-08", isSupporter: true, language: language,
                       colors: .init(background: theme.counterBackground, text: theme.counterText, ring: theme.ring),
                       adhkar: [], wirds: [])
    }

    /// One widget in its frame: the theme's background and rounded corners on the Home Screen
    /// (16 pt margins, like iOS), white on a dark wallpaper for the Lock Screen.
    @MainActor
    private func draw(_ widget: some View, _ size: CGSize, _ look: WidgetLook, _ name: String, lockScreen: Bool = false) {
        let framed = widget
            .padding(lockScreen ? 0 : 16)
            .frame(width: size.width, height: size.height)
            .background(lockScreen ? Color.clear : look.background)
            .clipShape(RoundedRectangle(cornerRadius: lockScreen ? 0 : 23, style: .continuous))
            .foregroundStyle(lockScreen ? Color.white : look.text)
            .environment(\.colorScheme, lockScreen ? .dark : .light)
            .padding(14)
            .background(lockScreen ? Color(red: 0.16, green: 0.2, blue: 0.3) : Color(white: 0.9))
        let renderer = ImageRenderer(content: framed)
        renderer.scale = 3
        guard let image = renderer.uiImage else {
            XCTFail("Could not draw \(name)")
            return
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "widget-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private static let arabicZikr = "أصبحنا وأصبح الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير"
    private static let englishZikr = "We have entered the morning and the dominion belongs to Allah. Praise be to Allah, none has the right to be worshipped but Allah alone."
}
