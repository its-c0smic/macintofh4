#!/bin/bash
# Builds MacintoFH4.app (ad-hoc signed).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
OUT="$ROOT/build"
APP="$OUT/MacintoFH4.app"
if [ "${BUNDLE_ENGINE:-0}" = "1" ]; then APP="$OUT/MacintoFH4-Engine.app"; fi

command -v swiftc >/dev/null || { echo "swiftc not found: install Xcode command line tools" >&2; exit 1; }

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/patches"

swiftc -O -parse-as-library \
  "$HERE"/Sources/*.swift \
  -o "$APP/Contents/MacOS/MacintoFH4" \
  -framework SwiftUI -framework AppKit -framework Network

cp "$HERE/Info.plist" "$APP/Contents/Info.plist"
cp "$HERE/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$HERE/Resources/hero.jpg" "$APP/Contents/Resources/hero.jpg"
cp "$ROOT/patches/"*.dll "$APP/Contents/Resources/patches/"

# Optional self-contained build: BUNDLE_ENGINE=1 copies the installed Wine
# engine into the app. This is for local use only; the engine is not ours to
# redistribute. Published releases stay slim and use an installed engine.
if [ "${BUNDLE_ENGINE:-0}" = "1" ]; then
  ENGINE_SRC="${ENGINE_PATH:-}"
  if [ -z "$ENGINE_SRC" ]; then
    for candidate in "$HOME/Library/Application Support"/*/engines/*/engine; do
      if [ -x "$candidate/bin/wine" ]; then ENGINE_SRC="$candidate"; break; fi
    done
  fi
  if [ -z "$ENGINE_SRC" ] || [ ! -x "$ENGINE_SRC/bin/wine" ]; then
    echo "BUNDLE_ENGINE=1 but no Wine engine with bin/wine was found" >&2
    exit 1
  fi
  echo "bundling engine: $ENGINE_SRC"
  mkdir -p "$APP/Contents/Resources/engine"
  ditto "$ENGINE_SRC" "$APP/Contents/Resources/engine"
fi

codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "built $APP"
