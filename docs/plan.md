# Plan: decisions and roadmap

Agreed with the owner on 2026-11-11. The reference for Android behavior is the Android repo's `docs/`.

## Technology

| Need | Choice |
|---|---|
| UI | Swift 6 + SwiftUI, iOS 17+, iPhone only |
| Database | GRDB (SQLite) with versioned migrations |
| Settings | UserDefaults, behind one typed wrapper that lists every key and default in one place |
| Purchases | StoreKit 2 |
| Reminder | UserNotifications (a repeating calendar trigger) |
| Firestore | Plain HTTPS against the Firestore REST API (no Firebase SDK) |
| Project | XcodeGen (`project.yml`) |
| Tests | Swift Testing (unit), StoreKitTest (purchases), XCUITest (UI, with screenshots) |
| CI | GitHub Actions, `xcode-27` image (Xcode 27, iOS 27 SDK) |

## Android → iOS decisions

| Area | Decision |
|---|---|
| Floating counter | **Not implemented on iOS.** iOS forbids drawing over other apps |
| Auto-timer | Runs only while the app is on screen; the screen is kept awake. Locking the phone or leaving the app **pauses** it; counts are already saved and ▶ resumes. A Dynamic Island display may come later (display only: iOS cannot tick or vibrate in the background) |
| Language | Chosen **in the app**: an unskippable picker on first launch, plus a Settings row. Native RTL or LTR follows the chosen language. Never rely on the iOS Settings per-app language |
| Navigation | Bottom tab bar instead of the drawer. Keep the floating **+** button. **Long-press on a card reorders**; card actions stay in the ⋮ menu |
| Supporter | Two products: one monthly subscription and one one-time purchase. Supporter status is yes/no, with no levels. Android supporters must support again on iOS (separate stores, no accounts) |
| Backup import | Format `format: 1`, compatible with Android in both directions. Wird data is **always** imported and stays locked until the user is a supporter (Android drops it) |
| Rating | Apple's system review prompt replaces the custom launch-7 popup. The menu's "Rate" item opens the App Store review page |
| Remote content | The welcome popup is **static, built into the app**. There is no "other apps" image. The share text uses the iOS store link. The announcement popup comes from an **iOS-only** Firestore document with the same structure as Android's |
| Suggestions and contact | **No in-app suggestion form** (owner's decision, 2026-11-17). More → "Suggest an idea" opens the website's suggestions page (`/suggestions/`, in the app's language), where people write ideas and vote. More → "Contact us" opens an email to support@tanfaa.com (the address itself is not shown). The app itself sends no data |
| Privacy policy | Written with the purchases work (required by Apple) |
| Sounds | Redesign the tap sound to feel native and premium. Sounds respect the Silent switch |
| Vibration | Core Haptics, keeping the same duration settings so backups stay compatible |
| Design | Small native tweaks are allowed where the Android design would feel cheap on iPhone. Keep the app identity and colors |
| Colors | Use the system color picker. Losing supporter status never overwrites saved colors (fixes Android D5). Exception (owner, 2026-12-09): a former supporter who saves new colors in Advanced colors while the supporter theme is locked starts from the default theme they see, and the supporter theme is dropped then (`AppSettings.saveColors`); otherwise the locked theme hid the saved colors |
| Orientation | Portrait only for now. Android allows rotation |

## Data model improvements over Android

- Versioned migrations from day one.
- Foreign keys with cascade, so no orphan stats rows.
- Counts are saved as increments (`total = total + 1`), never as absolute totals (fixes D2).
- The first-run seed runs in one transaction (fixes R5).
- One date format everywhere.
- Supporter status comes only from StoreKit, never from a backup (S1 cannot happen).
- Remote content is validated, so a bad remote image cannot crash the app (R1).

## Roadmap (leaps)

Every leap ends with a CI build, automated tests, the owner's manual test checklist, and the owner's acceptance.

| Leap | Scope |
|---|---|
| **0: Pipeline** | Project skeleton, CI (build, tests, screenshots, unsigned IPA), sideload to the owner's iPhone |
| **1: Core app (free features)** | Database, the Azkar list (add, edit, delete, reorder, reset, seeds), counter (taps, loops, undo, resets, resume loop, daily stats, prev/next, sounds, haptics, power mode, coach mark), auto-timer and timer dialog, settings, themes and custom colors, fonts and font size (paid items behind a debug switch), language and RTL, Hijri date, daily reminder |
| **2: Supporter and data** | Purchases, the Support screen, the premium screen, feature gating, privacy policy, Wird, backup and restore (Android-compatible), TestFlight (needs the $99 account), and the Leap 1 review follow-ups below |
| **3: Online and release** | iOS announcement popup (Firestore REST), static welcome popup, promos, rating and sharing, the App Store listing, a full regression pass, and submission. (Suggestions are a website link, done in Leap 2.) |

## Leap 2: follow-ups from the Leap 1 review (owner's requests)

### 1. Long dhikr: one layout, no setting

**Remove the "Scroll long dhikr" setting.**
- The counter always follows the rule below.
- The stored key `scrollable_text` is no longer read or shown. An Android backup that contains it imports fine; the value is ignored.

**Layout rule: the dhikr text has priority over the ring size.**

Terms:
- `H` is the height between the toolbar and the previous/next bar.
- `S` is the statistics block (one or two rows).
- `P` is the fixed paddings.
- `Rmax` is the biggest ring: 340 pt, less on narrow screens.
- `Rmin` is the smallest ring: 240 pt.
- `Tn` is the text height at the user's font size, and `Ts` the text height at the small size (16 pt). Both are measured with the user's font.

The steps:
1. **Normal text.** If `Tn + S + P + Rmax ≤ H`: full text at the user's size, biggest ring, no scrolling. This is today's look for normal adhkar.
2. **Long text.** Otherwise, if `Tn + S + P + Rmin ≤ H`: full text at the user's size, no scrolling. The ring shrinks to fit exactly: `ring = H − Tn − S − P`, which stays between `Rmin` and `Rmax`.
3. **Very long text.** Otherwise:
   - The text switches to the small size. It never becomes larger than the user's own size.
   - `ring = clamp(H − Ts − S − P, Rmin, Rmax)`.
   - The text window takes all the rest: `H − S − P − ring`. There is no 4-line limit; the window is as big as possible.
   - If the small text is still taller than its window, it scrolls inside the window.

What stays the same:
- Taps anywhere count, on the text too. A swipe on the text scrolls it and never counts.
- Very short screens (the 4.7" iPhone SE with the biggest font and the "today" row) keep today's exception: the ring may go under `Rmin`, so that at least one line of text stays visible.

What changes, and is expected:
- The ring size can differ from one dhikr to the next.
- It is recomputed when the font size or the "today" row changes.

Acceptance:
- Unit tests (`CounterLayoutTests`) for each step and each boundary between steps, on 4.7" SE, mini, iPhone 17 and Pro Max sizes. Each case runs with the default and the biggest font, with and without the "today" row.
- Screenshots of step 1 (a short dhikr), step 2 (a medium-long one) and step 3 (Ayat al-Kursi), each with the default and the biggest font. Arabic first, plus one English set.
- UI test: taps on the text count, and swipes on the text do not.

### 2. Counter ring without the gap (only if easy: it is one padding value)
- The filled center circle touches the inner edge of the ring. Today there is a gap of about 5 pt.
- The same applies to the small ring previews on the theme page.
- Acceptance: screenshots on a dark theme, a light theme and a supporter theme.

### 3. Selected tab in green
- The selected tab of Apple's tab bar is green instead of iOS blue. Unselected tabs keep iOS's own colors.
- The glass is light or dark depending on what is behind it, so the green has two shades: a darker green on light glass (around `#16803C`) and a brighter one on dark glass (around `#30D158`). iOS picks the shade.
  - If the screenshots show that iOS does not switch shades inside the tab bar, use a single green that is readable on both.
- Acceptance: the selected tab is readable in screenshots on every theme. The hardest case is the green theme, with green cards behind the bar.

## Decisions made in Leap 2

**Supporter status (the critical part).** StoreKit 2 is the only source; the device keeps a saved record (`SupporterRules`, `Entitlements`).
- A supporter is never removed by being offline, by an error, by a slow App Store or by unverified data: "no answer" always keeps the saved record.
- The one-time purchase ends only with a verified refund from Apple.
- The monthly support ends only when Apple reports it expired or revoked, with a verified date more than 3 days old (renewals can reach the device late). Billing retry and grace periods count as supporting.
- `Transaction.updates` is observed from launch. Every transaction is finished after it is recorded. "Ask to Buy" unlocks when approved. "Restore purchases" calls `AppStore.sync()`.
- Deliberately generous: a phone restored from an iCloud backup keeps the saved record, even if the Apple ID changed. It is a thank-you tier, so a wrong "yes" costs less than a wrong "no".
- Supporter status is never read from or written to a backup file.
- **Testing.** The rules are pure and fully unit-tested (`SupporterRulesTests`, `EntitlementsTests`). The end-to-end StoreKit tests (`StoreKitTests`, `SupportUITests`) are written but **turned off on CI**: there the local test store returns no products (iOS 26.4 and 26.5 simulators, signed app, current `.storekit` format), so they cannot run. Real purchases, refunds, restore and "Manage subscription" are checked by hand with the owner's Apple account (sandbox / TestFlight) before release.

**Privacy policy.** Published on the app's website (`masebha-website` repo, generated by `build.py`): `https://tanfaa.com/tasbeeh/privacy/` and `https://tanfaa.com/en/tasbeeh/privacy/` (moved from tasbeeh-app.pages.dev on 2026-11-29; the old site is being deleted, with no redirects). It describes what the iPhone app really does today. It also describes the website's suggestions page that the app links to. **Any change in data handling (for example, Leap 3's remote announcement popup) must update this page and the App Store privacy answers before release.** App Store Connect → App Privacy: "Data Not Collected".

**Products.** `tanfaa.tasbeeh.support.monthly` (auto-renewable, group "Supporter") and `tanfaa.tasbeeh.support.once` (non-consumable). Prices are set in App Store Connect and shown live.
- **At launch only the monthly product is created** (owner's decision). The app asks for both and shows only the products the App Store returns, so the one-time option appears by itself, without an app update, if it is ever created and approved later. Its rules and tests stay in place. The Support screen shows the auto-renewal text, Apple's standard Terms of Use and the privacy policy link (required by Apple).

**Wird.**
- Same tables, rules and default texts as Android. `WirdDefaults.json` is generated from `WirdDefaultData.java`.
- Non-supporters see an explanation page in the Wird tab (Android shows a popup). The data is never touched when support ends.
- The session uses the same text-first layout, pill, power mode and previous/next bar as the counter.
- Session details (owner's review): the progress bar, the wird's name and the position ("1 / 23") are one block above the zikr, and the skip icon points left in Arabic.

**Backup (format 1, both directions).**
- Settings are written with Android's value types: list choices as text ("30"), the reminder time as numbers. Every imported value is checked; a wrong one is ignored.
- Import is a full replace in one database transaction, after the whole file is checked: on any problem nothing changes.
- The wird section is always imported (it stays locked until the user supports). It is exported only when the user has wird data, so an Android import never replaces that phone's wirds with an empty list.

**Long dhikr (owner's rule, follow-up 1).** With the small 16 pt size in step 3, even the 4.7" iPhone SE with the biggest font and the "today" row keeps the 240 pt ring. Only a small iPhone with Display Zoom can shrink it.

## Decisions made in Leap 3 (first part)

- **One popup per launch at most** (Android order, `LaunchPopups`, unit-tested): the welcome for a new user, otherwise a newer announcement, otherwise the Telegram invitation. Each one is marked as shown when it appears, whatever the answer.
- **All popups use our own sheet** (`PopupSheet`), not system alerts: system alerts follow the phone's language until the app restarts, so an Arabic welcome showed left-to-right.
- **Welcome:** static, built into the app (Arabic and English), shown once to new users. It points to the many options in Settings (owner: no mention of the "+" button).
- **Announcement:** read with one HTTPS request (Firestore REST, no Firebase SDK) from project `masebhaproject`, collection `masebha`, document **`ios_popup`** (iOS only, same fields as Android's popup). Every field is checked: a broken image or a non-web link is left out, a broken document shows nothing. Each version is shown once.
- **Promos:** only the Telegram invitation, from launch 13, once. **No support popup** (owner's decision): non-supporters already see the explanation in the Wird tab.
- **Rating:** Apple's own prompt, once, when the user comes back from counting, from launch 7 (Apple advises against asking at launch; Apple shows it at most 3 times a year). More → "Rate the app" opens the App Store review page once the app's id is known (Apple's prompt until then).
- **Sharing:** More → "Share the app" sends Android's share text with the App Store link (`AppLinks.appStoreID`). **2026-11-29, owner: the app moves to a new App Store Connect app, bundle ID `tanfaa.tasbeeh`** (dev build `tanfaa.tasbeeh.dev`, products `tanfaa.tasbeeh.support.*`, Arabic home-screen name "تسبيح"). New app: Apple ID 6840732263 (`AppLinks.appStoreID`), SKU tanfaa-tasbeeh, name "Tasbeeh Counter - Zikr". The old record (6837946006, nafii.masebha) is never published. Naming rule: only Android keeps the legacy names; iOS and the website use "tasbeeh" and "tanfaa". Internal code names ("Masebha" project and folders) stay.
- **Wird (owner's review):** "1 / 23" next to the progress bar, above the zikr (no title, like Android); "Wird completed" on a green card; the list's "Done" badge is white on green.
- **Font step-down (owner's request):** before the 16 pt fallback, the font gets one point smaller at a time, so a slightly long zikr keeps a large size. Measurements are cached.

**Firebase setup (owner).** In the Firebase console of project `masebhaproject` → Firestore → collection `masebha` → add a document with ID `ios_popup`:

| Field | Type | Meaning |
|---|---|---|
| `enabled` | boolean | `true` to show it |
| `version` | number | raise it by 1 for every new announcement; each user sees each version once |
| `title`, `title_en` | string | title (Arabic, English) |
| `description`, `description_en` | string | text |
| `buttonText`, `buttonText_en` | string | optional button |
| `buttonLink` | string | optional `https://` link opened by the button |
| `image` | string | optional base64 PNG/JPEG, under about 700 KB |

The `_en` fields are optional (English falls back to the Arabic text). Security rules must let anyone *read* this document (as Android's popup document already is); nothing can be written by the app.

## Fixes from the owner's first iPhone test (2026-11-22)

- **One-line text boxes use UIKit's `UITextField`** (`PlainTextField`): on iOS 27, SwiftUI's one-line `TextField` in a right-to-left app draws typed digits and Latin letters outside the box (Apple FB25410049). Used for the dhikr's beads and count, the wird's name and targets, and the reminder title. Number boxes use the English-digit keypad (`asciiCapableNumberPad`); Arabic digits pasted in are still converted.
- **Add/edit dhikr errors** show right under the field at fault (they were at the bottom, under the keyboard).
- **Arabic → English while the app runs:** iOS's own bars and lists keep the direction the app opened with, so English came out mirrored. iOS does not let an app reopen itself, so in that case the app forces left to right and rebuilds every screen (it lands on the first tab, like a reopen). English → Arabic already worked and is unchanged.
- **Advanced colors:** "Save" comes before "Default colors".
- **Handjet font removed:** the same file as Android, but it has no Arabic entry in its shaping tables; Android's text engine connects the letters anyway, iPhone's does not. A backup with `app_font = handjet` keeps the current font.

## Implementation choices made in Leap 1

These are small differences from Android, decided during the build. Each one is reversible.

- **Native mirroring in Arabic.** Previous/Next, Total/Loops and the "+" button swap sides, as in native Arabic iOS apps. The ± buttons of the timer dialog stay left-to-right, because they show numbers.
- **"Sound while timer runs in background" is not on iOS.** iOS has no background timer (decision Q2).
- **Timer dialog "Cancel" discards the change.** On Android a cancelled change was kept by mistake.
- **Reordering.** Press and hold a card, then drag it, like Android. iOS lifts the card on every supported version (16+).
  - "⋮ → Reorder" opens a reorder mode: our own ≡ on every card (in the card's text color, so it shows on any theme, custom colors included), a hint, and "Done". Cards do not open while it is on.
  - iOS's built-in edit-mode handles are not used: they are always gray, cannot be colored, and vanish on mid-gray colors.
- **The Hijri date header** was centered (iOS 26 wraps side items in a glass capsule that clipped the text). Since 2026-12-26 it is on the reading side as on Android, without a capsule (`AzkarToolbar`).
- **iOS 26 look.** Toolbar buttons sit in the system's glass capsule. The theme colors still apply to the bars and screens.
- **Apple's standard tab bar, with no colors forced on it** (owner's choice). iOS colors the bar and its icons by itself. On iOS 26 the glass picks dark or light icons from what is behind it. The selected tab uses iOS's default color.
  - Earlier builds forced the bar to "dark" from the toolbar color, which gave white icons on light glass.
  - Each tab remembers its screen (for example, More stays on Settings).
- **Taps on the dhikr text count**, unlike on Android. A swipe on a long text scrolls it and never counts.
- **The "+" button is always visible.** The list gets extra space at the bottom so it never hides the last card; Android hid it while scrolling.
- **Add/Edit is an iOS sheet with inline error messages**, instead of a dialog with toasts. The validation rules are the same.
- **Counter reset is an iOS action sheet** with "Reset" / "Reset all" / "Cancel".
- **A new tap sound**, synthesized by `scripts/sound/make_tap_sound.py`. The loop sound is Android's `dawra.wav`.
- **Hijri month names are copied from Java's output**, so both apps print the same text. A test compares the iOS dates with Java's for 2020–2035.
- **The reminder row shows the real iOS status**: off, the scheduled time, or notifications not allowed.

## Release pipeline

- TestFlight uploads work (2026-11-22, version 1.0, build = TestFlight workflow run number). See `CLAUDE.md`.
- **Xcode 27 before the first release** (owner's decision, 2026-11-26): from April 2027 the App Store requires the iOS 27 SDK, so the app moved to it before launch, to ship and test the final setup once. Both workflows run on GitHub's `xcode-27` image; `select-xcode.sh` picks the newest stable Xcode 27 (27.2 in Nov 2026). The CI simulators run iOS 27, like the owner's phone.
- **What the iOS 27 SDK changed** (found by the first UI test run on it, 2026-11-26):
  - When iOS opened the app right to left (Arabic) and the app is in English, back arrows pointed the wrong way and Settings was drawn as a mirror image. It happens to an Arabic iPhone choosing English, after switching Arabic → English, and when the language is changed in iPhone Settings. Fix: the window's layout direction follows the app language (`AppEnvironment.applyLayoutDirection`); when both languages agree it changes nothing. UI tests `testArabicIPhoneChoosingEnglishAtFirstLaunch` / `testEnglishIPhoneChoosingArabicAtFirstLaunch` (screenshots L4–L9).
  - UI tests set iOS's language on every launch: before, a test inherited the language the previous test left behind (the in-app reset comes too late), which hid the problem above.
  - Left as is (accepted, 2026-11-27): in that English-on-Arabic case the back button sits on the correct side but its arrow still points right (">"). Only until the app is fully closed once (iOS then opens it in English). Changing it would mean replacing Apple's back button.
- **iPhone Duo, a great version before launch** (owner, 2026-11-29; normal iPhones unchanged):
  - Same screens as the iPhone, using the space; no two columns, no extra buttons (owner).
  - Unfolded, the inner screen shows the app wide (landscape). There the counter and wird session put the text and numbers on the reading side and a big ring (~480 pt instead of ~320) on the other (`CounterLayout.wideLayout`, `DhikrStage.wide`; only when the width is "regular" and wider than tall).
  - The green bar stops before the Duo's side strip (where iOS draws the clock), which looked blurred (`ThemedNavigationBar`; only when the screen has a side strip, never on a normal iPhone in portrait).
  - Folding or unfolding mid-count keeps the dhikr and the numbers: `DuoFoldTests` checks it on CI (fold bridge, CI only).
  - With a side strip (the Duo's screens after a fold change), the counter and wird buttons are separate bar items that iOS lays out (`SideStripBar`): a custom pill there was measured as a column but drawn as a row and went off screen. iOS puts ▶ ☾ − in the top bar and ⋮ in the strip. A normal iPhone never has a side strip and keeps the pill.
  - App Store screenshots (Duo required from April 2027; they also add the "made for iPhone Duo" badge): the on-demand `store_screenshots` run, designed with `scripts/store-designs.py` (tanfaa.com style). Uploaded 2026-11-30: 8 Duo images (folded and unfolded mixed, plus a fold/unfold image) and 8 iPhone 6.3" images per language (the black screen uses the Arabic shot in both languages, owner's choice).
- **Privacy manifest** (`Masebha/PrivacyInfo.xcprivacy`, required by Apple): no tracking, no data collected, and the two "required reason" APIs the app uses: UserDefaults (`CA92.1`, the app's own settings) and `systemUptime` (`35F9.1`, the auto-timer). Add an entry if the app ever uses another API from Apple's list. CI fails if the file is missing from the app.

## Wird: reorder azkar and a reminder per wird (owner, 2026-11-30, same as Android's 2026-11-23)

- **⋮ → Reorder azkar** (`WirdItemsReorderSheet`): the wird's azkar (two lines each) with ≡ handles, always in move mode. Save writes `wirdItem.position` in one transaction (`WirdStore.reorderItems`); Cancel writes nothing. Progress belongs to each zikr, so a wird in progress continues where it was. Disabled for a wird with one zikr.
- **⋮ → Daily reminder** (`WirdReminderSheet`): a 24-hour time wheel (08:00 for a new one), Save, and "Turn off" once one is set; the menu then reads "Daily reminder: 08:00". The time is stored in `wird.reminderMinute` (migration `v3`, minutes after midnight, NULL = none; Android keeps it in a preferences file) and saved before iOS is asked, so it is kept even while notifications are not allowed.
- The notification: title = the wird's name, text = "Time to remember Allah" (the daily reminder's), every day at that time, id `wird-reminder-<id>` with the wird id inside. **Tapping it** opens the Wird tab and that wird's session (`NotificationHandler` → `AppRouting` → `WirdTab`), also when the tap launches the app. A deleted wird, or a user who is no longer a supporter, just lands on the Wird tab.
- iOS shows a notification without the app running, so it cannot check support at that moment like Android does. Instead `refreshWirdReminders` (launch, return to the app, support change, wird edit/delete, import, language change) keeps iOS holding exactly the saved reminders for supporters, and none otherwise; they stay saved and come back with support. It never asks for permission and never removes a wanted reminder because of a too-early "not decided" reading.
- While the app is open, reminders now show as a banner too (as on Android).
- **Backup:** Android's `"reminders": {"<wird id>": minutes}` inside the wird section, read (numbers or numeric text, 0…1439) and written. A file without it keeps the current reminders; a reminder whose wird is missing or deleted is skipped; deleting a wird clears its reminder.

## Statistics tab and widgets (owner, 2026-12-08)

- **Statistics tab** (free): the same page as Android's (rebuilt 2026-12-26 after Android's new version). From the top:
  - the streak (days in a row with a count, dhikr or wird; the longest one; the last 7 days);
  - the total of all adhkar with "Reset all" and the next round number;
  - a chart of 7 days, weeks (from Friday) or months (Hijri or Gregorian, with this year's count); the arrows go back 7 at a time;
  - best day, daily average, days of dhikr, best weekday;
  - the adhkar by total (5, then "Show all"); a tap opens one dhikr's own numbers and chart.
  - Supporters can switch everything below the streak to their wirds (completed days).
  - Pure rules in `DhikrStats` / `StatsDay` (Android's own test cases), data in `StatsPageData`, queries `DhikrStore.dailyCounts`, `WirdStore.activeDays` / `completedDays`.
  - **Deleted adhkar stay in the statistics** (those taps were made; Android's stats table has no link to the adhkar either). Migration `v4` rebuilds `dailyCount` without the "delete with the dhikr" link and copies every row (tested from a v3 database). Ids are never reused, so old rows never mix with a new dhikr. An import replaces everything, statistics included (Android).
  - "Reset all": every total and today's counts to 0; earlier days stay on the charts (Android).
- **Widgets, for supporters** (the owner wanted a second practical supporter feature, interactive and elegant):
  - *Dhikr counter*: Home Screen small (name + ring; tap the ring to count) and medium (ring, name, loops, total, undo); Lock Screen round (gauge, tap counts), rectangular and inline. The ring fills with the loop; the number is today's count. A tap outside the ring opens that dhikr's counter. "Edit widget" picks the dhikr (the first one until then).
  - *Wird*: Home Screen medium and large. Shows the zikr to say now (its text, readable on the Home Screen) and its count ring, under the wird's name and progress. A tap counts it; at its target the widget moves to the next zikr, until "Wird completed". A tap on the title opens the wird. Same day rules as the app; an unfinished earlier day is continued (as "Continue").
  - *Control* (iOS 18): Control Center, Lock Screen and the **Action Button** (iPhone 15 Pro and later): each press counts +1 on the chosen dhikr, like a tasbeeh in the hand.
  - Non-supporters see a locked widget ("For supporters") that opens the Support page; the gallery shows a sample so they see what they unlock.
  - **Support page** (owner, 2026-12-08): "Interactive widgets" in the perks list (also on the locked Wird tab), and under it two pictures with a title and a short text: the wird screen in small (a real zikr of the morning wird, 11 / 23, 4 / 7) and a Home Screen in the theme's color with two dhikr widgets and the wird widget. Drawn live with the real views and sample data (`SupporterShowcase`), so they follow the user's theme, font and language with no image files to maintain; not tappable. Supporters also read how to add a widget: iOS has no way for an app to add a widget itself (Android's "pin widget" has no iOS equivalent), so there is no Settings switch for it.
  - Design: the theme's counter colors (background, text, ring), system font with rounded digits, numbers that roll when they change, the app's language and direction. `WidgetDesignTests` draws every size into the unit-test results (`widget-…` pictures) on each push.
- **How it works** (changed 2026-12-26: the owner found the widgets far too slow, seconds per tap): a widget button is a plain `AppIntent`, which iOS runs in the **widget extension**. It counts there, in the database, with the same store code as the screens (`WidgetActions`), and rewrites the small snapshot (`WidgetSnapshot`, JSON) the widgets draw. The app also writes the snapshot when it goes to the background and when support changes. Open counter and wird screens pick up widget counts when the app comes back.
  - The first version used `LiveActivityIntent`, which iOS runs in the app: every tap waited for the whole app to start in the background. Never go back to that.
  - The database therefore moved to the App Group folder (`DatabaseFiles`): once, by a checked copy; the old file is deleted only after the copy was opened, and anything that fails keeps the old file. Until the app was opened once after that update, the widgets say "Open the app once". Tested on real files in `DatabaseFilesTests`.
  - The widgets never change the tables: after an update with a new migration they also wait for the app.
  - `WidgetHomeScreenTests` (on demand: `gh workflow run ios.yml -f widget_test=true`) puts the real widget on the Simulator's Home Screen, taps it and measures each tap.
- **Signing:** the App Store build is archived unsigned; `upload-testflight.sh` puts the App Group entitlement back (ad hoc signature) before Apple signs it, then checks the signed app and widgets really carry it before uploading. If Apple's portal needs it: Identifiers → App Groups → `group.tanfaa.tasbeeh`, enabled on `tanfaa.tasbeeh` and `tanfaa.tasbeeh.widgets`.

## Goal mode, count made outside the app, top bar (owner, 2026-12-26, same as Android)

- **Goal mode** (Settings → Appearance, off by default): the cards show today's status (Not started / In progress / Done) instead of the date; one loop today completes a dhikr. The counter then opens on **today's** loop (`today % loop`), whatever "Resume loop" says. Not in backups (Android).
  - The tip about it above the adhkar is Android's: a tap opens Settings, ✕ or turning goal mode on hides it for good.
- **⋮ → "Counted outside the app today?"**: a number above 0 (up to 999,999), added to the dhikr's total and to today's count.
- **Top bar of the Azkar tab:** weekday and Hijri date on the reading side, "Support us" on the other (it replaces the centered date).
- **Backups carry the daily counts** (`daily`, Android's format: every day of every dhikr, deleted ones included), so today's counts, the streak and the statistics come back. A file without them empties the statistics (Android).
- **Support page:** the monthly subscription is a gold button until the user has it.

## First update (after launch)

- App icon: the owner keeps the current one (the 512 px Android icon enlarged to 1024; 2026-11-30). Replace it only with the original design file, never a redraw.

- **iPhone Duo: a margin between the bar's content and the side strip** (owner, 2026-11-30). With a side strip, iOS puts the Arabic titles and the English ▶ ☾ − buttons flush against the strip. Duo-only fix (a spacer after the buttons, a custom title with padding), checked with 1 or 2 Duo runs; normal iPhones unaffected.

## Waiting on the owner

- Real Android backup files, to confirm the import with real data (a hand-made Android-format file is tested meanwhile).
- The two products in App Store Connect with the IDs above, and their prices (needs the $99 account).
- The iOS Firestore document `ios_popup` (see "Firebase setup" above).
