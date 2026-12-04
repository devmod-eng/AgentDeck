#!/bin/sh
# Builds a Release AgentDeck.app into ./dist
set -e
cd "$(dirname "$0")/.."
command -v xcodegen >/dev/null && xcodegen generate -q
xcodebuild -project AgentDeck.xcodeproj -scheme AgentDeck -configuration Release \
  -derivedDataPath build build -quiet
rm -rf dist && mkdir dist
cp -R build/Build/Products/Release/AgentDeck.app dist/
echo "Built dist/AgentDeck.app — drag it to /Applications, or: open dist/AgentDeck.app"
