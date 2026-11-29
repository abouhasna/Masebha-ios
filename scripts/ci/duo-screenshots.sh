#!/usr/bin/env bash
# iPhone Duo screenshots (on demand): the screenshot tour (VisualTourTests) three times on the Duo
# simulator: folded (outer screen), unfolded upright and unfolded sideways (inner screen).
# Results: build/DuoFolded.xcresult, build/DuoUnfolded.xcresult, build/DuoUnfoldedLandscape.xcresult.
#
# Xcode has no official way to fold the simulator, so duo-hinge (an open-source tool, MIT, see
# duo-hinge.m) sets the hinge from this Mac between the runs. The fold state stays across app
# launches and tests. Inside the tests, DUO_DISPLAY / DUO_ORIENTATION (passed with xcodebuild's
# TEST_RUNNER_ prefix) say which screen to photograph and whether to turn the phone sideways.
#
# Usage: duo-screenshots.sh <Duo simulator UDID>. Runs all three, then fails if any run failed.
set -uo pipefail

udid="$1"
mkdir -p build
clang -fobjc-arc -framework Foundation -o build/duo-hinge scripts/ci/duo-hinge.m || exit 1
export DEVELOPER_DIR="$(xcode-select -p)"   # the tool looks for the simulators of this Xcode
xcrun simctl bootstatus "${udid}" -b >/dev/null || exit 1

fold() {
  build/duo-hinge -d "${udid}" "$1" || return 1
  sleep 5   # the switch between the two screens is animated
}

status=0
echo "=== Folded (outer screen)"
fold closed && bash scripts/ci/run-tests.sh "${udid}" tour build/DuoFolded.xcresult || status=1

echo "=== Unfolded, upright (inner screen)"
fold flat && TEST_RUNNER_DUO_DISPLAY=inner \
  bash scripts/ci/run-tests.sh "${udid}" tour build/DuoUnfolded.xcresult || status=1

echo "=== Unfolded, sideways (inner screen)"
TEST_RUNNER_DUO_DISPLAY=inner TEST_RUNNER_DUO_ORIENTATION=landscape \
  bash scripts/ci/run-tests.sh "${udid}" tour build/DuoUnfoldedLandscape.xcresult || status=1

fold closed || true
exit "${status}"
