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
cleanup_installation() {
    if [[ -e "$stage/old.app" && ! -e "$target/Cuefin.app" ]]; then
        if ! mv "$stage/old.app" "$target/Cuefin.app"; then
            echo "Could not restore the previous app. It remains in $stage/old.app." >&2
            return 1
        fi
    fi
    rm -rf "$stage"
}
trap cleanup_installation EXIT
ditto "$app" "$stage/Cuefin.app"
codesign --verify --strict "$stage/Cuefin.app"
if [[ -e "$target/Cuefin.app" ]]; then mv "$target/Cuefin.app" "$stage/old.app"; fi
mv "$stage/Cuefin.app" "$target/Cuefin.app"
echo "Installed $target/Cuefin.app. Use 'open ~/Applications/Cuefin.app' to launch."
