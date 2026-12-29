#!/usr/bin/env bash
# Prepares a test run on an older iOS version: selects Xcode 26, generates the project, and creates a
# simulator with that version. Writes the simulator's udid to the step's output.
#
# Usage: older-ios.sh <iOS version>   (17.5, 18.6 or 26.5)
set -euo pipefail

ios="$1"
case "${ios}" in
  17.*) xcode=26.6; device="iPhone 15" ;;
  18.*) xcode=26.3; device="iPhone SE (3rd generation)" ;;   # the smallest screen, on GitHub's macOS 15
  *)    xcode=26.6; device="iPhone 17" ;;
esac
sudo xcode-select -s "/Applications/Xcode_${xcode}.app/Contents/Developer"
xcodebuild -version

# The only iOS 27 code (where iOS runs the widgets' buttons; never used on older versions) does not
# exist in Xcode 26. Removed from this copy only.
perl -0pi -e 's/ *\@available\(iOS 27\.0, \*\)\n.*\n//g' MasebhaShared/WidgetIntents.swift
if grep -rn "iOS 27" --include='*.swift' Masebha MasebhaShared MasebhaWidgets | grep "@available"; then
  echo "::error::Other iOS 27 code: Xcode 26 cannot build it"; exit 1
fi
xcodegen generate

runtime="com.apple.CoreSimulator.SimRuntime.iOS-${ios//./-}"
if ! xcrun simctl list runtimes | grep -q "${runtime}"; then
  xcodebuild -downloadPlatform iOS -buildVersion "${ios}"
fi
xcrun simctl list runtimes
udid="$(xcrun simctl create "Older iPhone" "${device}" "${runtime}")"
echo "${device}, iOS ${ios}: ${udid}"
echo "udid=${udid}" >> "${GITHUB_OUTPUT}"
