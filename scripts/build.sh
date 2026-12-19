#!/bin/bash
# Build in a private staging area. A failed build leaves the previous app in place.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
    echo "The app requires macOS. Use 'make test' to run portable tests on Linux." >&2
    exit 1
fi

native="$(uname -m)"
case "${1:-}" in
    "") archs=("$native"); target="$native" ;;
    --universal) archs=(arm64 x86_64); target=universal ;;
    *) echo "Usage: $0 [--universal]" >&2; exit 2 ;;
esac
identity="${CODE_SIGN_IDENTITY:--}"
if [[ -n "${NOTARY_PROFILE:-}" && "$identity" == "-" ]]; then
    echo "Notarization needs a Developer ID Application identity in CODE_SIGN_IDENTITY." >&2
    exit 1
fi

mkdir -p dist
stage="$(mktemp -d "$PWD/dist/.stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Cuefin.app"
binary="$app/Contents/MacOS/Cuefin"
resources="$app/Contents/Resources"
icons="$stage/Cuefin.iconset"
archive="Cuefin-macOS-$target.zip"
mkdir -p "$resources" "$app/Contents/MacOS" "$icons"
plutil -lint Resources/Info.plist Resources/Cuefin.entitlements
cp Resources/Info.plist "$app/Contents/"
cp LICENSE "$resources/"
cp -R Sources/Cuefin/Illustrations "$resources/"
cp Tests/Fixtures/endeavour.jpg "$resources/Illustrations/"

slices=()
for arch in "${archs[@]}"; do
    swift build -c release --arch "$arch" --product Cuefin
    slice="$(swift build -c release --arch "$arch" --show-bin-path)/Cuefin"
    lipo "$slice" -verify_arch "$arch"
    slices+=("$slice")
    if [[ "$arch" == "$native" ]]; then
        "$slice" --render-icon "$stage/art.png"
    fi
done

if [[ "$target" == universal ]]; then
    lipo -create "${slices[@]}" -output "$binary"
else
    cp "${slices[0]}" "$binary"
fi
chmod 755 "$binary"
lipo "$binary" -verify_arch "${archs[@]}"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$stage/art.png" --out "$icons/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size*2))" "$((size*2))" "$stage/art.png" --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns -o "$resources/Cuefin.icns" "$icons"

sign_opts=(--force --sign "$identity" --options runtime --entitlements Resources/Cuefin.entitlements)
if [[ "$identity" != "-" ]]; then sign_opts+=(--timestamp); fi
codesign "${sign_opts[@]}" "$app"
codesign --verify --strict --verbose=2 "$app"
"$binary" --self-test

pack() { ditto -c -k --sequesterRsrc --keepParent "$app" "$stage/$archive"; }
pack
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$stage/$archive" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute --verbose "$app"
    rm "$stage/$archive"
    pack
fi
(
    cd "$stage"
    shasum -a 256 "$archive" > "$archive.sha256"
    shasum -a 256 -c "$archive.sha256"
    ditto -x -k "$archive" unpacked
    codesign --verify --strict unpacked/Cuefin.app
    unpacked/Cuefin.app/Contents/MacOS/Cuefin --self-test
)
if [[ -e dist/Cuefin.app ]]; then mv dist/Cuefin.app "$stage/previous.app"; fi
mv "$app" "$stage/$archive" "$stage/$archive.sha256" dist/
echo "Built dist/Cuefin.app and dist/$archive"
if [[ "$identity" == "-" ]]; then echo "Signed locally for development. No Apple notarization."; fi
