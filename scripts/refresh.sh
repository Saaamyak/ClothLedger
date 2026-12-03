#!/bin/bash
# ClothLedger — weekly refresh for the free Apple ID.
# The free signing certificate expires every 7 days; run this (phone plugged in,
# unlocked) to rebuild and reinstall. Your ledger, photos and reminders are kept.
#
#   ./scripts/refresh.sh
#
set -e
cd "$(dirname "$0")/.."

DEVICE="00008150-001809062228C01C"   # Samyak's iPhone

echo "→ Regenerating project…"
xcodegen generate >/dev/null

echo "→ Building for your iPhone…"
xcodebuild -project ClothLedger.xcodeproj -scheme ClothLedger -configuration Release \
  -destination "id=$DEVICE" -derivedDataPath build/DD -allowProvisioningUpdates build >/dev/null

echo "→ Installing…"
xcrun devicectl device install app --device "$DEVICE" \
  build/DD/Build/Products/Release-iphoneos/ClothLedger.app >/dev/null

echo "✅ ClothLedger refreshed on your iPhone. Good for another 7 days."
