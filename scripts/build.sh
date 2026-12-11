#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/Teleport Cam.app"
mkdir -p "$app/Contents/MacOS"
xcrun clang -fobjc-arc -mmacosx-version-min=14.0 -c Sources/DirectOutput.m -o build/DirectOutput.o
xcrun swiftc -import-objc-header Sources/DirectOutput.h build/DirectOutput.o -framework Metal -framework CoreImage -swift-version 5 -O -target "$(uname -m)-apple-macos14.0" -module-cache-path "${TMPDIR:-/tmp}/teleport-module-cache" Sources/*.swift -o "$app/Contents/MacOS/TeleportCam"
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
