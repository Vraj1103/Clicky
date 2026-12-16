#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="dist/Cuefin.app"
target="$HOME/Applications"
mkdir -p "$target"
codesign --verify --strict "$app"
if pgrep -x -u "$(id -u)" Cuefin >/dev/null; then
    echo "Quit Cuefin via its menu-bar menu before installing." >&2
    exit 1
fi
if [[ -e "$target/Cuefin.app" || -L "$target/Cuefin.app" ]]; then
    if [[ -L "$target/Cuefin.app" || "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$target/Cuefin.app/Contents/Info.plist")" != "io.github.vraj1103.Cuefin" ]]; then
        echo "Another app already has this name in ~/Applications. Install Cuefin manually." >&2
        exit 1
    fi
fi
stage="$(mktemp -d "$target/.cuefin-install.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/Cuefin.app"
codesign --verify --strict "$stage/Cuefin.app"
if [[ -e "$target/Cuefin.app" ]]; then mv "$target/Cuefin.app" "$stage/old.app"; fi
if ! mv "$stage/Cuefin.app" "$target/Cuefin.app"; then
    if [[ -e "$stage/old.app" ]]; then mv "$stage/old.app" "$target/Cuefin.app"; fi
    exit 1
fi
echo "Installed $target/Cuefin.app. Use 'open ~/Applications/Cuefin.app' to launch."
