#!/usr/bin/env bash
# Starts the simulator, then waits until the Mac is calm, before the UI tests begin.
#
# A simulator's first start keeps GitHub's Mac (3 cores, 7 GB) busy for minutes: on 2026-12-27 the
# load was above 500, the app stayed black for 3 minutes, and the first tests failed with "Timed out
# while evaluating UI query", on the released code too. The tests are not changed and not retried:
# they only start later. After 25 minutes they start anyway (12 was too short on 2026-12-29: at a load of
# 474 the keyboard of the "Counted outside" sheet closed by itself before the test typed).
set -euo pipefail

udid="$1"
start=$SECONDS
xcrun simctl bootstatus "${udid}" -b > /dev/null
echo "Simulator started after $((SECONDS - start)) s"
calm=0
while (( SECONDS - start < 1500 )); do
  load="$(sysctl -n vm.loadavg | awk '{print $2}')"
  echo "$((SECONDS - start)) s: load ${load}"
  if awk "BEGIN {exit !(${load} < 8)}"; then calm=$((calm + 1)); else calm=0; fi
  if (( calm >= 2 )); then exit 0; fi
  sleep 15
done
echo "::warning::The Mac is still busy (load ${load}); the tests start anyway."
