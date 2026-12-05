#!/bin/zsh
# Builds CPUBar.app into ./build. Pass "install" to copy it to ~/Applications and launch it.
#
# Optional environment:
#   VERSION        sets CFBundleShortVersionString (e.g. 1.2.0)
#   SIGN_IDENTITY  signs with this identity and the hardened runtime instead of ad-hoc
set -euo pipefail
cd "${0:A:h}"

APP=build/CPUBar.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
if [[ -n "${VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
fi
cp -R Resources "$APP/Contents/Resources"

swiftc -O -swift-version 6 \
    -target arm64-apple-macos14.0 \
    -import-objc-header Sources/HID.h \
    -framework IOKit \
    Sources/*.swift \
    -o "$APP/Contents/MacOS/CPUBar"

if [[ -n "${SIGN_IDENTITY:-}" ]]; then
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
    codesign --force --sign - "$APP"
fi
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
    pkill -x CPUBar || true
    mkdir -p ~/Applications
    rm -rf ~/Applications/CPUBar.app
    cp -R "$APP" ~/Applications/
    open ~/Applications/CPUBar.app
    echo "Installed and launched ~/Applications/CPUBar.app"
fi
