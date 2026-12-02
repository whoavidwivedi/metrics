#!/bin/bash
# Build one thin binary per architecture and combine them with lipo. SwiftPM's
# multi-arch flag behaves differently across Swift 6.x toolchains; separate
# builds are deterministic and work on both Apple Silicon and Intel hosts.
set -euo pipefail

cd "$(dirname "$0")/.."

config="${1:-release}"
archs="${2:-arm64 x86_64}"
binaries=()

for arch in $archs; do
    echo "Building Metrics ($arch, $config)…"
    swift build -c "$config" --arch "$arch" --scratch-path ".build/$arch"
    binaries+=(".build/$arch/$config/Metrics")
done

mkdir -p .build/universal
/usr/bin/lipo -create "${binaries[@]}" -output .build/universal/Metrics
echo "Built .build/universal/Metrics ($(/usr/bin/lipo -archs .build/universal/Metrics))"
