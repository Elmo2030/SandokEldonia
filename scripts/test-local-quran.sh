#!/bin/bash
# Run from a disposable clone on an Apple Silicon Mac. No application is installed or opened.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/homebrew/bin:$PATH"
if [ "$(uname -s)" != Darwin ] || [ "$(uname -m)" != arm64 ]; then
  echo 'This native test requires an Apple Silicon Mac.' >&2; exit 1
fi
case "${1:-}" in
  '') ALL=0 ;;
  --all-engines) ALL=1 ;;
  *) echo "Usage: $0 [--all-engines]" >&2; exit 2 ;;
esac
[ "$(cat VERSION)" = 1.4.0 ] || { echo 'Run this in the separate 1.4 preview checkout.' >&2; exit 1; }
command -v swift >/dev/null && command -v brew >/dev/null && command -v pkg-config >/dev/null || {
  echo 'Existing Swift, Homebrew, mpv and pkgconf are required. No dependencies were installed.' >&2; exit 1;
}
MPV_PREFIX="$(brew --prefix mpv 2>/dev/null || true)"
[ -n "$MPV_PREFIX" ] && [ -f "$MPV_PREFIX/include/mpv/client.h" ] && [ -f "$MPV_PREFIX/lib/libmpv.dylib" ] || {
  echo "Homebrew MPV headers/library missing. No dependencies were installed." >&2; exit 1;
}
# Avoid inheriting build-override variables from a previous experiment.
unset IPTVMAC_OUT_DIR IPTVMAC_VLCKIT_FRAMEWORK IPTVMAC_USE_BREW_MPV IPTVMAC_SWIFT_ARGS IPTVMAC_SKIP_SIGN IPTVMAC_SIGN_IDENTITY IPTVMAC_HARDENED IPTVMAC_VERSION IPTVMAC_BUILD_NUMBER
mkdir -p build/local-quran-tests
LOG="$PWD/build/local-quran-tests/report-$(date +%Y%m%d-%H%M%S).log"
# Keep the whole result, including errors, in this checkout.
exec > >(tee "$LOG") 2>&1
trap 'rc=$?; echo "Exit: $rc | Report: $LOG"' EXIT
printf 'Commit: %s\n' "$(git rev-parse HEAD)"
sw_vers
swift --version
printf '\n=== Full Swift build and unit tests ===\n'
./scripts/swift.sh build
./scripts/swift.sh test
printf '\n=== Bundled MPV app and Quran audio diagnostics ===\n'
IPTVMAC_OUT_DIR=build/local-quran-tests/bundled ./scripts/make-app.sh
check_bundle() {
  local dir="$1"; local app="$dir/IPTVMac.app"; local exe="$app/Contents/MacOS/IPTVMac"
  codesign --verify --strict --deep "$app" &&
  "$exe" --selftest &&
  "$exe" --selftest-quran &&
  ditto -c -k --keepParent "$app" "$dir/relocation.zip" &&
  bash scripts/test-relocated-app.sh "$dir/relocation.zip"
}
check_bundle build/local-quran-tests/bundled
printf '\nBundled MPV, Quran audio and assets: PASS\n'
result=0
if [ "$ALL" = 1 ]; then
  printf '\n=== Modern MPV preview ===\n'
  if ! command -v dylibbundler >/dev/null; then
    echo 'Modern MPV: NOT RUN (dylibbundler is not installed)'; result=1
  elif IPTVMAC_USE_BREW_MPV=1 IPTVMAC_OUT_DIR=build/local-quran-tests/modern ./scripts/make-app.sh &&
       check_bundle build/local-quran-tests/modern; then
    echo 'Modern MPV: PASS'
  else
    echo 'Modern MPV: FAIL'; result=1
  fi
  printf '\n=== VLC preview ===\n'
  if VLC_FRAMEWORK="$(bash scripts/fetch-vlckit-preview.sh)" &&
     IPTVMAC_VLCKIT_FRAMEWORK="$VLC_FRAMEWORK" IPTVMAC_OUT_DIR=build/local-quran-tests/dual ./scripts/make-app.sh &&
     check_bundle build/local-quran-tests/dual &&
     build/local-quran-tests/dual/IPTVMac.app/Contents/MacOS/IPTVMac --selftest-vlc; then
    echo 'VLC: PASS'
  else
    echo 'VLC: FAIL'; result=1
  fi
else
  echo 'Modern MPV and VLC: NOT RUN (use --all-engines).'
fi
printf '\nNo GUI, IPTV account or live radio stream was tested. No installed app was replaced.\n'
exit "$result"
