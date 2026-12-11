#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
xcrun swiftc -swift-version 5 -module-cache-path "${TMPDIR:-/tmp}/teleport-module-cache" Sources/Effects.swift Tests/EffectsTests.swift -o build/EffectsTests
build/EffectsTests
