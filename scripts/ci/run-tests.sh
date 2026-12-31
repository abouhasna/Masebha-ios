#!/usr/bin/env bash
# Runs the tests on the given simulator: "unit" (the default), "counter-settings" and "others" (the
# UI tests, split so that CI runs the parts at the same time),
# "widget" (WidgetHomeScreenTests: the real widget on the Home Screen, tapped and timed),
# "tour" (only the screenshot tour, VisualTourTests), "duofold" (DuoFoldTests, iPhone Duo only) or "store"
# (StoreScreenshotsTests, the App Store screenshots). Results go to the given result bundle
# (default build/TestResults.xcresult).
#
# The app is signed ad hoc ("-", no certificate needed in the Simulator): StoreKit testing must
# be able to write into the app's container, which an unsigned app does not allow.
# The filmed walkthrough is left out here; record-walkthrough.sh runs it on its own.
set -euo pipefail

udid="$1"
mode="${2:-unit}"
result="${3:-build/TestResults.xcresult}"
case "${mode}" in
  counter-settings) filter=(-only-testing:MasebhaUITests/CounterTests -only-testing:MasebhaUITests/SettingsUITests) ;;
  others) filter=(-only-testing:MasebhaUITests -skip-testing:MasebhaUITests/CounterTests
                  -skip-testing:MasebhaUITests/SettingsUITests -skip-testing:MasebhaUITests/VisualTourTests
                  -skip-testing:MasebhaUITests/WalkthroughVideoTests) ;;
  widget) filter=(-only-testing:MasebhaUITests/WidgetHomeScreenTests); export TEST_RUNNER_WIDGET_TEST=1 ;;
  reminders) filter=(-only-testing:MasebhaUITests/SettingsUITests/testDailyReminderIsReallyScheduled
                     -only-testing:MasebhaUITests/WirdUITests/testAWirdReminderIsSetShownInTheMenuAndTurnedOff) ;;
  pad-scroll) filter=(-only-testing:MasebhaUITests/VisualTourTests/testPadArabicSettingsScroll -only-testing:MasebhaUITests/VisualTourTests/testPadEnglishSettingsScroll) ;;
  pad-other) filter=(-only-testing:MasebhaUITests/VisualTourTests/testPadHomeStopsTheTimer -only-testing:MasebhaUITests/VisualTourTests/testPadArabicSystemEnglishApp) ;;
  tour) filter=(-only-testing:MasebhaUITests/VisualTourTests) ;;
  duofold) filter=(-only-testing:MasebhaUITests/DuoFoldTests) ;;
  # Only takes pictures (it checks nothing about the app), so a try that stalls on the cold
  # simulator's first launch is simply run again. Real tests are never retried: an intermittent
  # failure there can be a real bug.
  store) filter=(-only-testing:MasebhaUITests/StoreScreenshotsTests -retry-tests-on-failure -test-iterations 3) ;;
  *)    filter=(-only-testing:MasebhaTests) ;;
esac
mkdir -p build
rm -rf "${result}"

xcodebuild test \
  -project Masebha.xcodeproj \
  -scheme Masebha \
  -destination "id=${udid}" \
  -resultBundlePath "${result}" \
  "${filter[@]}" \
  -quiet \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY=- \
  DEVELOPMENT_TEAM=""
