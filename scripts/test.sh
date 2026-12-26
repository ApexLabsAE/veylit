#!/bin/zsh
# Build the library once, then link each suite as a separate test process.
# Pass test names as arguments to run a subset. No live devices required.
set -euo pipefail
setopt extendedglob
cd "$(dirname "$0")/.."
mkdir -p build/cache
TEST_DIR=$(mktemp -d "$PWD/build/tests.XXXXXX")
trap 'rm -rf "$TEST_DIR"' EXIT
SOURCES=(src/*.swift~src/main.swift)
FLAGS=(-swift-version 5 -module-cache-path "$PWD/build/cache" -target "$(uname -m)-apple-macosx14.0")
SUITES=(SecurityTests NotesTests ShelfTests ActivitiesTests RecentTests LightTests SpacesTests SecondPlayerTests DropTests QuickShareTests)
# GlassTests measures the island on the actual display. Run it explicitly.
if (( $# )); then SUITES=("$@"); fi

echo "==> Building test module"
xcrun swiftc "$FLAGS[@]" -O -whole-module-optimization -num-threads 4 -parse-as-library -enable-testing -module-name Veylit \
  -emit-module -emit-module-path "$TEST_DIR/Veylit.swiftmodule" -emit-library -static \
  -o "$TEST_DIR/libVeylit.a" "$SOURCES[@]"
failed=0
for t in "$SUITES[@]"; do
  [[ "$t" == [A-Za-z]##Tests && -f "tests/$t.swift" ]] || { echo "Unknown test name: $t"; exit 1; }
  echo "==> $t"
  mkdir -p "$TEST_DIR/$t"
  { echo '@testable import Veylit'; cat "tests/$t.swift"; } > "$TEST_DIR/$t/main.swift"
  if ! xcrun swiftc "$FLAGS[@]" -O -I "$TEST_DIR" -L "$TEST_DIR" -lVeylit \
    "$TEST_DIR/$t/main.swift" -o "$TEST_DIR/$t/VeylitLocal$t"; then
    failed=1
    continue
  fi
  "$TEST_DIR/$t/VeylitLocal$t" || failed=1
done
exit "$failed"
