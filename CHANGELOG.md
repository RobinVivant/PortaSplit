# Changelog

All notable changes to PortaSplit are documented in this file.

## [1.0.0] - 2026-11-26

### Added

- Pure-Swift Midea LAN V2/V3 protocol stack (`MideaCrypto`, `MideaDiscovery`, `MideaLANConnection`, `MideaACProtocol`) with UDP discovery and one-time MSmartHome Cloud token/key exchange (`MideaCloudClient`) or manual hex token/key entry.
- Liquid Glass iOS 27 interface featuring an interactive 270-degree temperature dial with 0.5-degree precision, mode selector (`Cool`, `Heat`, `Dry`, `Fan`, `Auto`), custom fan percentage slider, `iECO`, `Outdoor Mute`, `Boost`, `ECO`, `Sleep`, `8°C Protect`, `Swing`, `Power Cap`, `Unit Display`, `Unit Beep`, and `Self-Clean` controls.
- Live inverter and thermal telemetry tab using Swift Charts for power draw trends alongside indoor/outdoor ambient and coil sensors, compressor frequency, voltage/current, fan RPMs, and condensate pump state.
- Home Screen and Lock Screen widgets (`PortaSplitHomeWidget`), Control Center power toggle (`PortaSplitPowerControl`), App Intents, and interactive offline Demo Mode.
- Open-source scaffolding: MIT `LICENSE`, `CONTRIBUTING.md`, `SECURITY.md`, `Config/Signing.xcconfig`, `Config/Signing.local.xcconfig.example`, GitHub Actions scrub/project CI, Liquid Glass icon, social banner, and screenshots.
