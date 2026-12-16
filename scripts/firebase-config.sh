#!/bin/sh
# Writes Config/Secrets.xcconfig from CardVault/GoogleService-Info.plist so Google Sign-In
# gets its URL scheme. Run once after adding the plist (CI runs it on every build).
set -eu
cd "$(dirname "$0")/.."
PLIST=CardVault/GoogleService-Info.plist
if [ ! -f "$PLIST" ]; then
  echo "No $PLIST: building without Firebase (local-only mode)."
  rm -f Config/Secrets.xcconfig
  exit 0
fi
REVERSED=$(/usr/libexec/PlistBuddy -c "Print :REVERSED_CLIENT_ID" "$PLIST")
printf 'REVERSED_CLIENT_ID = %s\n' "$REVERSED" > Config/Secrets.xcconfig
echo "Firebase configured for $(/usr/libexec/PlistBuddy -c 'Print :PROJECT_ID' "$PLIST")."
