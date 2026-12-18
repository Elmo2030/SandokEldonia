#!/bin/bash
# Reproduce Finder extracting and renaming the exported .app, outside the build tree.
set -euo pipefail
ZIP="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
ditto -x -k "$ZIP" "$TMP"
mv "$TMP/IPTVMac.app" "$TMP/SandokEldonia Renamed.app"
APP="$TMP/SandokEldonia Renamed.app"
codesign --verify --strict --deep "$APP"
cd "$TMP"
"$APP/Contents/MacOS/IPTVMac" --selftest-assets
