#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

required_env() {
  local name="$1"
  if [ -z "${!name:-}" ]; then
    echo "Missing required environment variable: $name" >&2
    exit 1
  fi
}

required_env TEAM_ID
required_env DEVELOPER_ID_APPLICATION
required_env NOTARY_PROFILE
required_env APP_GROUP_ID
required_env PRODUCT_BUNDLE_IDENTIFIER
required_env EXTENSION_BUNDLE_IDENTIFIER

CONFIG="${CONFIG:-Release}"
DERIVED_DATA="${DERIVED_DATA:-$(mktemp -d /tmp/ratelimitwidget-release-XXXXXX)}"
OUTPUT_DIR="${OUTPUT_DIR:-$PROJECT_DIR/dist}"
APP_NAME="RatelimitWidget"
APP="$DERIVED_DATA/Build/Products/$CONFIG/$APP_NAME.app"
EXT="$APP/Contents/PlugIns/RatelimitWidgetExtension.appex"
SHARED="$APP/Contents/Frameworks/Shared.framework/Versions/A"
SIGNED_ZIP="$OUTPUT_DIR/$APP_NAME-notarization.zip"
FINAL_ZIP="$OUTPUT_DIR/$APP_NAME.zip"
ENTITLEMENTS_DIR="$DERIVED_DATA/entitlements"

mkdir -p "$OUTPUT_DIR" "$ENTITLEMENTS_DIR"

cat > "$ENTITLEMENTS_DIR/app.entitlements" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.app-sandbox</key>
  <false/>
  <key>com.apple.security.network.client</key>
  <true/>
  <key>com.apple.security.application-groups</key>
  <array>
    <string>$APP_GROUP_ID</string>
  </array>
</dict>
</plist>
EOF

cat > "$ENTITLEMENTS_DIR/extension.entitlements" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.app-sandbox</key>
  <true/>
  <key>com.apple.security.application-groups</key>
  <array>
    <string>$APP_GROUP_ID</string>
  </array>
</dict>
</plist>
EOF

echo "==> Generating Xcode project..."
xcrun xcodegen generate

echo "==> Building $CONFIG..."
xcrun xcodebuild -project RatelimitWidget.xcodeproj \
  -scheme RatelimitWidget \
  -derivedDataPath "$DERIVED_DATA" \
  -configuration "$CONFIG" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  PRODUCT_BUNDLE_IDENTIFIER="$PRODUCT_BUNDLE_IDENTIFIER" \
  CODE_SIGNING_ALLOWED=NO \
  build

echo "==> Setting extension bundle identifier..."
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $EXTENSION_BUNDLE_IDENTIFIER" "$EXT/Contents/Info.plist"

echo "==> Signing extension..."
codesign --force --sign "$DEVELOPER_ID_APPLICATION" \
  --entitlements "$ENTITLEMENTS_DIR/extension.entitlements" \
  --options runtime \
  --timestamp \
  --generate-entitlement-der \
  "$EXT"

echo "==> Signing shared framework..."
codesign --force --sign "$DEVELOPER_ID_APPLICATION" \
  --options runtime \
  --timestamp \
  --preserve-metadata=identifier,entitlements,flags \
  --generate-entitlement-der \
  "$SHARED"

echo "==> Signing app..."
codesign --force --sign "$DEVELOPER_ID_APPLICATION" \
  --entitlements "$ENTITLEMENTS_DIR/app.entitlements" \
  --options runtime \
  --timestamp \
  --generate-entitlement-der \
  "$APP"

echo "==> Verifying signatures..."
codesign --verify --deep --strict --verbose=2 "$APP"
spctl --assess --type execute --verbose "$APP"

echo "==> Creating notarization ZIP..."
rm -f "$SIGNED_ZIP" "$FINAL_ZIP"
ditto -c -k --keepParent "$APP" "$SIGNED_ZIP"

echo "==> Submitting for notarization..."
xcrun notarytool submit "$SIGNED_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait

echo "==> Stapling notarization ticket..."
xcrun stapler staple "$APP"

echo "==> Creating GitHub release ZIP..."
ditto -c -k --keepParent "$APP" "$FINAL_ZIP"

echo "==> Release artifact ready: $FINAL_ZIP"
