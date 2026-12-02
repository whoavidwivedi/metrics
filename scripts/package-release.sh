#!/bin/bash
# Build the distributable ZIP and checksum manifest for a Metrics release.
set -euo pipefail

cd "$(dirname "$0")/.."

app="${1:-build/Metrics.app}"
version="${2:-}"
out="${3:-dist}"
bundle_id="com.whoavidwivedi.metrics"

[[ -d "$app" ]] || { echo "package-release: missing $app" >&2; exit 1; }
if [[ -z "$version" ]]; then
    version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
fi
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?$ ]] \
    || { echo "package-release: invalid version $version" >&2; exit 1; }

actual_id="$(/usr/bin/plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")"
[[ "$actual_id" == "$bundle_id" ]] \
    || { echo "package-release: unexpected bundle identifier $actual_id" >&2; exit 1; }

actual_version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
[[ "$actual_version" == "$version" ]] \
    || { echo "package-release: bundle version $actual_version does not match $version" >&2; exit 1; }

exe="$(/usr/bin/plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")"
/usr/bin/lipo "$app/Contents/MacOS/$exe" -verify_arch arm64
/usr/bin/lipo "$app/Contents/MacOS/$exe" -verify_arch x86_64
/usr/bin/codesign --verify --deep --strict "$app"

mkdir -p "$out"
archive="Metrics-v$version-macOS.zip"
rm -f "$out/$archive" "$out/SHA256SUMS.txt"

/usr/bin/ditto -c -k --keepParent "$app" "$out/$archive"
cp scripts/install.sh "$out/Metrics-install.command"
chmod +x "$out/Metrics-install.command"
(cd "$out" && shasum -a 256 "$archive" > SHA256SUMS.txt)

echo "Packaged $out/$archive"
