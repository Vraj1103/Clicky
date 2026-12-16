#!/bin/bash
# Diagnostics do not read user preferences, Keychain, transcripts or environment variables.
set -eu
cd "$(dirname "$0")/.."
uname -sm
if [[ "$(uname -s)" == Darwin ]]; then
    sw_vers -productVersion
    xcode-select -p
    xcrun --sdk macosx --show-sdk-version
fi
swift --version
python3 --version
if [[ -d dist/Cuefin.app && "$(uname -s)" == Darwin ]]; then
    lipo -archs dist/Cuefin.app/Contents/MacOS/Cuefin
    codesign --verify --strict dist/Cuefin.app
    dist/Cuefin.app/Contents/MacOS/Cuefin --self-test
fi
