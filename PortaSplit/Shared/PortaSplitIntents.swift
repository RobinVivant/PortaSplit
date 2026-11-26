import AppIntents
import Foundation
import WidgetKit

struct TogglePowerIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle PortaSplit Power"
    static let description = IntentDescription("Turns your Midea PortaSplit on or off over local Wi-Fi.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        _ = await PortaSplitWidgetClient.shared.togglePower()
        return .result()
    }
}

struct AdjustTemperatureIntent: AppIntent {
    static let title: LocalizedStringResource = "Adjust PortaSplit Temperature"
    static let description = IntentDescription("Steps the target temperature up or down.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Delta °C")
    var delta: Double

    init() {
        self.delta = 0.5
    }

    init(delta: Double) {
        self.delta = delta
    }

    func perform() async throws -> some IntentResult {
        _ = await PortaSplitWidgetClient.shared.adjustTemperature(delta: delta)
        return .result()
    }
}

struct SetModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set PortaSplit Mode"
    static let description = IntentDescription("Switches the PortaSplit operating mode and powers it on.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Mode Raw Value")
    var modeRawValue: Int

    init() {
        self.modeRawValue = Int(OperationalMode.cool.rawValue)
    }

    init(mode: OperationalMode) {
        self.modeRawValue = Int(mode.rawValue)
    }

    func perform() async throws -> some IntentResult {
        if let mode = OperationalMode(rawValue: UInt8(clamping: modeRawValue)) {
            _ = await PortaSplitWidgetClient.shared.setMode(mode)
        }
        return .result()
    }
}

struct RefreshWidgetIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh PortaSplit"
    static let description = IntentDescription("Polls the PortaSplit unit over local Wi-Fi.")
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        _ = await PortaSplitWidgetClient.shared.refreshSnapshot()
        await MainActor.run {
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
        return .result()
    }
}

struct SetPowerControlIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Set PortaSplit Power"
    static let description = IntentDescription("Turns your Midea PortaSplit on or off from Control Center.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Power")
    var value: Bool

    init() {
        self.value = false
    }

    func perform() async throws -> some IntentResult {
        _ = await PortaSplitWidgetClient.shared.setPower(value)
        return .result()
    }
}
