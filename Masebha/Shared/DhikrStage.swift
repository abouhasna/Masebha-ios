import SwiftUI
import UIKit

/// The middle of the counter and wird screens: the dhikr text on top, a statistics block, and
/// the progress ring, sized by `CounterLayout` (the text has priority).
///
/// Fonts have fixed sizes (the "Font size" setting controls them, like Android), so the layout
/// can be computed exactly. Taps are handled by the screen around it; a swipe on the text only
/// scrolls it.
struct DhikrStage<Stats: View, Ring: View>: View {
    let text: String
    let fontSize: CGFloat
    let textColor: ARGB
    /// Exact height of `stats`, from font metrics.
    let statsHeight: CGFloat
    let stats: Stats
    let ring: Ring
    @Environment(\.appFontFamily) private var family
    @Environment(\.horizontalSizeClass) private var sizeClass

    init(text: String, fontSize: CGFloat, textColor: ARGB, statsHeight: CGFloat,
         @ViewBuilder stats: () -> Stats, @ViewBuilder ring: () -> Ring) {
        self.text = text
        self.fontSize = fontSize
        self.textColor = textColor
        self.statsHeight = statsHeight
        self.stats = stats()
        self.ring = ring()
    }

    var body: some View {
        GeometryReader { geometry in
            // iPhone Duo unfolded: a wide screen ("regular" width) that is wider than tall. A normal
            // iPhone (portrait only, "compact" width) always takes the usual layout below.
            if sizeClass == .regular && geometry.size.width > geometry.size.height {
                wide(geometry.size)
            } else {
            let textWidth = geometry.size.width - 32
            let layout = CounterLayout.layout(
                availableHeight: geometry.size.height, width: geometry.size.width, statsHeight: statsHeight,
                sizes: CounterLayout.candidateSizes(from: fontSize)) { size in
                    let font = uiFont(size)
                    return .init(fontSize: size, height: TextMeasure.height(text, font: font, width: textWidth) + 4,
                                 lineHeight: font.lineHeight)
                }
            VStack(spacing: 0) {
                ScrollView(.vertical) {
                    Text(text)
                        .font(.custom(family.postScriptName(.light), fixedSize: layout.fontSize))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(Color(argb: textColor))
                        .accessibilityIdentifier("counter.dhikrText")
                }
                .frame(height: layout.textHeight)
                .scrollBounceBehavior(.basedOnSize)
                .padding(.horizontal, 16)
                .padding(.top, CounterLayout.textTopPadding)
                // A container with its own id: the text inside keeps "counter.dhikrText".
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("counter.textWindow")
                stats
                    .frame(height: statsHeight, alignment: .top)
                Spacer(minLength: CounterLayout.ringVerticalPadding)
                ring
                    .frame(width: layout.ringDiameter, height: layout.ringDiameter)
                Spacer(minLength: CounterLayout.ringVerticalPadding)
            }
            }
        }
    }

    /// iPhone Duo unfolded: the text and the statistics on the reading side (the right in Arabic), a big
    /// ring on the other. The whole area still counts taps (the screen around it handles them).
    private func wide(_ size: CGSize) -> some View {
        let layout = CounterLayout.wideLayout(
            width: size.width, height: size.height, statsHeight: statsHeight,
            sizes: CounterLayout.candidateSizes(from: fontSize)) { fontSize, width in
                TextMeasure.height(text, font: uiFont(fontSize), width: width) + 4
            }
        return HStack(spacing: CounterLayout.widePadding) {
            VStack(spacing: 0) {
                ScrollView(.vertical) {
                    Text(text)
                        .font(.custom(family.postScriptName(.light), fixedSize: layout.fontSize))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(Color(argb: textColor))
                        .accessibilityIdentifier("counter.dhikrText")
                }
                .frame(height: layout.textHeight)
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("counter.textWindow")
                stats
                    .frame(height: statsHeight, alignment: .top)
            }
            .frame(width: layout.textWidth)
            ring
                .frame(width: layout.ringDiameter, height: layout.ringDiameter)
                .environment(\.ringNumberScale, CounterLayout.numberScale(ringDiameter: layout.ringDiameter))
        }
        .padding(CounterLayout.widePadding)
        .frame(width: size.width, height: size.height)
    }

    private func uiFont(_ size: CGFloat) -> UIFont {
        UIFont(name: family.postScriptName(.light), size: size) ?? .systemFont(ofSize: size)
    }
}

/// The circular progress with a number in the middle (and an optional small detail under it).
struct ProgressRing: View {
    /// 0…1
    let progress: Double
    let number: String
    var detail: String?
    let palette: ThemePalette
    let numberSize: CGFloat
    @Environment(\.appFontFamily) private var family
    /// 1 everywhere, except the big ring of a wide screen (iPhone Duo unfolded).
    @Environment(\.ringNumberScale) private var numberScale

    private static let lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(argb: palette.ringTrack), lineWidth: Self.lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(Color(argb: palette.ring), style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .butt))
                .rotationEffect(.degrees(-90))   // starts at the top, fills clockwise
                .animation(progress == 0 ? nil : .easeOut(duration: 0.12), value: progress)
            // The center circle reaches the ring's inner edge (no gap; the ring is drawn on the
            // circle's edge, half of its width inside).
            Circle()
                .fill(Color(argb: palette.progressButton))
                .padding(Self.lineWidth / 2 - 0.5)
            VStack(spacing: 0) {
                Text(number)
                    .font(.custom(family.postScriptName(.extraLight), fixedSize: numberSize * numberScale))
                    .lineLimit(1)
                    .minimumScaleFactor(0.3)
                    .accessibilityIdentifier("counter.current")
                if let detail {
                    Text(detail)
                        .font(.custom(family.postScriptName(.regular), fixedSize: max(14, numberSize / 3.2) * numberScale))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .opacity(0.8)
                        .accessibilityIdentifier("counter.target")
                }
            }
            .foregroundStyle(Color(argb: palette.progressText))
            .padding(28)
        }
        // The ring always starts at the top and fills clockwise, in Arabic too (SwiftUI would
        // otherwise mirror the rotation in right-to-left mode).
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Text heights for the layout. Results are remembered, because the screen is redrawn on every tap
/// while the text, font and width stay the same.
enum TextMeasure {
    private struct Key: Hashable {
        let text: String
        let font: String
        let size: CGFloat
        let width: CGFloat
    }

    private static var cache: [Key: CGFloat] = [:]

    static func height(_ text: String, font: UIFont, width: CGFloat) -> CGFloat {
        let key = Key(text: text, font: font.fontName, size: font.pointSize, width: width)
        if let known = cache[key] { return known }
        if cache.count > 400 { cache.removeAll() }
        let rect = (text as NSString).boundingRect(
            with: CGSize(width: max(1, width), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font], context: nil)
        let height = ceil(rect.height)
        cache[key] = height
        return height
    }
}

/// How much bigger the numbers inside a ProgressRing are drawn: 1 everywhere, except the big ring of a
/// wide screen (iPhone Duo unfolded, see `DhikrStage.wide`).
nonisolated private struct RingNumberScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    nonisolated var ringNumberScale: CGFloat {
        get { self[RingNumberScaleKey.self] }
        set { self[RingNumberScaleKey.self] = newValue }
    }
}
