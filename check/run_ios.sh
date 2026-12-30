#!/usr/bin/env bash
# Runs dist/draw-ios-arm64-simulator in the first iPhone simulator that this Mac has.
set -euo pipefail
cd "$(dirname "$0")/.."
phone=$(xcrun simctl list devices available | grep iPhone | grep -oE '[0-9A-F-]{36}' | head -1 || true)
[ -n "$phone" ] || { echo "no iPhone simulator here"; exit 1; }
xcrun simctl bootstatus "$phone" -b > /dev/null
xcrun simctl spawn "$phone" "$PWD/dist/draw-ios-arm64-simulator"
