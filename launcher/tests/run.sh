#!/bin/bash
# Builds and runs the test harnesses (no XCTest needed).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
OUT="$ROOT/build"
mkdir -p "$OUT"

echo "== installer =="
swiftc -O "$HERE/../Sources/Installer.swift" "$HERE/main.swift" -o "$OUT/installer-tests"
"$OUT/installer-tests"

echo
echo "== steam ownership =="
swiftc -O "$HERE/../Sources/SteamOwnership.swift" "$HERE/ownership/main.swift" -o "$OUT/ownership-tests"
"$OUT/ownership-tests"
