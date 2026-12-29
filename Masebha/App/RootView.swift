import SwiftUI

/// Shows the language choice on the very first launch, then the main tabs.
/// Applies the language direction (right-to-left in Arabic) and the font to every screen.
struct RootView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let settings = environment.settings
        Group {
            if settings.languageChosen {
                MainTabView()
            } else {
                LanguagePickerView()
            }
        }
        // Rebuilds every screen when iOS's own parts must change direction (see matchUIKitDirection).
        .id(environment.forcesLeftToRight)
        .appLanguageAndFont(environment)
        .onAppear {
            environment.countLaunchOnce()
            // Not before the first choice: the language picker keeps iOS's own direction.
            if settings.languageChosen { environment.applyLayoutDirection() }
        }
        .task {
            await environment.refreshReminder()
            await environment.refreshWirdReminders()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await environment.refreshReminder()
                    await environment.refreshWirdReminders()
                }
            }
        }
        .onChange(of: environment.entitlements.isSupporter) {
            // Wird reminders are a supporter feature: removed from iOS when support ends, back with it.
            Task { await environment.refreshWirdReminders() }
            WidgetBridge.update(environment)   // the widgets unlock or lock with support
        }
        .onChange(of: scenePhase) { _, phase in
            // Leaving the app: the widgets show what was just counted, in the current theme and language.
            if phase == .background {
                WidgetBridge.update(environment)
                environment.haptics.stop()
            }
        }
        .onOpenURL { AppRouting.shared.open($0) }   // a widget was tapped
    }
}

extension View {
    /// Language direction (right-to-left in Arabic), locale and font of the app. Applied at the
    /// root and again on every sheet, because sheets do not always inherit them.
    func appLanguageAndFont(_ environment: AppEnvironment) -> some View {
        let language = environment.settings.language
        return self
            .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
            .environment(\.locale, language.locale)
            .environment(\.appFontFamily, environment.fontFamily)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Shown only if the database could not be opened. The app never starts with empty data instead.
/// `retry` runs each time this screen comes up: the data may only have been locked.
struct StartupErrorView: View {
    let error: Error
    let retry: () -> Void
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.orange)
            Text("تعذّر فتح بيانات التطبيق\nCouldn't open the app data")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            Text("أعد تشغيل الهاتف ثم افتح التطبيق مرة أخرى. إذا استمرت المشكلة راسلنا على support@tanfaa.com\n\nRestart your phone and open the app again. If it keeps happening, write to support@tanfaa.com")
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Text(String(describing: error))
                .font(.caption2.monospaced())
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .onAppear(perform: retry)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { retry() }
        }
    }
}
