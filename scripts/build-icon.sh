#!/bin/bash
# Build the app icon.
#
# The primary artwork lives in Packaging/AppIcon.icon, Xcode's Icon Composer
# document format. actool compiles it into an asset catalog with adaptive and
# Liquid Glass renditions. A flattened iconset is also produced so the app has
# a complete .icns fallback on older macOS releases and older toolchains.
set -euo pipefail

cd "$(dirname "$0")/.."

mkdir -p build
swift Tools/GenerateIcon.swift
iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns

# actool only understands Icon Composer documents in Xcode 26 and later. Keep
# the flat .icns from above when an older toolchain is installed.
rm -rf build/icon-assets
mkdir -p build/icon-assets
xcode_major="$(xcodebuild -version 2>/dev/null | awk '/^Xcode / { split($2, parts, "."); print parts[1] }')"
xcode_major="${xcode_major:-0}"

if xcrun actool \
    --compile build/icon-assets \
    --platform macosx \
    --minimum-deployment-target 14.0 \
    --app-icon AppIcon \
    --output-partial-info-plist build/icon-assets/partial.plist \
    --warnings --errors --notices \
    Packaging/AppIcon.icon > build/icon-assets/actool.log 2>&1 \
    && [[ -f build/icon-assets/Assets.car ]]; then
    cp build/icon-assets/Assets.car build/Assets.car
    echo "Built build/Assets.car and build/AppIcon.icns"
else
    rm -f build/Assets.car
    if [[ "$xcode_major" -lt 26 ]]; then
        echo "Built build/AppIcon.icns (Icon Composer needs Xcode 26 or later)"
    else
        cat build/icon-assets/actool.log >&2
        exit 1
    fi
fi
