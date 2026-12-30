# CLAUDE.md: Masebha iOS

Native iOS port of the Android tasbih app **Masebha** (store name *Tasbeeh*). Bundle ID `tanfaa.tasbeeh`.

Product decisions and roadmap: [`docs/plan.md`](docs/plan.md). Read it before starting work.

## Non-negotiables

- **Reliability and data integrity come first.** Real users will install this, including paying supporters and people migrating from Android. No shortcuts in persistence, lifecycle, notifications, or purchases.
- **The owner does not read Swift.** They validate by testing.
  - Explain decisions briefly, in Android terms.
  - After each leap, give exact manual test steps, including edge cases.
- **Keep it simple.** The owner hates overcomplexity. Prefer the simplest robust solution and avoid new dependencies.
- **Never modify the Android project** at `C:\Users\abouh\OneDrive\Desktop\Masebha`. It is the read-only reference: its `AGENTS.md` and its `docs/` (`architecture.md`, `data-model.md`, `known-issues.md`, `features/01–13`).
- **Never remove a supporter by mistake.** Support ends only on a definite, verified answer from Apple (a refund, or a subscription that ended more than 3 days ago). Offline, errors and unverified data keep the saved record. All of it lives in `SupporterRules` (pure, unit-tested) and `SupportStore`.
- **If an Android feature does not map cleanly to iOS, stop and discuss it with the owner.** That covers platform limits, Apple policy, fragile imitations, and cases with a better native option. Never silently drop or compromise a feature.
- **A green build is not proof.**
  - Unit-test business logic, persistence, and purchases.
  - Run CI after every significant change.
  - Look at the UI-test screenshots.

## Build and test (there is no Mac)

Development happens on Windows, and nothing compiles locally. Every build runs on GitHub Actions: [`.github/workflows/ios.yml`](.github/workflows/ios.yml), on GitHub's `xcode-27` image with the newest stable Xcode 27 (iOS 27 SDK, required by the App Store from April 2027; 27.1+ also builds for iPhone Duo).

- `project.yml` (XcodeGen, pinned to 2.46.0) defines the project. The `.xcodeproj` is generated on CI. Never commit it or edit it.
- **Each push to `main`** (about 15 minutes; the owner tests on a real iPhone):
  1. generates the project;
  2. runs the unit tests in the Simulator;
  3. builds an unsigned `Masebha-dev.ipa` with bundle ID `tanfaa.tasbeeh.dev` (with `DEV_BUILD`: the Settings switch to try supporter features, since purchases cannot work in a sideloaded build).
- **On demand** (`gh workflow run ios.yml -f ui_tests=true`, about 25 minutes): the UI tests and their screenshots, and the filmed `WalkthroughVideoTests` (`walkthrough.mp4`), in 4 parts that run at the same time (artifacts `ui-results-<part>`). Use it after UI changes that the owner cannot easily check on the phone.
  - **The UI tests start only when the Mac is calm** (`scripts/ci/settle-simulator.sh`). Started while the Simulator was still booting (load above 500 on 3 cores), the first tests failed with "Timed out while evaluating UI query", and iOS refused reminders right after "Allow" ("Source is not authorized"). With the wait, all of them pass (2026-12-27). If a test fails, run it on the last released code before blaming the Mac.
- **Widget speed test, on demand** (`gh workflow run ios.yml -f widget_test=true`): `WidgetHomeScreenTests` puts the real widget on the Simulator's Home Screen, taps it and measures each tap. Run it after any change to the widgets' buttons.
- **Older iPhones, on demand** (`gh workflow run ios.yml -f older_ios=true`): the unit, UI and widget tests on iOS 18.6 (iPhone SE, the smallest screen) and iOS 26.5, artifacts `ios-<version>-<part>`. Xcode 27's Macs only have iOS 27, so these are built with Xcode 26 on GitHub's older images (`scripts/ci/older-ios.sh`). Run it before a release with screen or widget changes.
- **iPhone Duo screenshots, on demand** (`gh workflow run ios.yml -f duo_screenshots=true`): the screenshot tour (`VisualTourTests`) on the Duo simulator three times: folded (outer screen, 1398 × 2034), unfolded upright and unfolded sideways (inner screen). Artifact `duo-screenshots` (`folded/`, `unfolded/`, `unfolded-sideways/`).
  - Xcode has no official way to fold the simulator: `scripts/ci/duo-screenshots.sh` uses `scripts/ci/duo-hinge.m` (open source, MIT, private Apple SPI) from the CI Mac. CI only, never in the app.
- **App Store screenshots, on demand** (`gh workflow run ios.yml -f store_screenshots=true`): `StoreScreenshotsTests` (7 screens, Arabic and English, status bar 9:41) on the 6.9" Pro Max and on the Duo folded and unfolded. Artifact `store-screenshots` (`iphone/`, `duo-folded/`, `duo-unfolded/`). App Store sizes: 6.3" 1206 × 2622 (required), 6.9" 1320 × 2868, Duo outer 1398 × 2034, Duo inner 2853 × 2007 (the inner capture is rotated and 1 px short: rotate and resize). Kept in `app-store-screenshots/` (gitignored). Listing texts: [`docs/store-listing.md`](docs/store-listing.md).
- **Inspecting a run.** `gh` lives at `C:\Program Files\GitHub CLI\gh.exe` if it is not on PATH.
  - `gh run list`, `gh run watch <id>`
  - `gh run view <id> --log-failed`
  - `gh run download <id> -n test-results` (screenshots + summary)
  - `gh run download <id> -n walkthrough-video`
  - `gh run download <id> -n Masebha-dev-ipa`
- **TestFlight** ([`.github/workflows/testflight.yml`](.github/workflows/testflight.yml)): after "iOS CI" passes on a push to `main`, the App Store build (`tanfaa.tasbeeh`, no `DEV_BUILD`) is archived and uploaded. Build number = the workflow's run number. Signing is created by Xcode through the App Store Connect API key; the secrets are `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `APPLE_TEAM_ID`. App Store Connect app id: 6840732263 (`tanfaa.tasbeeh`, created 2026-11-29; the old nafii.masebha record 6837946006 is abandoned).
- **Installing on the owner's iPhone.** TestFlight (the owner's main way). The sideloaded `Masebha-dev.ipa` (Sideloadly, 7 days) stays available for the supporter test switch.
- **CI minutes.** The repo is **public** (owner's request, for free CI minutes: GitHub's standard runners, `xcode-27` included, cost nothing for public repos). It had been private again for a while in December 2026: the minutes ran out and GitHub refused to start builds, so it was made public again on 2026-12-27. Still use `[skip ci]` for docs-only commits. Never commit secrets: anyone can read the repo and its history (checked clean on 2026-12-27).
- Write Swift carefully. Compiler errors only show up in CI logs, and each round costs about 10 minutes.

## Architecture

```
SwiftUI Views                 screens (≈ Activity + layout)
@Observable models            screen state and logic (≈ ViewModel)
Stores                        all SQL (≈ CounterStore / WirdStore)
AppDatabase (GRDB)            SQLite with versioned migrations
Services                      Purchases (StoreKit 2), Reminders, Settings (UserDefaults), Backup, Remote
Pure logic                    counter math, wird day rules, backup codec; no UI, no DB, fully unit-tested
```

- The app entry point (`MasebhaApp`) creates the services once (`AppStartup.shared`) and passes them down. There is no DI framework.
- **Widgets** (`MasebhaWidgets`, an app extension; supporters only): they draw `WidgetSnapshot`, a small file in the App Group (`group.<bundle id>`) that the app writes (`WidgetBridge`). Widget buttons are plain `AppIntent`s that iOS runs in the widget extension, where `WidgetActions` counts in the shared database with the same stores. Never `LiveActivityIntent`: it starts the whole app for each tap (seconds; the owner refused it). `MasebhaShared/` is compiled into both targets (snapshot, intents, views). Bundle ids come from `BUNDLE_ID_BASE` (the dev build overrides it).
- **The database file is in the App Group folder** (`DatabaseFiles`, moved there once from the app's own folder, tested on real files). The widgets open it only for a tap and never change its tables.
- **Persist on every change, never "on exit".** iOS can kill a suspended app without any callback.

## Conventions

- **Concurrency.** Swift 6 with default actor isolation `MainActor`: everything runs on the main thread unless it is marked `nonisolated`.
  - Data and pure-logic types are `nonisolated`: `AppDatabase`, `DhikrStore`, records, `CounterState`, formatters.
  - Avoid callback-based Apple APIs that call back on another thread (they can crash under Swift 6). Prefer `async` APIs.
- **Data layer.** All SQL lives in the stores.
  - Multi-row changes run in one transaction.
  - Counts change by delta (`total = total + N`), never by writing a value held by a screen.
  - Screens save first, then show the stored values.
  - New schema means a new numbered migration ("v2"…); never edit an existing one.
- **Strings.**
  - String Catalogs (`Localizable.xcstrings`), with Arabic as the source language.
  - Semantic keys (`feature.thing`), each with both `ar` and `en` values. Read them with `tr("key")`, which follows the in-app language.
  - Never hard-code UI text.
  - `scripts/ci/check_strings.py` (also run on CI) fails on a missing key or translation.
- **UI tests.** They drive the real app through debug-only environment hooks (`UITestHooks` in `AppStartup.swift`): `UITEST_RESET`, `UITEST_LANGUAGE`, `UITEST_SUPPORTER`, `UITEST_SKIP_COACH`, `UITEST_DISABLE_ANIMATIONS`, `UITEST_DEMO_DATA`, `UITEST_SKIP_POPUPS` (set by default in the test helpers), `UITEST_ANNOUNCEMENT` (a sample announcement), `UITEST_GOAL_TIP` (the tip about goal mode, hidden in tests otherwise).
- **Purchases are tested without an Apple account**: `StoreKit/Supporter.storekit` is the local test store, used by `SKTestSession` in the unit and UI tests and by the Simulator.
  - Give tested elements an `accessibilityIdentifier`.
  - Save screenshots as `XCTAttachment`s and look at them after each run.
- **Digits** are ASCII everywhere, except the Hijri date in Arabic, which uses Arabic-Indic digits (as on Android).
- **Display scope:** light mode forced, portrait only, iPhone only, iOS 18+ (owner, 2026-12-30: on iOS 17 Arabic lists came out mirrored and the app froze once; every iPhone with iOS 17 can have iOS 18).
  - iPhone Duo: its inner screen ignores "portrait only" for apps built with Xcode 27.1+. Owner's decision (2026-11-29, replaces "it only has to work"): a great foldable experience, shipped before launch, and **nothing changes for normal iPhones**.
    - Same screens as the iPhone, using the full space (owner, 2026-11-29: no two columns, they shrink the tap area; no extra buttons). On the inner screen the counter and wird session get a bigger ring and numbers. Wide-only sizes apply only when `horizontalSizeClass == .regular` (the Duo's inner screen; a normal iPhone in portrait is always compact); the iPhone values stay exactly as they are.
    - Folding or unfolding mid-count must keep the open dhikr and the visit's numbers.
    - Never use screen sizes, orientation or device type for layout (Apple's Duo rule).
    - Proof for normal iPhones after every Duo change: all iPhone UI tests green and the iPhone screenshots unchanged.
- **Never commit secrets**: the repo is public. That means certificates, provisioning profiles, `.p8` keys, and `.env` files.
