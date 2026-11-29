#!/usr/bin/env bash
# iPhone Duo (on demand), on the Duo simulator:
#   1. the screenshot tour (VisualTourTests) folded (outer screen)   -> build/DuoFolded.xcresult
#   2. the screenshot tour unfolded (inner screen)                   -> build/DuoUnfolded.xcresult
#   3. DuoFoldTests: counting continues while folding and unfolding  -> build/DuoFold.xcresult
#
# Xcode has no official way to fold the simulator, so duo-hinge (an open-source tool, MIT, see
# duo-hinge.m) sets the hinge from this Mac. The fold state stays across app launches and tests.
# For 3, duo-hinge-server.py lets the test itself fold the simulator (127.0.0.1 only).
# Inside the tests, DUO_DISPLAY / DUO_HINGE_PORT (passed with xcodebuild's TEST_RUNNER_ prefix) say
# which screen to photograph and where the fold bridge listens.
#
# Usage: duo-screenshots.sh <Duo simulator UDID>. Runs all three, then fails if any of them failed.
set -uo pipefail

udid="$1"
mkdir -p build
clang -fobjc-arc -framework Foundation -o scripts/ci/duo-hinge scripts/ci/duo-hinge.m || exit 1
export DEVELOPER_DIR="$(xcode-select -p)"   # the tool looks for the simulators of this Xcode
xcrun simctl bootstatus "${udid}" -b >/dev/null || exit 1

fold() {
  scripts/ci/duo-hinge -d "${udid}" "$1" || return 1
  sleep 5   # the switch between the two screens is animated
}

status=0
echo "=== Folded (outer screen)"
fold closed && bash scripts/ci/run-tests.sh "${udid}" tour build/DuoFolded.xcresult || status=1

echo "=== Unfolded (inner screen)"
fold flat && TEST_RUNNER_DUO_DISPLAY=inner \
  bash scripts/ci/run-tests.sh "${udid}" tour build/DuoUnfolded.xcresult || status=1

echo "=== Folding and unfolding while counting"
fold closed || status=1
python3 -I scripts/ci/duo-hinge-server.py --port 8765 &
server=$!
for _ in $(seq 1 50); do curl -sf http://127.0.0.1:8765/ping >/dev/null && break; sleep 0.2; done
TEST_RUNNER_DUO_HINGE_PORT=8765 bash scripts/ci/run-tests.sh "${udid}" duofold build/DuoFold.xcresult || status=1
kill "${server}" 2>/dev/null || true

fold closed || true
exit "${status}"
