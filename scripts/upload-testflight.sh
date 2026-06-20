#!/usr/bin/env bash
#
# Ship the current Koala build to TestFlight.
#
# Auth uses an App Store Connect API key (no Apple ID password / no Xcode GUI).
# Create one at: App Store Connect → Users and Access → Integrations →
# App Store Connect API → (+). Role: Admin (or App Manager). Download the .p8 once.
#
# Usage:
#   ASC_KEY_ID=XXXXXXXXXX \
#   ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx \
#   ASC_KEY_PATH=/path/to/AuthKey_XXXXXXXXXX.p8 \
#   scripts/upload-testflight.sh
#
# Optional: REUSE_ARCHIVE=1 to skip re-archiving and reuse build/Koala.xcarchive.

set -euo pipefail
cd "$(dirname "$0")/.."

: "${ASC_KEY_ID:?Set ASC_KEY_ID (the App Store Connect API Key ID)}"
: "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID (the App Store Connect Issuer ID)}"
: "${ASC_KEY_PATH:?Set ASC_KEY_PATH (path to the AuthKey_*.p8 file)}"

PROJECT="KoalaSleep.xcodeproj"
SCHEME="Koala"
ARCHIVE="build/Koala.xcarchive"
EXPORT_DIR="build/export"
OPTS="scripts/ExportOptions-upload.plist"

AUTH=(-allowProvisioningUpdates
      -authenticationKeyPath "$ASC_KEY_PATH"
      -authenticationKeyID "$ASC_KEY_ID"
      -authenticationKeyIssuerID "$ASC_ISSUER_ID")

if [[ "${REUSE_ARCHIVE:-0}" != "1" || ! -d "$ARCHIVE" ]]; then
  echo "▸ Archiving (Release)…"
  rm -rf "$ARCHIVE"
  xcodebuild archive \
    -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" "${AUTH[@]}"
else
  echo "▸ Reusing existing archive: $ARCHIVE"
fi

echo "▸ Exporting + uploading to TestFlight…"
rm -rf "$EXPORT_DIR"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$OPTS" \
  -exportPath "$EXPORT_DIR" "${AUTH[@]}"

echo "✓ Upload submitted. It appears in App Store Connect → TestFlight after"
echo "  processing (usually 5–15 min). You'll get an email when it's ready to test."
