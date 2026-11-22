#!/usr/bin/env bash
# Archives the App Store build and uploads it to App Store Connect, where it appears in TestFlight.
#
# No certificate or provisioning profile is stored anywhere: Xcode creates and uses them through
# the App Store Connect API key (Admin role). The key file comes from a GitHub secret and only
# exists on the CI machine during this script.
#
# Usage: upload-testflight.sh <build number>   (must grow with every upload)
# Needs the secrets ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (the .p8 file's text) and APPLE_TEAM_ID.
set -euo pipefail

build_number="$1"
for name in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8 APPLE_TEAM_ID; do
  if [[ -z "${!name:-}" ]]; then
    echo "::error::The GitHub secret ${name} is missing (repo Settings → Secrets and variables → Actions)."
    exit 1
  fi
done

key_dir="${RUNNER_TEMP:-/tmp}/asc-key"
mkdir -p "${key_dir}"
chmod 700 "${key_dir}"
key="${key_dir}/AuthKey_${ASC_KEY_ID}.p8"
printf '%s\n' "${ASC_KEY_P8}" > "${key}"
chmod 600 "${key}"
trap 'rm -rf "${key_dir}"' EXIT

auth=(-allowProvisioningUpdates
      -authenticationKeyPath "${key}"
      -authenticationKeyID "${ASC_KEY_ID}"
      -authenticationKeyIssuerID "${ASC_ISSUER_ID}")

rm -rf build/Masebha.xcarchive build/export
mkdir -p build

# The archive is built unsigned (no development certificate or registered device needed);
# the export below signs it for the App Store. The app has no entitlements file to lose.
xcodebuild archive \
  -project Masebha.xcodeproj \
  -scheme Masebha \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/Masebha.xcarchive \
  -quiet \
  CURRENT_PROJECT_VERSION="${build_number}" \
  DEVELOPMENT_TEAM="${APPLE_TEAM_ID}" \
  CODE_SIGNING_ALLOWED=NO

cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>app-store-connect</string>
  <key>destination</key>
  <string>upload</string>
  <key>teamID</key>
  <string>${APPLE_TEAM_ID}</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key>
  <false/>
  <key>uploadSymbols</key>
  <true/>
</dict>
</plist>
PLIST

xcodebuild -exportArchive \
  -archivePath build/Masebha.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/export \
  "${auth[@]}"

echo "Build ${build_number} uploaded. It shows in TestFlight after Apple's processing (usually 5 to 30 minutes)."
