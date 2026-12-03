#!/bin/sh
# Builds Energie.app (agent + desktop widget), signed with the identity
# certificate from Local.xcconfig, and installs it to ~/Applications.
set -e
cd "$(dirname "$0")"
xcodegen generate
xcodebuild -quiet -project Energie.xcodeproj -scheme Energie -configuration Release \
  -derivedDataPath build ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build
APP=build/Build/Products/Release/Energie.app
codesign --verify --deep --strict "$APP"
pkill -x Energie 2>/dev/null || true
rm -rf ~/Applications/Energie.app && cp -R "$APP" ~/Applications/
open ~/Applications/Energie.app
echo "installed ~/Applications/Energie.app"
