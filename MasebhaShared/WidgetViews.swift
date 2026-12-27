import SwiftUI
import WidgetKit
import AppIntents

// The widgets' views. Shared by the widget extension, which shows them, and the app, whose unit
// tests draw every size into pictures to check the design (WidgetDesignTests).

/// How the widgets look: the app's language and the counter colors of its theme, as the app last
/// wrote them (the default theme and the phone's language before that).
nonisolated struct WidgetLook: Sendable {
    let language: String
    let background: Color
    let text: Color
    let ring: Color

    init(_ snapshot: WidgetSnapshot?) {
        language = snapshot?.language ?? (Locale.preferredLanguages.first?.hasPrefix("ar") == true ? "ar" : "en")
        let colors = snapshot?.colors ?? WidgetSnapshot.Colors(background: 0xFF20_2020, text: 0xFFFF_FFFF, ring: 0xFF00_9736)
        background = Color(argb: colors.background)
        text = Color(argb: colors.text)
        ring = Color(argb: colors.ring)
    }

    var isRightToLeft: Bool { language == "ar" }

    /// The text for `key` in the app's language (not the phone's).
    func tr(_ key: String) -> String {
        guard let path = Bundle.main.path(forResource: language, ofType: "lproj"),
              let bundle = Bundle(path: path) else {
            return Bundle.main.localizedString(forKey: key, value: key, table: nil)
        }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}

/// What a dhikr widget shows.
nonisolated enum DhikrWidgetContent: Sendable {
    case dhikr(WidgetSnapshot.Dhikr)
    /// Not a supporter.
    case locked
    /// Nothing to show yet.
    case empty
    /// After an update: the app has to be opened once before the widget can count.
    case openApp
}

/// What a wird widget shows.
nonisolated enum WirdWidgetContent: Sendable {
    case wird(WidgetSnapshot.Wird)
    case locked
    case empty
    case openApp
}

extension WidgetFamily {
    var isAccessory: Bool {
        switch self {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: true
        default: false
        }
    }
}

extension View {
    /// The app's language direction, and the theme's background on the Home Screen (the Lock
    /// Screen draws its own).
    func widgetChrome(_ look: WidgetLook, family: WidgetFamily) -> some View {
        environment(\.layoutDirection, look.isRightToLeft ? .rightToLeft : .leftToRight)
            .containerBackground(family.isAccessory ? Color.clear : look.background, for: .widget)
    }
}

// MARK: - Dhikr widget

struct DhikrWidgetView: View {
    let content: DhikrWidgetContent
    let look: WidgetLook
    let family: WidgetFamily

    var body: some View {
        view.widgetChrome(look, family: family)
    }

    @ViewBuilder private var view: some View {
        switch content {
        case .dhikr(let dhikr):
            switch family {
            case .systemMedium: DhikrMediumView(dhikr: dhikr, look: look)
            case .accessoryCircular: DhikrCircularView(dhikr: dhikr)
            case .accessoryRectangular: DhikrRectangularView(dhikr: dhikr, look: look)
            case .accessoryInline: DhikrInlineView(dhikr: dhikr)
            default: DhikrSmallView(dhikr: dhikr, look: look)
            }
        case .locked:
            LockedView(look: look, family: family)
        case .empty:
            EmptyStateView(look: look, message: look.tr("widget.empty.adhkar"), family: family)
        case .openApp:
            EmptyStateView(look: look, message: look.tr("widget.open_app"), family: family)
        }
    }
}

/// The name, and a ring to tap: today's count in the middle, the ring fills with the loop.
struct DhikrSmallView: View {
    let dhikr: WidgetSnapshot.Dhikr
    let look: WidgetLook

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(dhikr.name)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(look.text.opacity(0.9))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(intent: CountDhikrIntent(dhikrID: dhikr.id)) {
                CountRing(progress: dhikr.loopProgress, number: NumberText.grouped(dhikr.today),
                          caption: look.tr("widget.today"), look: look, lineWidth: 8, numberSize: 30)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("widget.count")
        }
        .widgetURL(WidgetLinks.dhikr(dhikr.id))
    }
}

/// The ring to tap, the name, the loops and the total, and an undo button.
struct DhikrMediumView: View {
    let dhikr: WidgetSnapshot.Dhikr
    let look: WidgetLook

    var body: some View {
        HStack(spacing: 18) {
            Button(intent: CountDhikrIntent(dhikrID: dhikr.id)) {
                CountRing(progress: dhikr.loopProgress, number: NumberText.grouped(dhikr.today),
                          caption: look.tr("widget.today"), look: look, lineWidth: 10, numberSize: 34)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 0) {
                Text(dhikr.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(look.text)
                    .lineLimit(3)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                HStack(alignment: .bottom, spacing: 18) {
                    stat(look.tr("widget.loops"), NumberText.grouped(dhikr.today / max(1, dhikr.loopSize)))
                    stat(look.tr("widget.total"), NumberText.grouped(dhikr.total))
                    Spacer(minLength: 0)
                    Button(intent: CountDhikrIntent(dhikrID: dhikr.id, delta: -1)) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(look.text)
                            .frame(width: 34, height: 34)
                            .background(look.text.opacity(0.1), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(dhikr.today == 0)
                    .opacity(dhikr.today > 0 ? 1 : 0.35)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .widgetURL(WidgetLinks.dhikr(dhikr.id))
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(look.text.opacity(0.55))
                .lineLimit(1)
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(look.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
    }
}

/// Lock Screen, round: a tap counts.
struct DhikrCircularView: View {
    let dhikr: WidgetSnapshot.Dhikr

    var body: some View {
        Button(intent: CountDhikrIntent(dhikrID: dhikr.id)) {
            Gauge(value: dhikr.loopProgress) {
                EmptyView()
            } currentValueLabel: {
                Text(NumberText.grouped(dhikr.today))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.4)
                    .contentTransition(.numericText())
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
        }
        .buttonStyle(.plain)
        .widgetURL(WidgetLinks.dhikr(dhikr.id))
    }
}

/// Lock Screen, rectangular: the name, today's count and the loop; a tap counts.
struct DhikrRectangularView: View {
    let dhikr: WidgetSnapshot.Dhikr
    let look: WidgetLook

    var body: some View {
        Button(intent: CountDhikrIntent(dhikrID: dhikr.id)) {
            VStack(alignment: .leading, spacing: 1) {
                Text(dhikr.name)
                    .font(.headline)
                    .lineLimit(1)
                    .widgetAccentable()
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(NumberText.grouped(dhikr.today))
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .contentTransition(.numericText())
                    Text(look.tr("widget.today"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Gauge(value: dhikr.loopProgress) {
                    EmptyView()
                }
                .gaugeStyle(.accessoryLinearCapacity)
                .widgetAccentable()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .widgetURL(WidgetLinks.dhikr(dhikr.id))
    }
}

/// Lock Screen, one line above the clock.
struct DhikrInlineView: View {
    let dhikr: WidgetSnapshot.Dhikr

    var body: some View {
        Text(verbatim: "\(dhikr.name) · \(NumberText.grouped(dhikr.today))")
            .widgetURL(WidgetLinks.dhikr(dhikr.id))
    }
}

// MARK: - Wird widget

struct WirdWidgetView: View {
    let content: WirdWidgetContent
    let look: WidgetLook
    let family: WidgetFamily

    var body: some View {
        view.widgetChrome(look, family: family)
    }

    @ViewBuilder private var view: some View {
        switch content {
        case .wird(let wird):
            WirdCardView(wird: wird, look: look, large: family == .systemLarge)
        case .locked:
            LockedView(look: look, family: family)
        case .empty:
            EmptyStateView(look: look, message: look.tr("widget.empty.wird"), family: family)
        case .openApp:
            EmptyStateView(look: look, message: look.tr("widget.open_app"), family: family)
        }
    }
}

/// The zikr to say now and its count, under the wird's name and progress. A tap on the zikr
/// counts it; a tap on the title opens the wird.
struct WirdCardView: View {
    let wird: WidgetSnapshot.Wird
    let look: WidgetLook
    let large: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: large ? 14 : 10) {
            header
            if let item = wird.current {
                counter(item)
            } else {
                done
            }
        }
        .widgetURL(WidgetLinks.wird(wird.id))
    }

    /// The wird's name, its finished azkar and a progress bar.
    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(wird.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(verbatim: "\(wird.finished)/\(wird.itemCount)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .environment(\.layoutDirection, .leftToRight)
            }
            .foregroundStyle(look.text.opacity(0.7))
            ProgressBar(fraction: Double(wird.finished) / Double(max(1, wird.itemCount)), look: look)
        }
    }

    @ViewBuilder
    private func counter(_ item: WidgetSnapshot.Item) -> some View {
        Button(intent: CountWirdIntent(wirdID: wird.id)) {
            if large {
                VStack(alignment: .leading, spacing: 10) {
                    zikrText(item)
                    HStack(alignment: .center) {
                        Label(look.tr("widget.wird.tap_hint"), systemImage: "hand.tap")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(look.text.opacity(0.5))
                        Spacer(minLength: 8)
                        ring(item, lineWidth: 7, numberSize: 24)
                            .frame(width: 80, height: 80)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 14) {
                    zikrText(item)
                    ring(item, lineWidth: 6, numberSize: 19)
                        .frame(width: 66, height: 66)
                }
            }
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
    }

    private func zikrText(_ item: WidgetSnapshot.Item) -> some View {
        Text(item.body)
            .font(.system(size: large ? 19 : 15, weight: .medium))
            .lineSpacing(large ? 5 : 2)
            .foregroundStyle(look.text)
            .multilineTextAlignment(.leading)
            .lineLimit(large ? 10 : 4)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .id(item.index)
            .transition(.opacity)
    }

    private func ring(_ item: WidgetSnapshot.Item, lineWidth: CGFloat, numberSize: CGFloat) -> some View {
        CountRing(progress: Double(item.count) / Double(max(1, item.target)), number: NumberText.grouped(item.count),
                  caption: "/" + NumberText.grouped(item.target), look: look, lineWidth: lineWidth, numberSize: numberSize)
    }

    /// The wird is done for today.
    private var done: some View {
        VStack(spacing: 6) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: large ? 40 : 28))
                .foregroundStyle(look.ring)
                .widgetAccentable()
            Text(look.tr("widget.wird.done"))
                .font(.system(size: large ? 18 : 15, weight: .semibold))
                .foregroundStyle(look.text)
            Text(look.tr("widget.wird.done_message"))
                .font(.system(size: 12))
                .foregroundStyle(look.text.opacity(0.6))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Parts

/// A ring that fills with `progress`, a number in the middle and an optional caption under it.
/// Like the counter screen's ring: it starts at the top and fills clockwise, in Arabic too.
struct CountRing: View {
    let progress: Double
    let number: String
    var caption: String?
    let look: WidgetLook
    var lineWidth: CGFloat = 8
    var numberSize: CGFloat = 30

    var body: some View {
        ZStack {
            Circle()
                .stroke(look.text.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(look.ring, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            VStack(spacing: 0) {
                Text(number)
                    .font(.system(size: numberSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .contentTransition(.numericText())
                if let caption {
                    Text(caption)
                        .font(.system(size: max(10, numberSize * 0.36), weight: .medium, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .opacity(0.6)
                }
            }
            .foregroundStyle(look.text)
            .padding(lineWidth + 6)
        }
        .padding(lineWidth / 2)
        .aspectRatio(1, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// A thin bar that fills with `fraction` (from the right in Arabic).
struct ProgressBar: View {
    let fraction: Double
    let look: WidgetLook

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(look.text.opacity(0.12))
                Capsule()
                    .fill(look.ring)
                    .frame(width: proxy.size.width * min(1, max(0, fraction)))
                    .widgetAccentable()
            }
        }
        .frame(height: 4)
    }
}

/// Widgets are a supporter feature: everyone else sees what they unlock, and a tap opens the
/// support page.
struct LockedView: View {
    let look: WidgetLook
    let family: WidgetFamily

    var body: some View {
        content.widgetURL(WidgetLinks.support)
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline:
            Label(look.tr("widget.locked.title"), systemImage: "lock.fill")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "lock.fill").font(.system(size: 20, weight: .semibold))
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(look.tr("widget.locked.title"), systemImage: "lock.fill")
                    .font(.headline)
                    .widgetAccentable()
                Text(look.tr("widget.locked.short"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(look.ring)
                    .widgetAccentable()
                Text(look.tr("widget.locked.title"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(look.text)
                Text(look.tr("widget.locked.message"))
                    .font(.system(size: 12))
                    .foregroundStyle(look.text.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Nothing to show yet (the app has not run since the update, or the list is empty): a tap
/// opens the app.
struct EmptyStateView: View {
    let look: WidgetLook
    let message: String
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(look.tr("app.name"))
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "circle.dotted").font(.system(size: 20, weight: .semibold))
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(look.tr("app.name")).font(.headline).widgetAccentable()
                Text(message).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(spacing: 6) {
                Image(systemName: "circle.dotted")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(look.ring)
                    .widgetAccentable()
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(look.text.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
