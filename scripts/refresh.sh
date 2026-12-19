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

echo "→ Clearing the old signing profile (so you get a fresh 7 days)…"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
for f in "$PROFILES"/*.mobileprovision; do
  [ -e "$f" ] || continue
  if security cms -D -i "$f" 2>/dev/null | grep -q "com.samyak.clothledger"; then rm -f "$f"; fi
done

echo "→ Building for your iPhone…"
xcodebuild -project ClothLedger.xcodeproj -scheme ClothLedger -configuration Release \
  -destination "id=$DEVICE" -derivedDataPath build/DD -allowProvisioningUpdates build >/dev/null

echo "→ Installing…"
xcrun devicectl device install app --device "$DEVICE" \
  build/DD/Build/Products/Release-iphoneos/ClothLedger.app >/dev/null

EXP=$(security cms -D -i build/DD/Build/Products/Release-iphoneos/ClothLedger.app/embedded.mobileprovision 2>/dev/null \
  | plutil -extract ExpirationDate raw - 2>/dev/null || true)
echo "✅ ClothLedger refreshed on your iPhone. Signed until ${EXP:-7 days from now} (UTC)."
