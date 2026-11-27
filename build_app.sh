#!/bin/zsh
set -euo pipefail

APP_NAME="XenericNotch"
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT_DIR/.build/release"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"
CACHE_DIR="${SWIFTPM_CACHE_DIR:-/tmp/xeneric-cache}"
TMP_DIR="${TMPDIR:-/tmp/xeneric-tmp}"

mkdir -p "$CACHE_DIR" "$TMP_DIR"

echo "Building $APP_NAME in release mode..."
CLANG_MODULE_CACHE_PATH="$CACHE_DIR" \
TMPDIR="$TMP_DIR" \
swift build -c release \
  --disable-sandbox \
  --package-path "$ROOT_DIR" \
  --cache-path "$CACHE_DIR" \
  --config-path "$CACHE_DIR" \
  --security-path "$CACHE_DIR" \
  -Xswiftc -module-cache-path -Xswiftc "$CACHE_DIR" \
  -Xcc -fmodules-cache-path="$CACHE_DIR"

echo "Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BUILD_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

if [ -d "$BUILD_DIR/${APP_NAME}_${APP_NAME}.bundle" ]; then
  cp -R "$BUILD_DIR/${APP_NAME}_${APP_NAME}.bundle" "$APP_BUNDLE/Contents/Resources/"
fi

codesign --force --deep --sign - "$APP_BUNDLE" 2>/dev/null || true

echo "Done! Launch with: open \"$APP_BUNDLE\""
