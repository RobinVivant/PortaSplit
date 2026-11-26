# Security Policy

## Architecture Overview

PortaSplit controls Midea PortaSplit air conditioners directly over your local Wi-Fi network with zero third-party analytics, telemetry, or persistent cloud connections:

- **Credential Storage:** V3 local LAN tokens and encryption keys are stored in the iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) scoped to the app and `PortaSplitWidgets` shared access group (`$(AppIdentifierPrefix)com.robinvivant.portasplit`).
- **One-Time Cloud Token Exchange:** When signing in with an MSmartHome account during setup to retrieve the local V3 handshake `token` and `key`, credentials are sent only to Midea's MSmartHome API to fetch local handshake keys and are never persisted to disk or Keychain. Users who already possess their 128-hex-char `token` and 64-hex-char `key` can pair completely offline.
- **Encrypted Local LAN Protocol:** V3 LAN sessions derive a per-connection key and authenticate/encrypt payloads with AES-CBC and SHA-256 over TCP port `6444` after UDP subnet discovery.

## Supported Versions

Security fixes are applied on `main`:

| Version | Supported |
|---|---|
| `1.0.x` | Yes |

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities, credential leaks, or LAN protocol flaws.

Instead, report vulnerabilities privately via **GitHub Security Advisories** (`Security` -> `Advisories` -> `Report a vulnerability` on this repository), omitting any personal MSmartHome credentials, tokens, or keys.
