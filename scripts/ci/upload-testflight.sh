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

# Apple must accept the key before anything else (Xcode only says "Authentication failed").
python3 -I scripts/ci/asc_check.py "${key}" "${ASC_KEY_ID}" "${ASC_ISSUER_ID}" \
  tanfaa.tasbeeh tanfaa.tasbeeh.widgets

rm -rf build/Masebha.xcarchive build/export build/export-local build/ipa-check
mkdir -p build

# The archive is built unsigned (no development certificate or registered device needed);
# the export below signs it for the App Store.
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

# An unsigned build carries no entitlements, and the export signs with the ones it finds. The app
# and its widgets need one: the App Group, the folder they share (what the widgets show). It is
# put back here with a temporary ad hoc signature (widgets first: the app's signature covers them).
app="build/Masebha.xcarchive/Products/Applications/Masebha.app"
widgets="${app}/PlugIns/MasebhaWidgets.appex"
group="group.tanfaa.tasbeeh"
test -d "${widgets}" || { echo "::error::The widget extension is missing from the archive"; exit 1; }
cat > build/AppGroup.entitlements <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.application-groups</key>
  <array>
    <string>${group}</string>
  </array>
</dict>
</plist>
PLIST
codesign --force --sign - --entitlements build/AppGroup.entitlements "${widgets}"
codesign --force --sign - --entitlements build/AppGroup.entitlements "${app}"

# An API key cannot register an App Group (Xcode then only says "Authentication failed"): it is
# set up once on the developer website, after which the key creates the profiles by itself.
signing_help="'Authentication failed' with a valid key (checked above) means the App Group is not set up: developer.apple.com → Certificates, IDs & Profiles → Identifiers: + → App Groups → ${group}; + → App IDs → App → explicit bundle id tanfaa.tasbeeh.widgets with App Groups ticked; then on tanfaa.tasbeeh.widgets and tanfaa.tasbeeh: App Groups → Configure → tick ${group} → Save."

# ExportOptions for a destination: "export" (an .ipa on this machine) or "upload" (App Store Connect).
export_options() {
  cat <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>app-store-connect</string>
  <key>destination</key>
  <string>$1</string>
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
}

# 1. Signed for the App Store on this machine first, to check the result before anything is sent.
export_options export > build/ExportLocal.plist
xcodebuild -exportArchive \
  -archivePath build/Masebha.xcarchive \
  -exportOptionsPlist build/ExportLocal.plist \
  -exportPath build/export-local \
  "${auth[@]}" || { echo "::error::App Store signing failed. ${signing_help}"; exit 1; }

ipa=$(ls build/export-local/*.ipa)
mkdir -p build/ipa-check
unzip -q "${ipa}" -d build/ipa-check
for bundle in build/ipa-check/Payload/Masebha.app build/ipa-check/Payload/Masebha.app/PlugIns/MasebhaWidgets.appex; do
  if ! codesign -d --entitlements - --xml "${bundle}" 2>/dev/null | grep -q "${group}"; then
    echo "::error::${bundle##*/} is signed without the App Group: the widgets would stay empty. ${signing_help}"
    codesign -d --entitlements - "${bundle}" || true
    exit 1
  fi
done
echo "The app and its widgets are signed with the App Group ${group}."

# 2. The same archive, signed again and sent to App Store Connect.
export_options upload > build/ExportOptions.plist
xcodebuild -exportArchive \
  -archivePath build/Masebha.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/export \
  "${auth[@]}"

echo "Build ${build_number} uploaded. It shows in TestFlight after Apple's processing (usually 5 to 30 minutes)."
