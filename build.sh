#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="UnminimizeWindows"
BUILD_DIR="build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"   # override: SIGN_IDENTITY="Your Cert Name" ./build.sh

rm -rf "$BUILD_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS"

swiftc -O \
    Sources/Logger.swift \
    Sources/Unminimizer.swift \
    Sources/AppDelegate.swift \
    Sources/main.swift \
    -o "$APP_BUNDLE/Contents/MacOS/$APP_NAME" \
    -framework Cocoa \
    -framework ApplicationServices

cp Info.plist "$APP_BUNDLE/Contents/Info.plist"

codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

echo "Built $APP_BUNDLE"
echo "Install: cp -R \"$APP_BUNDLE\" /Applications/"
