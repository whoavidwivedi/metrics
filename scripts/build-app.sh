#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

APP="build/Metrics.app"
BIN=".build/universal/Metrics"

if [ ! -x "$BIN" ]; then
  echo "error: $BIN not found. Run 'make build' first." >&2
  exit 1
fi

if [ ! -f "build/AppIcon.icns" ]; then
  echo "error: build/AppIcon.icns not found. Run 'make icon' first." >&2
  exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/Metrics"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [ -f "build/Assets.car" ]; then
  cp build/Assets.car "$APP/Contents/Resources/Assets.car"
fi

plutil -lint "$APP/Contents/Info.plist" >/dev/null

codesign --force --sign - "$APP" >/dev/null 2>&1 || true

# Register the bundle so LaunchServices knows about the graphic icon types it
# exports (CPU / memory / disk / temperature artwork).
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREGISTER" ]; then
  "$LSREGISTER" -f "$APP" >/dev/null 2>&1 || true
fi

echo "Built $APP"
