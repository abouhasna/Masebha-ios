#!/usr/bin/env bash
# Selects the newest stable (non-beta) Xcode 27.x installed on the CI runner (GitHub's `xcode-27` image).
# Xcode 27 is required: from April 2027 the App Store only accepts builds made with the iOS 27 SDK.
# Xcode 27.1 and later also build the app for iPhone Duo (it fills the Duo's inner screen).
set -euo pipefail

# The names are not enough: GitHub's image can have "Xcode_27.3.app" as a link to
# "Xcode_27.3_Release_Candidate.app" (seen 2026-12-27; two reminder tests then failed). So the
# real folder behind each name must be a stable one too.
candidate=""
while read -r app; do
  real="$(cd "${app}" && pwd -P)"
  if ! grep -qiE 'beta|_rc|release_candidate' <<< "${app} ${real}"; then candidate="${app}"; fi
done < <(ls -d /Applications/Xcode_27*.app 2>/dev/null | sort -V)
if [[ -z "${candidate}" ]]; then
  echo "::error::No stable Xcode 27 found on this runner. Installed:"
  ls -d /Applications/Xcode*.app || true
  exit 1
fi

echo "Using ${candidate}"
sudo xcode-select -s "${candidate}/Contents/Developer"
xcodebuild -version
