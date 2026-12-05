#!/bin/zsh
# Builds CPUBar.app into ./build. Pass "install" to copy it to ~/Applications and launch it.
set -euo pipefail
cd "${0:A:h}"

APP=build/CPUBar.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
cp -R Resources "$APP/Contents/Resources"

swiftc -O -swift-version 6 \
    -target arm64-apple-macos14.0 \
    -import-objc-header Sources/HID.h \
    -framework IOKit \
    Sources/*.swift \
    -o "$APP/Contents/MacOS/CPUBar"

codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
    pkill -x CPUBar || true
    mkdir -p ~/Applications
    rm -rf ~/Applications/CPUBar.app
    cp -R "$APP" ~/Applications/
    open ~/Applications/CPUBar.app
    echo "Installed and launched ~/Applications/CPUBar.app"
fi
