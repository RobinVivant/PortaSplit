import Foundation
import Security

enum EnergyDataFormat: String, Codable, CaseIterable, Sendable, Identifiable {
    case binary
    case bcd

    var id: String { rawValue }

    var title: String {
        switch self {
        case .binary: return "Binary (Standard for PortaSplit)"
        case .bcd: return "BCD (Legacy Midea)"
        }
    }
}

struct PairedDevice: Codable, Sendable, Equatable, Identifiable {
    var id: UInt64 { deviceId }

    var ip: String
    var port: UInt16
    var deviceId: UInt64
    var version: Int
    var name: String
    var sn: String
    var deviceType: UInt8
    var customDisplayName: String?

    var displayName: String {
        if let custom = customDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        return "PortaSplit"
    }

    init(from discovered: DiscoveredDevice, customDisplayName: String? = nil) {
        self.ip = discovered.ip
        self.port = discovered.port
        self.deviceId = discovered.id
        self.version = discovered.version
        self.name = discovered.name
        self.sn = discovered.sn
        self.deviceType = discovered.deviceType
        self.customDisplayName = customDisplayName
    }

    init(
        ip: String,
        port: UInt16,
        deviceId: UInt64,
        version: Int,
        name: String,
        sn: String,
        deviceType: UInt8,
        customDisplayName: String? = nil
    ) {
        self.ip = ip
        self.port = port
        self.deviceId = deviceId
        self.version = version
        self.name = name
        self.sn = sn
        self.deviceType = deviceType
        self.customDisplayName = customDisplayName
    }
}

struct AppPreferences: Codable, Sendable, Equatable {
    var energyFormat: EnergyDataFormat = .binary
    var pollIntervalSeconds: Int = 10
    var extendedTelemetryEnabled: Bool = true
    var useFahrenheit: Bool = false
}

struct StoredCredentials: Codable, Sendable, Equatable {
    let token: String
    let key: String
}

struct WidgetSnapshot: Codable, Sendable, Equatable {
    var displayName: String
    var ip: String
    var isPaired: Bool
    var isReachable: Bool
    var isDemoMode: Bool
    var powerOn: Bool
    var targetTemperature: Double
    var minTemperature: Double
    var maxTemperature: Double
    var mode: OperationalMode
    var fanSpeedRaw: UInt8
    var swingMode: SwingMode
    var eco: Bool
    var turbo: Bool
    var sleep: Bool
    var ieco: Bool
    var outSilent: Bool
    var sound: Bool
    var indoorTemperature: Double?
    var outdoorTemperature: Double?
    var activeWatts: Double?
    var useFahrenheit: Bool
    var supportedModes: [OperationalMode]
    var supportsIECO: Bool
    var supportsOutSilent: Bool
    var lastUpdated: Date
    var errorMessage: String?

    static let placeholder = WidgetSnapshot(
        displayName: "PortaSplit",
        ip: "192.168.1.50",
        isPaired: true,
        isReachable: true,
        isDemoMode: false,
        powerOn: true,
        targetTemperature: 21.5,
        minTemperature: 16.0,
        maxTemperature: 30.0,
        mode: .cool,
        fanSpeedRaw: 60,
        swingMode: .vertical,
        eco: false,
        turbo: false,
        sleep: false,
        ieco: true,
        outSilent: false,
        sound: true,
        indoorTemperature: 23.4,
        outdoorTemperature: 28.6,
        activeWatts: 384,
        useFahrenheit: false,
        supportedModes: [.cool, .heat, .dry, .fanOnly],
        supportsIECO: true,
        supportsOutSilent: true,
        lastUpdated: Date(),
        errorMessage: nil
    )

    static let unpaired = WidgetSnapshot(
        displayName: "PortaSplit",
        ip: "",
        isPaired: false,
        isReachable: false,
        isDemoMode: false,
        powerOn: false,
        targetTemperature: 22.0,
        minTemperature: 16.0,
        maxTemperature: 30.0,
        mode: .cool,
        fanSpeedRaw: FanSpeedPreset.auto.rawValue,
        swingMode: .off,
        eco: false,
        turbo: false,
        sleep: false,
        ieco: false,
        outSilent: false,
        sound: true,
        indoorTemperature: nil,
        outdoorTemperature: nil,
        activeWatts: nil,
        useFahrenheit: false,
        supportedModes: [.cool, .heat, .dry, .fanOnly],
        supportsIECO: false,
        supportsOutSilent: false,
        lastUpdated: Date(),
        errorMessage: "Pair your PortaSplit in the app"
    )
}

enum DeviceStorage {
    static let appGroupSuite = "group.com.robinvivant.portasplit"

    private static let pairedDeviceKey = "com.robinvivant.portasplit.pairedDevice"
    private static let preferencesKey = "com.robinvivant.portasplit.preferences"
    private static let capabilitiesKey = "com.robinvivant.portasplit.cachedCapabilities"
    private static let widgetSnapshotKey = "com.robinvivant.portasplit.widgetSnapshot"
    private static let keychainService = "com.robinvivant.portasplit.credentials"

    private static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupSuite) ?? .standard
    }

    private static var sharedKeychainAccessGroup: String? {
        if let prefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String,
           !prefix.isEmpty,
           !prefix.contains("$") {
            return "\(prefix)com.robinvivant.portasplit"
        }
        return nil
    }

    /// Migrates pre-widget UserDefaults entries into the shared App Group suite so an existing
    /// paired PortaSplit stays paired without re-entering credentials.
    static func migrateStandardDefaultsToSharedIfNeeded() {
        let shared = sharedDefaults
        let standard = UserDefaults.standard
        guard shared !== standard else { return }

        let keys = [pairedDeviceKey, preferencesKey, capabilitiesKey]
        for key in keys {
            if shared.data(forKey: key) == nil, let existing = standard.data(forKey: key) {
                shared.set(existing, forKey: key)
            }
        }
    }

    static func savePairedDevice(_ device: PairedDevice?) {
        let defaults = sharedDefaults
        let standard = UserDefaults.standard
        if let device, let data = try? JSONEncoder().encode(device) {
            defaults.set(data, forKey: pairedDeviceKey)
            if defaults !== standard {
                standard.set(data, forKey: pairedDeviceKey)
            }
        } else {
            defaults.removeObject(forKey: pairedDeviceKey)
            if defaults !== standard {
                standard.removeObject(forKey: pairedDeviceKey)
            }
        }
    }

    static func loadPairedDevice() -> PairedDevice? {
        if let data = sharedDefaults.data(forKey: pairedDeviceKey),
           let decoded = try? JSONDecoder().decode(PairedDevice.self, from: data) {
            return decoded
        }
        if let data = UserDefaults.standard.data(forKey: pairedDeviceKey),
           let decoded = try? JSONDecoder().decode(PairedDevice.self, from: data) {
            sharedDefaults.set(data, forKey: pairedDeviceKey)
            return decoded
        }
        return nil
    }

    static func savePreferences(_ prefs: AppPreferences) {
        if let data = try? JSONEncoder().encode(prefs) {
            sharedDefaults.set(data, forKey: preferencesKey)
            if sharedDefaults !== UserDefaults.standard {
                UserDefaults.standard.set(data, forKey: preferencesKey)
            }
        }
    }

    static func loadPreferences() -> AppPreferences {
        if let data = sharedDefaults.data(forKey: preferencesKey),
           let prefs = try? JSONDecoder().decode(AppPreferences.self, from: data) {
            return prefs
        }
        if let data = UserDefaults.standard.data(forKey: preferencesKey),
           let prefs = try? JSONDecoder().decode(AppPreferences.self, from: data) {
            sharedDefaults.set(data, forKey: preferencesKey)
            return prefs
        }
        return AppPreferences()
    }

    static func saveCachedCapabilities(_ caps: ACCapabilitiesSnapshot?) {
        let defaults = sharedDefaults
        let standard = UserDefaults.standard
        if let caps, let data = try? JSONEncoder().encode(caps) {
            defaults.set(data, forKey: capabilitiesKey)
            if defaults !== standard {
                standard.set(data, forKey: capabilitiesKey)
            }
        } else {
            defaults.removeObject(forKey: capabilitiesKey)
            if defaults !== standard {
                standard.removeObject(forKey: capabilitiesKey)
            }
        }
    }

    static func loadCachedCapabilities() -> ACCapabilitiesSnapshot? {
        if let data = sharedDefaults.data(forKey: capabilitiesKey),
           let decoded = try? JSONDecoder().decode(ACCapabilitiesSnapshot.self, from: data) {
            return decoded
        }
        if let data = UserDefaults.standard.data(forKey: capabilitiesKey),
           let decoded = try? JSONDecoder().decode(ACCapabilitiesSnapshot.self, from: data) {
            sharedDefaults.set(data, forKey: capabilitiesKey)
            return decoded
        }
        return nil
    }

    static func saveWidgetSnapshot(_ snapshot: WidgetSnapshot?) {
        let defaults = sharedDefaults
        if let snapshot, let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: widgetSnapshotKey)
        } else {
            defaults.removeObject(forKey: widgetSnapshotKey)
        }
    }

    static func loadWidgetSnapshot() -> WidgetSnapshot? {
        guard let data = sharedDefaults.data(forKey: widgetSnapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    @discardableResult
    static func saveCredentials(_ credentials: StoredCredentials, forDeviceId deviceId: UInt64) -> Bool {
        guard let payload = try? JSONEncoder().encode(credentials) else { return false }
        let account = String(deviceId)

        deleteCredentials(forDeviceId: deviceId)

        if let group = sharedKeychainAccessGroup {
            let groupAdd: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: keychainService,
                kSecAttrAccount as String: account,
                kSecAttrAccessGroup as String: group,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                kSecValueData as String: payload,
            ]
            let status = SecItemAdd(groupAdd as CFDictionary, nil)
            if status == errSecSuccess {
                return true
            }
            if status != errSecMissingEntitlement {
                return false
            }
        }

        let fallbackAdd: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: payload,
        ]
        return SecItemAdd(fallbackAdd as CFDictionary, nil) == errSecSuccess
    }

    static func loadCredentials(forDeviceId deviceId: UInt64) -> StoredCredentials? {
        let account = String(deviceId)

        if let group = sharedKeychainAccessGroup {
            let groupQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: keychainService,
                kSecAttrAccount as String: account,
                kSecAttrAccessGroup as String: group,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne,
            ]
            var groupResult: AnyObject?
            let groupStatus = SecItemCopyMatching(groupQuery as CFDictionary, &groupResult)
            if groupStatus == errSecSuccess,
               let data = groupResult as? Data,
               let decoded = try? JSONDecoder().decode(StoredCredentials.self, from: data) {
                return decoded
            }
        }

        let fallbackQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(fallbackQuery as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(StoredCredentials.self, from: data)
    }

    static func deleteCredentials(forDeviceId deviceId: UInt64) {
        let account = String(deviceId)
        if let group = sharedKeychainAccessGroup {
            let groupQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: keychainService,
                kSecAttrAccount as String: account,
                kSecAttrAccessGroup as String: group,
            ]
            SecItemDelete(groupQuery as CFDictionary)
        }

        let fallbackQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(fallbackQuery as CFDictionary)
    }
}
