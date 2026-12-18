#!/bin/bash
# Pinned stable official VLCKit archive; checksum from CocoaPods Specs.
set -euo pipefail
cd "$(dirname "$0")/.."
DIR=build/vendor/vlckit-3.7.3
ARCHIVE="$DIR/archive.tar.xz"
mkdir -p "$DIR"
curl --proto '=https' --tlsv1.2 -fsSL --retry 2 -o "$ARCHIVE" https://download.videolan.org/pub/cocoapods/prod/VLCKit-3.7.3-319ed2c0-79128878.tar.xz
echo "019afdae4e2e2d0f3ac325fac8f7ba0af25dca70b9d157df7d60db88e0be8e5d  $ARCHIVE" | shasum -a 256 -c - >&2
tar xf "$ARCHIVE" -C "$DIR"
while IFS= read -r path; do
  if [[ "$path" == */macos*/VLCKit.framework ]] && [ -f "$path/VLCKit" ] && lipo -archs "$path/VLCKit" | grep -qw arm64; then
    printf '%s/%s\n' "$(pwd)" "$path"
    exit 0
  fi
done < <(find "$DIR" -type d -name VLCKit.framework)
echo "No compatible macOS VLCKit framework in official XCFramework" >&2
exit 1
