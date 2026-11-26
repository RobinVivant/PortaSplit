# Contributing to PortaSplit

Contributions are welcome for bug fixes, Midea LAN protocol coverage, widget improvements, accessibility enhancements, and unit tests.

## Local Development Setup

### Prerequisites

- macOS 26+ with Xcode 27.2+ (Swift 6.0+ and iOS 27 SDK)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) if you modify `project.yml`
- An Apple Developer Team ID if building for a physical iPhone (simulator builds and unit tests run without signing)

### Configure Local Signing (Optional for Device Builds)

To run on a physical iPhone without dirtying tracked config files:

1. Copy `Config/Signing.local.xcconfig.example` to `Config/Signing.local.xcconfig` (gitignored):

```bash
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
```

2. Set `DEVELOPMENT_TEAM = YOUR_TEAM_ID` in `Config/Signing.local.xcconfig`.
3. If using your own bundle identifiers or App Group (`group.com.robinvivant.portasplit`), update `project.yml`, the `.entitlements` files, and `DeviceStorage.appGroupSuite` in `PortaSplit/Models/DeviceConfig.swift`, then run `xcodegen generate`.

### Running Tests & Builds

```bash
# Unit and protocol tests
xcodebuild test -project PortaSplit.xcodeproj \
  -scheme PortaSplit \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.2' \
  CODE_SIGNING_ALLOWED=NO

# Unsigned iOS Simulator build
xcodebuild -project PortaSplit.xcodeproj \
  -scheme PortaSplit \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.2' \
  CODE_SIGNING_ALLOWED=NO build
```

## Pull Request Guidelines

- Keep `Swift 6` strict concurrency (`SWIFT_STRICT_CONCURRENCY = complete`) warning-free.
- Never commit personal MSmartHome credentials, V3 tokens/keys, local network IP addresses, Apple Developer Team IDs, device UDIDs, provisioning profiles, or signing certificates.
- Add unit tests in `PortaSplitTests/MideaProtocolTests.swift` using synthetic byte fixtures for protocol changes.
- Verify `PortaSplit` and `PortaSplitWidgets` build and tests pass before opening a PR.
