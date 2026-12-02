#!/bin/bash
# Install the latest Metrics release using tools shipped with macOS.
#
# The release is downloaded from GitHub, verified against its SHA-256 manifest,
# installed into an Applications folder, and cleared of the quarantine attribute
# macOS attaches to downloaded apps. No sudo and no system-wide changes.
set -euo pipefail

usage() {
    cat <<'HELP'
Usage: install.sh [options]

  --dry-run                 Download and verify without installing.
  --reinstall               Replace an installed copy even when it is current.
  --quit-running            Quit Metrics without asking before replacing it.
  --no-open                 Install without launching Metrics afterwards.
  --applications-dir=PATH   Install into this Applications directory.
  -h, --help                Show this help.
HELP
}

fail() { echo "Metrics installer: $*" >&2; exit 1; }

repo="whoavidwivedi/metrics"
bundle_id="com.whoavidwivedi.metrics"
app_name="Metrics.app"
applications_dir=""
dry_run=false
reinstall=false
quit_running=false
no_open=false

for arg in "$@"; do
    case "$arg" in
        --dry-run) dry_run=true ;;
        --reinstall) reinstall=true ;;
        --quit-running) quit_running=true ;;
        --no-open) no_open=true ;;
        --applications-dir=/*) applications_dir="${arg#*=}" ;;
        -h|--help) usage; exit 0 ;;
        *) fail "Unknown argument: $arg" ;;
    esac
done

[[ "$(uname -s)" == Darwin ]] || fail "macOS is required."
command -v curl > /dev/null 2>&1 || fail "curl is required."
[[ -x /usr/bin/ditto ]] || fail "ditto is required."

scratch="$(mktemp -d -t metrics-install)"
stage=""
installed=""
backup=""
lock=""

cleanup() {
    local status=$?
    if [[ -n "$backup" && -d "$backup" && ! -e "$installed" ]]; then
        if ! mv "$backup" "$installed"; then
            echo "Previous installation retained at $backup" >&2
            stage=""
        fi
    fi
    [[ -z "$stage" ]] || rm -rf "$stage"
    [[ -z "$lock" ]] || rmdir "$lock" 2>/dev/null || true
    rm -rf "$scratch"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

quit_metrics_if_running() {
    pgrep -ix Metrics > /dev/null || return 0
    echo "Metrics is running. The installer must quit it before replacing the app."
    if ! "$quit_running"; then
        if ! { : < /dev/tty; } 2>/dev/null; then
            fail "Quit Metrics and run the installer again, or pass --quit-running."
        fi
        local answer=""
        printf '%s' "Quit Metrics and continue? [y/N] " > /dev/tty
        if ! read -r answer < /dev/tty; then
            fail "Quit Metrics and run the installer again, or pass --quit-running."
        fi
        [[ "$answer" == y || "$answer" == Y ]] || fail "Installation cancelled."
    fi
    osascript -e 'tell application id "com.whoavidwivedi.metrics" to quit' > /dev/null 2>&1 || true
    local attempt
    for attempt in {1..15}; do
        pgrep -ix Metrics > /dev/null || return 0
        sleep 0.2
    done
    pkill -TERM -x Metrics 2>/dev/null || true
    for attempt in {1..10}; do
        pgrep -ix Metrics > /dev/null || return 0
        sleep 0.2
    done
    pkill -KILL -x Metrics 2>/dev/null || true
    sleep 0.2
    pgrep -ix Metrics > /dev/null && fail "Metrics did not quit. Quit it from the menu bar and try again."
    return 0
}

api="https://api.github.com/repos/$repo/releases/latest"
curl_flags=(-fLsS --connect-timeout 15 --retry 2 --proto '=https' --proto-redir '=https')
headers=(-H 'Accept: application/vnd.github+json')
if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    headers+=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi

echo "Fetching the latest Metrics release..."
curl "${curl_flags[@]}" --max-time 45 "${headers[@]}" "$api" -o "$scratch/release.json" \
    || fail "Could not reach GitHub. Check your connection and try again."
tag="$(/usr/bin/plutil -extract tag_name raw "$scratch/release.json" 2>/dev/null || true)"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Unexpected release tag: $tag"
version="${tag#v}"

# Prefer an existing installation, or the user's Applications folder when this
# account cannot write to /Applications. Never request sudo.
parent=/Applications
if [[ -n "$applications_dir" ]]; then
    parent="$applications_dir"
elif [[ ! -e "$parent/$app_name" && ( -d "$HOME/Applications/$app_name" || ! -w "$parent" ) ]]; then
    parent="$HOME/Applications"
fi
installed="$parent/$app_name"

installed_version=""
if [[ -d "$installed" && ! -L "$installed" && -f "$installed/Contents/Info.plist" ]]; then
    installed_version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$installed/Contents/Info.plist" 2>/dev/null || true)"
fi
if [[ "$installed_version" == "$version" && "$reinstall" != true && "$dry_run" != true ]]; then
    if /usr/bin/codesign --verify --deep --strict -R="identifier \"$bundle_id\"" "$installed" > /dev/null 2>&1; then
        echo "Metrics $version is already installed at $installed."
        exit 0
    fi
    echo "The installed copy of Metrics $version failed verification. Reinstalling."
fi

asset_count="$(/usr/bin/plutil -extract assets raw "$scratch/release.json" 2>/dev/null || true)"
[[ "$asset_count" =~ ^[0-9]+$ ]] || fail "The release metadata is missing its assets."

has_asset() {
    local wanted_name="$1" wanted_url="$2" index name url
    for ((index = 0; index < asset_count; index++)); do
        name="$(/usr/bin/plutil -extract "assets.$index.name" raw "$scratch/release.json" 2>/dev/null || true)"
        url="$(/usr/bin/plutil -extract "assets.$index.browser_download_url" raw "$scratch/release.json" 2>/dev/null || true)"
        if [[ "$name" == "$wanted_name" && "$url" == "$wanted_url" ]]; then
            return 0
        fi
    done
    return 1
}

archive="Metrics-$tag-macOS.zip"
for name in "$archive" SHA256SUMS.txt; do
    url="https://github.com/$repo/releases/download/$tag/$name"
    has_asset "$name" "$url" || fail "Release $tag is missing $name."
    limits=(--max-time 45 --retry-max-time 90)
    if [[ "$name" == "$archive" ]]; then
        limits=(--max-time 300 --retry-max-time 600)
    fi
    curl "${curl_flags[@]}" "${limits[@]}" "$url" -o "$scratch/$name" \
        || fail "Could not download $name from GitHub."
done

expected="$(awk -v file="$archive" 'NF == 2 && ($2 == file || $2 == "*" file) {print tolower($1)}' "$scratch/SHA256SUMS.txt")"
[[ "$expected" =~ ^[0-9a-f]{64}$ ]] || fail "Missing or ambiguous SHA-256 for $archive."
actual="$(shasum -a 256 "$scratch/$archive")"
[[ "${actual%% *}" == "$expected" ]] || fail "The release archive failed SHA-256 verification."

/usr/bin/ditto -xk "$scratch/$archive" "$scratch/extracted"
app="$scratch/extracted/$app_name"
plist="$app/Contents/Info.plist"
[[ -d "$app" && ! -L "$app" && -f "$plist" ]] || fail "The archive is missing $app_name."
[[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$plist")" == "$bundle_id" ]] \
    || fail "Incorrect bundle identifier."
[[ "$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$plist")" == "$version" ]] \
    || fail "Bundle version does not match release $tag."
exe="$(/usr/bin/plutil -extract CFBundleExecutable raw "$plist")"
[[ -x "$app/Contents/MacOS/$exe" ]] || fail "The app executable is missing."
/usr/bin/codesign --verify --deep --strict -R="identifier \"$bundle_id\"" "$app" \
    || fail "The Metrics code signature is invalid."

echo "Verified Metrics $version ($archive)."
if "$dry_run"; then
    exit 0
fi

mkdir -p "$parent" 2>/dev/null || true
[[ -w "$parent" ]] || fail "Cannot write to $parent. Pass --applications-dir=PATH."
mkdir "$parent/.metrics-install.lock" 2>/dev/null \
    || fail "Another installation is active, or $parent is read-only."
lock="$parent/.metrics-install.lock"

if [[ -e "$installed" || -L "$installed" ]]; then
    [[ -d "$installed" && ! -L "$installed" ]] || fail "The existing destination is not an app bundle."
    existing_id="$(/usr/bin/plutil -extract CFBundleIdentifier raw "$installed/Contents/Info.plist" 2>/dev/null || true)"
    [[ "$existing_id" == "$bundle_id" ]] || fail "The existing destination is not a Metrics installation."
fi

quit_metrics_if_running
if [[ -n "$installed_version" && "$installed_version" != "$version" ]]; then
    echo "Updating Metrics $installed_version to $version."
fi

stage="$(mktemp -d "$parent/.metrics-install.XXXXXXXX")"
/usr/bin/ditto "$app" "$stage/$app_name"
/usr/bin/codesign --verify --deep --strict "$stage/$app_name"
# Clear the quarantine flag before and after the move so the ad-hoc signed app
# opens normally the first time. This is scoped to this bundle only.
/usr/bin/xattr -dr com.apple.quarantine "$stage/$app_name" 2>/dev/null || true

if [[ -e "$installed" ]]; then
    backup="$stage/previous.app"
    mv "$installed" "$backup"
fi
mv "$stage/$app_name" "$installed"
if ! /usr/bin/xattr -dr com.apple.quarantine "$installed" 2>/dev/null; then
    echo "Warning: could not clear the quarantine attribute automatically." >&2
fi

echo "Installed Metrics $version at $installed."
if ! "$no_open"; then
    open "$installed" || echo "Open Metrics from Finder to finish first launch." >&2
fi
