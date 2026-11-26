# PortaSplit

![PortaSplit](assets/github-social-preview.png)

PortaSplit is an open-source, native iOS 27 Liquid Glass app for local Wi-Fi control and real-time inverter telemetry monitoring of Midea PortaSplit air conditioners.

## Screenshots

| Control (Dark) | Telemetry & Power Chart | Control (Light) |
|---|---|---|
| <img src="assets/screenshot-control-dark.png" alt="PortaSplit Control tab in Dark Mode showing 21.5 degree temperature dial and mode chips" width="260"> | <img src="assets/screenshot-telemetry-dark.png" alt="PortaSplit Telemetry tab showing live watts, Swift Charts power trend, and coil temperatures" width="260"> | <img src="assets/screenshot-control-light.png" alt="PortaSplit Control tab in Light Mode" width="260"> |

### Widgets

| Home Screen (Small) | Home Screen (Medium) | Lock Screen (Inline, Circular & Rectangular) |
|---|---|---|
| <img src="assets/screenshot-widget-small.png" alt="PortaSplit Small Home Screen widget showing 21.5 degree target temperature, indoor and outdoor sensors, wattage, and quick controls" width="175"> | <img src="assets/screenshot-widget-medium.png" alt="PortaSplit Medium Home Screen widget showing temperature controls, Cool/Heat/Dry/Fan mode buttons, and iECO indicator" width="335"> | <img src="assets/screenshot-widget-lockscreen.png" alt="PortaSplit Lock Screen Inline, Circular gauge, and Rectangular widgets" width="215"> |

## Quickstart

**Prerequisites:** macOS 26+ with Xcode 27.2+ (Swift 6.0+ and iOS 27 SDK), an Apple Developer Team ID for physical iPhone builds (simulator builds and tests run unsigned), and `xcodegen` (only needed if editing `project.yml`).

Run the Midea protocol and storage unit test suite:

```bash
xcodebuild test -project PortaSplit.xcodeproj \
  -scheme PortaSplit \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.2' \
  CODE_SIGNING_ALLOWED=NO
```

Build the iOS app and widget extension for the iOS Simulator (unsigned) and explore the built-in **Demo Mode** without hardware:

```bash
xcodebuild -project PortaSplit.xcodeproj \
  -scheme PortaSplit \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.2' \
  CODE_SIGNING_ALLOWED=NO build
```

Configure local signing for physical iPhone deployment:

```bash
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
# Set DEVELOPMENT_TEAM = YOUR_TEAM_ID inside Config/Signing.local.xcconfig
```

## Key Capabilities

- **Local Wi-Fi Control (V2 & V3):** Discovers Midea units via UDP subnet broadcast (or direct IP probe) and communicates directly over TCP port `6444` with V3 AES-CBC/SHA-256 session encryption.
- **One-Time Cloud Key Exchange or Offline Manual Pairing:** Optionally signs in once to MSmartHome Cloud to retrieve the local V3 `token` and `key` (verified directly against the unit over LAN, never storing your password), or accepts raw 128-hex `token` and 64-hex `key` values offline.
- **270-Degree Temperature Dial & Hardware Capabilities:** Set target temperature in `0.5°C` steps, switch operational modes (`Cool`, `Heat`, `Dry`, `Fan`, `Auto`), set preset or `1–100%` custom fan speeds, and toggle `iECO`, `Outdoor Mute`, `Boost`, `ECO`, `Sleep`, `8°C Protect`, `Swing`, `Power Cap`, `Unit Display`, `Unit Beep`, and `Self-Clean` based on capabilities reported by the unit.
- **Live Inverter & Thermal Telemetry:** Displays real-time wattage (Binary or BCD decoding), session/lifetime kWh, Swift Charts power history, indoor/outdoor ambient temperatures, coil sensors (`T2`/`T3`), discharge pipe temperature, compressor frequency (actual vs. target Hz), voltage/current, fan RPMs, condensate pump state, and defrost status.
- **Home Screen Widgets & Control Center:** Includes `PortaSplitHomeWidget` (Small, Medium, and Lock Screen circular/rectangular/inline), `PortaSplitPowerControl` for Control Center, and App Intents (`TogglePortaSplitPowerIntent`, `AdjustPortaSplitTemperatureIntent`, `SetPortaSplitModeIntent`).
- **Offline Demo Mode:** Preview the full UI, dial, telemetry charts, and widgets without connecting to a physical unit.

## Repository Layout

| Path | Contents |
|---|---|
| `PortaSplit/App/` | App entry point (`PortaSplitApp`) |
| `PortaSplit/Models/` | `PortaSplitState`, `ACCapabilitiesSnapshot`, `ACTelemetry`, `WidgetSnapshot`, `DeviceStorage` |
| `PortaSplit/Protocol/` | `MideaCrypto`, `MideaDiscovery`, `MideaLANConnection`, `MideaACProtocol`, `MideaCloudClient` |
| `PortaSplit/Shared/` | App Intents and `PortaSplitWidgetClient` shared with the widget extension |
| `PortaSplit/ViewModels/` | `PortaSplitStore` polling, debounced control dispatch, and demo mode |
| `PortaSplit/Views/` | `RootTabView`, `ControlView`, `TemperatureDialView`, `TelemetryView`, `SettingsView`, `SetupView`, `AmbientBackgroundView` |
| `PortaSplitWidgets/` | `PortaSplitHomeWidget`, `PortaSplitPowerControl`, and `PortaSplitWidgetBundle` |
| `PortaSplitTests/` | Protocol, packet codec, frame parsing, and widget snapshot tests (`MideaProtocolTests`) |
| `Config/` | Tracked `Signing.xcconfig` and `Signing.local.xcconfig.example` template |
| `project.yml` | XcodeGen definition for `PortaSplit`, `PortaSplitWidgets`, and `PortaSplitTests` |

## Contributing, Security & License

- **Contributing:** See [CONTRIBUTING.md](CONTRIBUTING.md) for local setup, signing overrides, and test guidelines.
- **Security:** See [SECURITY.md](SECURITY.md) for Keychain credential storage details and private vulnerability reporting.
- **Changelog:** See [CHANGELOG.md](CHANGELOG.md) for release history.
- **License:** Released under the [MIT License](LICENSE).
- **Trademarks:** Midea and PortaSplit are trademarks of Midea Group; this project is an independent open-source client.
