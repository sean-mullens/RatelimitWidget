#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

TEAM_ID="${TEAM_ID:-WK4Z5XA447}"
SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"
CONFIG="${CONFIG:-Release}"
DERIVED_DATA="${DERIVED_DATA:-/tmp/rw-build-$$}"
INSTALL_DIR="${INSTALL_DIR:-$HOME/Applications}"
APP_DEST="$INSTALL_DIR/RatelimitWidget.app"

if [ -z "$SIGNING_IDENTITY" ]; then
  cat >&2 <<'EOF'
SIGNING_IDENTITY is required.

This local installer signs, installs, registers, refreshes PlugInKit, and launches
RatelimitWidget on this Mac. Pass the SHA-256 hash or common name of a local
Apple Development signing identity:

  TEAM_ID=YOURTEAMID SIGNING_IDENTITY="Apple Development: ..." Scripts/install-local.sh
EOF
  exit 1
fi

cat <<EOF
This script will:
  - build RatelimitWidget with XcodeGen/Xcode
  - sign the app, extension, and Shared framework
  - replace $APP_DEST
  - grant this app access to the Claude Code Keychain item
  - register the app with LaunchServices
  - refresh PlugInKit
  - launch the app

Press Ctrl-C within 5 seconds to cancel.
EOF
sleep 5

echo "==> Killing any running instances..."
pkill -9 -f RatelimitWidget 2>/dev/null || true

echo "==> Generating Xcode project..."
xcrun xcodegen generate

echo "==> Building..."
xcrun xcodebuild -project RatelimitWidget.xcodeproj \
  -scheme RatelimitWidget \
  -derivedDataPath "$DERIVED_DATA" \
  -configuration "$CONFIG" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_STYLE=Manual

APP="$DERIVED_DATA/Build/Products/$CONFIG/RatelimitWidget.app"
EXT="$APP/Contents/PlugIns/RatelimitWidgetExtension.appex"
SHARED="$APP/Contents/Frameworks/Shared.framework/Versions/A"

echo "==> Signing extension with sandbox entitlement..."
codesign --force --sign "$SIGNING_IDENTITY" \
  --entitlements "Entitlements/Extension.entitlements" \
  --timestamp=none --generate-entitlement-der "$EXT"

echo "==> Signing shared framework..."
codesign --force --sign "$SIGNING_IDENTITY" \
  --timestamp=none --preserve-metadata=identifier,entitlements,flags \
  --generate-entitlement-der "$SHARED"

echo "==> Signing app..."
codesign --force --sign "$SIGNING_IDENTITY" \
  --entitlements "Entitlements/App.entitlements" \
  --timestamp=none --generate-entitlement-der "$APP"

echo "==> Granting Keychain access to Claude Code token..."
security add-generic-password -s "Claude Code-credentials" -a "$(whoami)" \
  -T "$APP_DEST/Contents/MacOS/RatelimitWidget" \
  -U 2>/dev/null || true

echo "==> Installing to $INSTALL_DIR..."
mkdir -p "$INSTALL_DIR"
rm -rf "$APP_DEST"
cp -R "$APP" "$APP_DEST"

echo "==> Registering with LaunchServices..."
/System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister \
  -f -R -trusted "$APP_DEST"

echo "==> Refreshing PlugInKit..."
sudo killall pkd 2>/dev/null || true

echo "==> Verifying PlugInKit registration..."
pluginkit -m -p com.apple.widgetkit-extension -v 2>&1 | grep -i rate || echo "NOT FOUND in pluginkit"

echo "==> Launching app..."
open -a "$APP_DEST"
echo "==> Local install complete"
