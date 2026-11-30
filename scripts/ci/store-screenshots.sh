#!/usr/bin/env bash
# App Store screenshots (on demand): StoreScreenshotsTests, in Arabic and English, with the usual
# App Store status bar (9:41, full battery, full signal):
#   1. on the 6.9-inch iPhone                      -> build/store-results/iphone
#   2. on the iPhone Duo folded (outer screen)     -> build/store-results/duo-folded
#   3. on the iPhone Duo unfolded (inner screen)   -> build/store-results/duo-unfolded
# The Duo is folded and unfolded with duo-hinge (an open-source tool, CI only: see duo-screenshots.sh).
#
# Usage: store-screenshots.sh <iPhone simulator UDID> [<iPhone Duo simulator UDID>]
set -uo pipefail

iphone="$1"
duo="${2:-}"
status=0
export TEST_RUNNER_STORE_SCREENSHOTS=1

clean_status_bar() {
  xcrun simctl bootstatus "$1" -b >/dev/null &&
    xcrun simctl status_bar "$1" override --time "9:41" --dataNetwork wifi --wifiMode active \
      --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
}

# shoot <udid> <name>: runs the screenshot tests and exports them to build/store-results/<name>.
shoot() {
  clean_status_bar "$1" || { status=1; return; }
  bash scripts/ci/run-tests.sh "$1" store "build/Store-$2.xcresult" || status=1
  bash scripts/ci/export-test-results.sh "build/Store-$2.xcresult" "build/store-results/$2" || status=1
}

echo "=== 6.9-inch iPhone"
shoot "${iphone}" iphone

if [[ -n "${duo}" ]]; then
  clang -fobjc-arc -framework Foundation -o scripts/ci/duo-hinge scripts/ci/duo-hinge.m || exit 1
  export DEVELOPER_DIR="$(xcode-select -p)"   # the tool looks for the simulators of this Xcode
  xcrun simctl bootstatus "${duo}" -b >/dev/null || exit 1

  echo "=== iPhone Duo folded (outer screen)"
  if scripts/ci/duo-hinge -d "${duo}" closed; then
    sleep 5   # the switch between the two screens is animated
    shoot "${duo}" duo-folded
  else
    status=1
  fi

  echo "=== iPhone Duo unfolded (inner screen)"
  if scripts/ci/duo-hinge -d "${duo}" flat; then
    sleep 5
    export TEST_RUNNER_DUO_DISPLAY=inner
    shoot "${duo}" duo-unfolded
    unset TEST_RUNNER_DUO_DISPLAY
  else
    status=1
  fi
  scripts/ci/duo-hinge -d "${duo}" closed || true
fi
exit "${status}"
