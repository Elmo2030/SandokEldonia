#!/bin/bash
# Wrapper for `swift` on a machine with only Command Line Tools.
# The macOS 27 SDK declares SwiftUI's @State/@Environment/... as macros whose plugin ships only with Xcode,
# so SwiftUI code does not compile against it. The 26.5 SDK (also in the CLT) does not have that problem.
# Usage: scripts/swift.sh build | test | run IPTVMac ...
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
[ -d "$SDK" ] && export SDKROOT="$SDK"
# Homebrew tools (pkg-config, mpv) for the libmpv system library target.
export PATH="/opt/homebrew/bin:$PATH"
export PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
# Homebrew kegs need not be linked into the global prefix (e.g. on CI).
# SwiftPM can also miss pkg-config metadata under a selected Xcode SDK.
# Supply the C include and linker search paths explicitly for the installed keg.
if command -v brew >/dev/null 2>&1; then
  MPV_PREFIX="$(brew --prefix mpv 2>/dev/null || true)"
  if [ -n "$MPV_PREFIX" ] && [ -f "$MPV_PREFIX/include/mpv/client.h" ] && [ -f "$MPV_PREFIX/lib/libmpv.dylib" ]; then
    export PKG_CONFIG_PATH="$MPV_PREFIX/lib/pkgconfig:$PKG_CONFIG_PATH"
    case "${1:-}" in
      build|test|run)
        COMMAND="$1"; shift
        exec swift "$COMMAND" -Xcc "-I$MPV_PREFIX/include" -Xlinker "-L$MPV_PREFIX/lib" "$@"
        ;;
    esac
  fi
fi
exec swift "$@"
