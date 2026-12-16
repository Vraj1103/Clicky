#!/bin/bash
# Exercise both installation and replacement without using the runner's Applications folder.
set -euo pipefail
cd "$(dirname "$0")/../.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
home="$scratch/Cuefin Test Home"
app="$home/Applications/Cuefin.app"
HOME="$home" ./scripts/install.sh
test -x "$app/Contents/MacOS/Cuefin"
HOME="$home" ./scripts/install.sh
codesign --verify --strict "$app"
"$app/Contents/MacOS/Cuefin" --self-test
mv "$app" "$home/original.app"
mkdir -p "$app/Contents"
touch "$app/Contents/preserve"
if HOME="$home" ./scripts/install.sh; then
    echo "Installer overwrote an unrelated app." >&2
    exit 1
fi
test -f "$app/Contents/preserve"
echo "Install, replacement and name collision checks passed."
