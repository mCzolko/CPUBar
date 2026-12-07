#!/bin/zsh
# Builds CPUBar.app (with its widget extension) into ./build. Pass "install" to copy it to
# ~/Applications and launch it.
#
# Optional environment:
#   VERSION        sets CFBundleShortVersionString (e.g. 1.2.0)
#   SIGN_IDENTITY  signs with this identity and the hardened runtime instead of ad-hoc
set -euo pipefail
cd "${0:A:h}"

APP=build/CPUBar.app
WIDGET=$APP/Contents/PlugIns/CPUBarWidget.appex
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$WIDGET/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
cp Sources/Widget/Info.plist "$WIDGET/Contents/Info.plist"
if [[ -n "${VERSION:-}" ]]; then
    for plist in "$APP/Contents/Info.plist" "$WIDGET/Contents/Info.plist"; do
        /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$plist"
    done
fi
cp -R Resources "$APP/Contents/Resources"
cp -R Resources "$WIDGET/Contents/Resources"

swiftc -O -swift-version 6 \
    -target arm64-apple-macos14.0 \
    -import-objc-header Sources/HID.h \
    -framework IOKit \
    Sources/*.swift Sources/Shared/*.swift \
    -o "$APP/Contents/MacOS/CPUBar"

swiftc -O -swift-version 6 \
    -target arm64-apple-macos14.0 \
    -parse-as-library -application-extension \
    -Xlinker -e -Xlinker _NSExtensionMain \
    Sources/Widget/*.swift Sources/Shared/*.swift \
    -o "$WIDGET/Contents/MacOS/CPUBarWidget"

# Sign the extension before the app that contains it, each with its own entitlements.
sign() {
    if [[ -n "${SIGN_IDENTITY:-}" ]]; then
        codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" --entitlements "$2" "$1"
    else
        codesign --force --sign - --entitlements "$2" "$1"
    fi
}
sign "$WIDGET" Sources/Widget/CPUBarWidget.entitlements
sign "$APP" CPUBar.entitlements
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
    pkill -x CPUBar || true
    mkdir -p ~/Applications
    rm -rf ~/Applications/CPUBar.app
    cp -R "$APP" ~/Applications/
    open ~/Applications/CPUBar.app
    echo "Installed and launched ~/Applications/CPUBar.app"
fi
