#!/bin/zsh
# Builds a signed, notarized and stapled build/CPUBar-<version>.dmg.
#
# Required environment:
#   VERSION            release version, e.g. 1.0.0
#   SIGN_IDENTITY      "Developer ID Application: …" identity in the keychain
#   NOTARY_KEY_PATH    App Store Connect API key (.p8)
#   NOTARY_KEY_ID      its Key ID
#   NOTARY_ISSUER_ID   its Issuer ID
set -euo pipefail
cd "${0:A:h}/.."

: "${VERSION:?}" "${SIGN_IDENTITY:?}" "${NOTARY_KEY_PATH:?}" "${NOTARY_KEY_ID:?}" "${NOTARY_ISSUER_ID:?}"
notarize() {
    xcrun notarytool submit "$1" --wait \
        --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID"
}

APP=build/CPUBar.app
DMG=build/CPUBar-$VERSION.dmg

./build.sh

# Notarize the app itself first so the ticket can be stapled to it; it then
# opens without a network check even after being copied out of the DMG.
ditto -c -k --keepParent "$APP" build/CPUBar.zip
notarize build/CPUBar.zip
xcrun stapler staple "$APP"
rm build/CPUBar.zip

STAGING=$(mktemp -d)
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
rm -f "$DMG"
hdiutil create -volname CPUBar -srcfolder "$STAGING" -fs HFS+ -format UDZO "$DMG"
rm -rf "$STAGING"

codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
notarize "$DMG"
xcrun stapler staple "$DMG"

spctl --assess --type open --context context:primary-signature --verbose "$DMG"
echo "Released $DMG"
