#!/usr/bin/env bash
# App Store screenshots (on demand): StoreScreenshotsTests, in Arabic and English, on the given
# simulator (the 6.9-inch iPhone), with the usual App Store status bar (9:41, full battery, full
# signal). Results: build/StoreScreenshots.xcresult, exported to build/store-results.
#
# Usage: store-screenshots.sh <simulator UDID>
set -uo pipefail

udid="$1"
xcrun simctl bootstatus "${udid}" -b >/dev/null || exit 1
xcrun simctl status_bar "${udid}" override --time "9:41" --dataNetwork wifi --wifiMode active \
  --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || exit 1

status=0
TEST_RUNNER_STORE_SCREENSHOTS=1 bash scripts/ci/run-tests.sh "${udid}" store build/StoreScreenshots.xcresult || status=1
bash scripts/ci/export-test-results.sh build/StoreScreenshots.xcresult build/store-results || status=1
exit "${status}"
