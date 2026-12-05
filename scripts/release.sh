#!/bin/sh
# Builds AgentDeck, packages it as a DMG, and publishes a GitHub release.
# Usage: ./scripts/release.sh            (version from project.yml)
#        ./scripts/release.sh --dmg-only (build the DMG, don't publish)
set -e
cd "$(dirname "$0")/.."

VERSION=$(sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' project.yml)
TAG="v$VERSION"
DMG="dist/AgentDeck-$VERSION.dmg"

./scripts/build.sh

# Stage the app next to an /Applications shortcut so users can drag to install.
STAGE=$(mktemp -d)
cp -R dist/AgentDeck.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "AgentDeck $VERSION" -srcfolder "$STAGE" \
  -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"
echo "Built $DMG"

[ "$1" = "--dmg-only" ] && exit 0

if gh release view "$TAG" >/dev/null 2>&1; then
  gh release upload "$TAG" "$DMG" --clobber
  echo "Updated $DMG on release $TAG"
else
  gh release create "$TAG" "$DMG" --title "AgentDeck $VERSION" --generate-notes
  echo "Published release $TAG"
fi
