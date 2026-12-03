#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-1.0.0}"
BUILD_DIR="$ROOT_DIR/dist"
APP_NAME="Strata"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"

cd "$ROOT_DIR"

DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
if [[ "$DEV_DIR" != *"Xcode.app"* ]]; then
  if [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
  elif [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX15.2.sdk" ]]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX15.2.sdk"
  fi
fi

echo "==> Building release binary..."
"$ROOT_DIR/scripts/build.sh" release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/$APP_NAME"
BUNDLE_RES="$BIN_DIR/Strata_StrataApp.bundle"

if [[ ! -f "$BIN_PATH" ]]; then
  echo "Error: compiled binary not found at $BIN_PATH"
  exit 1
fi

echo "==> Assembling ${APP_NAME}.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# Copy SwiftPM resource bundle if generated
if [[ -d "$BUNDLE_RES" ]]; then
  cp -R "$BUNDLE_RES" "$APP_BUNDLE/Contents/Resources/"
fi

# Generate AppIcon.icns from AppIcon.appiconset using iconutil
TMP_ICONSET="$BUILD_DIR/AppIcon.iconset"
rm -rf "$TMP_ICONSET"
cp -R "$ROOT_DIR/Strata/Assets.xcassets/AppIcon.appiconset" "$TMP_ICONSET"
rm -f "$TMP_ICONSET/Contents.json"
iconutil -c icns "$TMP_ICONSET" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
rm -rf "$TMP_ICONSET"

# Stamp Info.plist with version
sed "s|<string>1.0.0</string>|<string>${VERSION}</string>|g" "$ROOT_DIR/Strata/Info.plist" > "$APP_BUNDLE/Contents/Info.plist"
printf "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

# Ad-hoc code sign the bundle
echo "==> Signing ${APP_NAME}.app (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

# Package ZIP
ZIP_OUT="$BUILD_DIR/${APP_NAME}-v${VERSION}-macOS.zip"
rm -f "$ZIP_OUT"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_OUT"

# Package DMG
DMG_OUT="$BUILD_DIR/${APP_NAME}-v${VERSION}-macOS.dmg"
DMG_STAGING="$BUILD_DIR/dmg_staging"
rm -rf "$DMG_STAGING" "$DMG_OUT"
mkdir -p "$DMG_STAGING"
cp -R "$APP_BUNDLE" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_STAGING" -ov -format UDZO "$DMG_OUT"
rm -rf "$DMG_STAGING"

# Generate SHA256SUMS.txt
(cd "$BUILD_DIR" && shasum -a 256 "$(basename "$ZIP_OUT")" "$(basename "$DMG_OUT")" > SHA256SUMS.txt)

echo "==> Packaged release artifacts:"
ls -lh "$BUILD_DIR"
cat "$BUILD_DIR/SHA256SUMS.txt"
