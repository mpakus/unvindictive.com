#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${APPLE_TEAM_ID:?Set APPLE_TEAM_ID in testflight}" "${ASC_KEY_ID:?Set ASC_KEY_ID in testflight}"
: "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID in testflight}" "${ASC_PRIVATE_KEY:?Set ASC_PRIVATE_KEY in testflight}"
[[ "$ASC_KEY_ID" =~ ^[A-Z0-9]{10}$ && "$APPLE_TEAM_ID" =~ ^[A-Z0-9]{10}$ ]]
work=$(mktemp -d "$RUNNER_TEMP/testflight.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
key="$work/AuthKey_$ASC_KEY_ID.p8"
printf '%s\n' "$ASC_PRIVATE_KEY" > "$key"
unset ASC_PRIVATE_KEY
openssl pkey -in "$key" -noout
options="$work/ExportOptions.plist"
plutil -create xml1 "$options"
plutil -insert method -string app-store-connect "$options"
plutil -insert destination -string upload "$options"
plutil -insert signingStyle -string automatic "$options"
plutil -insert teamID -string "$APPLE_TEAM_ID" "$options"
plutil -insert manageAppVersionAndBuildNumber -bool NO "$options"

# Xcode uses Apple's cloud-managed distribution certificate at export.
xcodebuild -exportArchive -archivePath "$1" -exportPath "$work/export" \
  -exportOptionsPlist "$options" -allowProvisioningUpdates \
  -authenticationKeyPath "$key" -authenticationKeyID "$ASC_KEY_ID" \
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"
