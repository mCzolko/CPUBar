#!/bin/zsh
# Publishes a release from this Mac instead of the Release workflow, for when GitHub has no
# macOS runner free: builds the pushed tag with its own scripts/release.sh, creates the GitHub
# release and updates the Homebrew tap. Cancel the tag's workflow run first.
#
# Usage: scripts/publish.sh 1.2.0
#
# Needs the Developer ID certificate in the keychain, `gh` logged in, and in
# ~/.config/cpubar-signing (or $CPUBAR_SIGNING):
#   AuthKey_<key id>.p8, notary-key-id.txt, notary-issuer-id.txt   App Store Connect API key
#   homebrew-tap-deploy                                            deploy key of homebrew-tap
set -euo pipefail
cd "${0:A:h}/.."

export VERSION=${1:?"usage: scripts/publish.sh <version>"}
TAG=v$VERSION
REPO=mCzolko/CPUBar
SIGNING=${CPUBAR_SIGNING:-$HOME/.config/cpubar-signing}

export SIGN_IDENTITY="Developer ID Application: Decosoft s.r.o. (4L3Y4WJU6R)"
export NOTARY_KEY_ID=$(<"$SIGNING/notary-key-id.txt")
export NOTARY_ISSUER_ID=$(<"$SIGNING/notary-issuer-id.txt")
export NOTARY_KEY_PATH=$SIGNING/AuthKey_$NOTARY_KEY_ID.p8

pushed=$(gh api "repos/$REPO/commits/$TAG" --jq .sha)
if [[ "$pushed" != "$(git rev-parse "$TAG^{commit}")" ]]; then
    echo "$TAG here differs from $TAG on GitHub" >&2
    exit 1
fi
if gh release view "$TAG" --repo "$REPO" > /dev/null 2>&1; then
    echo "$TAG is already released" >&2
    exit 1
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Build exactly what's tagged, whatever the working copy looks like.
mkdir "$WORK/source"
git archive "$TAG" | tar -x -C "$WORK/source"
"$WORK/source/scripts/release.sh"
DMG=$WORK/source/build/CPUBar-$VERSION.dmg

gh release create "$TAG" "$DMG" --repo "$REPO" --verify-tag --title "CPUBar $VERSION" --generate-notes

SHA=$(shasum -a 256 "$DMG" | cut -d ' ' -f 1)
export GIT_SSH_COMMAND="ssh -i ${(q)SIGNING}/homebrew-tap-deploy -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"
git clone -q --depth 1 git@github.com:mCzolko/homebrew-tap.git "$WORK/tap"
sed -i '' -E \
    -e "s/^  version \".*\"/  version \"$VERSION\"/" \
    -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" \
    "$WORK/tap/Casks/cpubar.rb"
git -C "$WORK/tap" diff
git -C "$WORK/tap" commit -qam "cpubar $VERSION"
git -C "$WORK/tap" push -q
echo "Published $TAG"
