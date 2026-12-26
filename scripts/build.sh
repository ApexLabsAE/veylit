#!/bin/zsh
# Native build for the current Mac. No downloads, installer, or Gatekeeper changes.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
BUILD="$ROOT/build"
ADAPTER="$ROOT/third_party/mediaremote-adapter"
PIN=14eed9389241d06e29f7326c19e9ebc6ec8a5f36
if [[ ! -f "$ADAPTER/bin/mediaremote-adapter.pl" || "$(git -C "$ADAPTER" rev-parse HEAD)" != "$PIN" || -n "$(git -C "$ADAPTER" status --porcelain)" ]]; then
  echo "Expected a clean mediaremote-adapter checkout at $PIN. See README.md." >&2
  exit 1
fi
ARCH=$(uname -m)
TARGET="$ARCH-apple-macosx14.0"
mkdir -p "$BUILD/cache"
# Cloud-synced folders can attach Finder metadata to app bundles during signing.
# Build and sign in a private temporary directory before copying the finished app.
STAGE=$(mktemp -d "${TMPDIR:-/tmp}/veylit-local.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Veylit Local.app"
FW="$APP/Contents/Frameworks/MediaRemoteAdapter.framework"
VER="$FW/Versions/A"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$VER/Resources"

echo "==> Building the pinned media helper"
xcrun clang -O2 -arch "$ARCH" -mmacosx-version-min=14.0 -dynamiclib -fobjc-arc -fvisibility=default \
  -I"$ADAPTER/include" -I"$ADAPTER/src" "$ADAPTER"/src/adapter/{env,get,globals,keys,now_playing,repeat,seek,send,shuffle,speed,stream}.m \
  "$ADAPTER"/src/private/MediaRemote.m "$ADAPTER"/src/utility/{Debounce,helpers}.m \
  -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
  -install_name '@rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter' -o "$VER/MediaRemoteAdapter"
cp "$ROOT/assets/MediaRemoteAdapter-Info.plist" "$VER/Resources/Info.plist"
ln -s A "$FW/Versions/Current"
ln -s Versions/Current/MediaRemoteAdapter "$FW/MediaRemoteAdapter"
ln -s Versions/Current/Resources "$FW/Resources"
cp "$ADAPTER/bin/mediaremote-adapter.pl" "$APP/Contents/Resources/"

# Recent Xcode versions discover Shortcuts from Swift constant metadata.
INTENT_FLAGS=()
if xcrun --find appintentsmetadataprocessor >/dev/null 2>&1; then
  echo '["AppIntent","AppShortcutsProvider","AppEntity","AppEnum","AppShortcut"]' > "$STAGE/protocols.json"
  INTENT_FLAGS=(-const-gather-protocols-list "$STAGE/protocols.json" -emit-const-values-path "$STAGE/Intents.swiftconstvalues")
fi
echo "==> Compiling Veylit Local for $ARCH"
xcrun swiftc -O -whole-module-optimization -num-threads 4 -swift-version 5 -module-name Veylit \
  -module-cache-path "$BUILD/cache" -target "$TARGET" "$INTENT_FLAGS[@]" \
  -o "$APP/Contents/MacOS/Veylit" "$ROOT"/src/*.swift

echo "==> Generating app icon"
ICONSET="$STAGE/AppIcon.iconset"
mkdir -p "$ICONSET"
# assets/AppIcon.png is the 1024px master (made from AppIcon-source.png by scripts/prepare_icon.swift).
for spec in 16:icon_16x16 32:icon_16x16@2x 32:icon_32x32 64:icon_32x32@2x 128:icon_128x128 256:icon_128x128@2x 256:icon_256x256 512:icon_256x256@2x 512:icon_512x512 1024:icon_512x512@2x; do
  sips -z ${spec%%:*} ${spec%%:*} "$ROOT/assets/AppIcon.png" --out "$ICONSET/${spec##*:}.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "==> Writing Info.plist"
cp "$ROOT/assets/Info.plist" "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"

cp "$ADAPTER/LICENSE" "$APP/Contents/Resources/MediaRemoteAdapter-LICENSE"
cp "$ROOT/third_party/skylight-reference/LICENSE" "$APP/Contents/Resources/SkyLightWindow-LICENSE"
cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"

if (( ${#INTENT_FLAGS[@]} )); then
  echo "==> App Intents metadata"
  print -l "$ROOT"/src/*.swift > "$STAGE/sources.txt"
  print -r -- "$STAGE/Intents.swiftconstvalues" > "$STAGE/metadata.txt"
  xcrun appintentsmetadataprocessor --module-name Veylit --platform-family macOS \
    --deployment-target 14.0 --target-triple "$TARGET" --xcode-version "$(xcodebuild -version | awk '/Build version/ {print $3}')" \
    --sdk-root "$(xcrun --show-sdk-path)" --toolchain-dir "$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain" \
    --output "$APP/Contents/Resources" --source-file-list "$STAGE/sources.txt" --swift-const-vals-list "$STAGE/metadata.txt"
fi

echo "==> Signing and verifying Hardened Runtime"
IDENTITY="${VEYLIT_SIGN_IDENTITY:--}"
STAMP=--timestamp=none
if [[ "$IDENTITY" != "-" ]]; then
  [[ "$IDENTITY" == "Developer ID Application: "* ]] || { echo "Use a Developer ID Application identity." >&2; exit 1; }
  STAMP=--timestamp
fi
codesign --force --options runtime --sign "$IDENTITY" "$STAMP" "$FW"
codesign --force --options runtime --entitlements "$ROOT/assets/Veylit.entitlements" --sign "$IDENTITY" "$STAMP" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

# Package the verified bytes before a file provider can add Finder metadata.
mkdir "$STAGE/image"
mv "$APP" "$STAGE/image/"
cp "$ROOT/docs/GETTING-STARTED.md" "$STAGE/image/Getting Started.md"
ln -s /Applications "$STAGE/image/Applications"
IMAGE="$STAGE/Veylit Local.dmg"
hdiutil create -quiet -volname "Veylit Local" -srcfolder "$STAGE/image" -format UDZO "$IMAGE"
hdiutil verify -quiet "$IMAGE"
mv -f "$IMAGE" "$BUILD/Veylit Local.dmg"
echo "Built $BUILD/Veylit Local.dmg"
