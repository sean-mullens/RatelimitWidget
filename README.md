# RatelimitWidget

RatelimitWidget is a macOS menu bar app and WidgetKit widget that shows Claude Code and Codex CLI usage/rate-limit status at a glance.

The app is unofficial. It uses undocumented service endpoints and local authentication state from the installed CLI tools, so service responses may change or break without notice.

## Requirements

- macOS 14 or newer
- Xcode
- XcodeGen
- Apple Developer account for App Groups and widget signing
- Claude Code and/or Codex CLI authenticated locally

Install XcodeGen with Homebrew:

```sh
brew install xcodegen
```

## Build From Source

`project.yml` is the source of truth for the app/widget Xcode project. The generated `RatelimitWidget.xcodeproj` is intentionally ignored.

```sh
xcodegen generate
xcodebuild \
  -project RatelimitWidget.xcodeproj \
  -scheme RatelimitWidget \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO \
  build
swift build
```

SwiftPM is useful for compile checks and tests. XcodeGen/Xcode is the release packaging path because WidgetKit app extension embedding and signing are handled by Xcode.

## Local Signing Setup

The checked-in identifiers are examples for this project. For your own Apple Developer account, replace these values consistently in `project.yml`, `Sources/Shared/AppGroup.swift`, and `Entitlements/*.entitlements`:

- `WK4Z5XA447`
- `com.seanmullens.ratelimitwidget`
- `com.seanmullens.ratelimitwidget.extension`
- `WK4Z5XA447.group.com.seanmullens.ratelimitwidget`

Enable the App Groups capability for both the app and widget extension, and use the same app group identifier in both entitlements.

For a local signed install:

```sh
TEAM_ID=YOURTEAMID \
SIGNING_IDENTITY="Apple Development: Your Name (TEAMID)" \
Scripts/install-local.sh
```

`Scripts/install-local.sh` is intentionally side-effectful: it builds, signs, installs into `~/Applications`, grants Keychain access for the Claude Code credential item, refreshes PlugInKit, registers with LaunchServices, and launches the app.

## Release Build

Direct-download distribution requires a Developer ID Application certificate and Apple notarization credentials.

Store notary credentials first:

```sh
xcrun notarytool store-credentials "ratelimitwidget-notary"
```

Then package:

```sh
TEAM_ID=YOURTEAMID \
DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="ratelimitwidget-notary" \
APP_GROUP_ID="TEAMID.group.example.ratelimitwidget" \
PRODUCT_BUNDLE_IDENTIFIER="com.example.ratelimitwidget" \
EXTENSION_BUNDLE_IDENTIFIER="com.example.ratelimitwidget.extension" \
Scripts/package-release.sh
```

The current local machine only has an Apple Development identity. A public direct-download release cannot be notarized until a Developer ID Application certificate is installed and `notarytool` credentials are configured.

## Privacy And Security

Tokens remain local to your Mac. The app reads Claude Code credentials from Keychain when available and reads Codex CLI auth JSON when available. It should not log credentials, credential fragments, request authorization headers, or raw auth payloads.

Do not commit auth files, signing certificates, provisioning profiles, built apps, ZIPs, or DMGs.

## Limitations

- Claude and Codex usage endpoints are undocumented/private and may change.
- Service response schemas may change.
- Widget refresh cadence is constrained by WidgetKit.
- Login item behavior and widget registration depend on macOS signing and App Group configuration.

## Development Checks

```sh
swift build
swift test
xcodegen generate
xcodebuild \
  -project RatelimitWidget.xcodeproj \
  -scheme RatelimitWidget \
  -derivedDataPath /tmp/rw-final-xcodebuild \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO \
  build
```

## License

MIT
