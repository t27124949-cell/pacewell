#!/bin/bash
export PATH=/usr/bin:/bin:/usr/sbin:/sbin:/Applications/Xcode.app/Contents/Developer/usr/bin
UDID="${PACEWELL_UDID:-00008150-000D38D82608401C}"  # your iPhone id: run  xcrun devicectl list devices
PROJECT="${PACEWELL_PROJECT:-$HOME/Documents/Untitled Project/Untitled Project.xcodeproj}"
OUT="$HOME/PacewellBuild"
LOG="$HOME/pacewell-refresh.log"
MARK="$HOME/.pacewell_last_ok"

LAST=$(cat "$MARK" 2>/dev/null || echo 0)
NOW=$(date +%s)
if [ $((NOW - LAST)) -lt 172800 ] && [ "$1" != "--force" ]; then
  exit 0
fi

{
  echo "=== $(date) ==="
  if ! xcrun devicectl list devices 2>/dev/null | grep "$UDID" | grep -qE "connected|available"; then
    echo "iPhone not reachable right now. Will try again at the next check."
    exit 0
  fi
  xcodebuild -project "$PROJECT" -scheme Pacewell -configuration Debug \
    -destination "id=$UDID" -derivedDataPath "$OUT" -allowProvisioningUpdates build \
    || { echo "BUILD FAILED"; exit 1; }
  xcrun devicectl device install app --device "$UDID" \
    "$OUT/Build/Products/Debug-iphoneos/Pacewell.app" \
    && { echo "INSTALLED OK"; date +%s > "$MARK"; }
} >> "$LOG" 2>&1
