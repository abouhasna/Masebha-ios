#!/usr/bin/env bash
# Selects the newest stable (non-beta) Xcode 27.x installed on the CI runner (GitHub's `xcode-27` image).
# Xcode 27 is required: from April 2027 the App Store only accepts builds made with the iOS 27 SDK.
# Xcode 27.1 and later also build the app for iPhone Duo (it fills the Duo's inner screen).
set -euo pipefail

candidate="$(ls -d /Applications/Xcode_27*.app 2>/dev/null | grep -viE 'beta|_rc|release_candidate' | sort -V | tail -n 1 || true)"
if [[ -z "${candidate}" ]]; then
  echo "::error::No stable Xcode 27 found on this runner. Installed:"
  ls -d /Applications/Xcode*.app || true
  exit 1
fi

sudo xcode-select -s "${candidate}/Contents/Developer"
xcodebuild -version
