import AppIntents
import SwiftUI
import WidgetKit

struct PortaSplitPowerValueProvider: ControlValueProvider {
    var previewValue: Bool { true }

    func currentValue() async throws -> Bool {
        DeviceStorage.loadWidgetSnapshot()?.powerOn ?? false
    }
}

struct PortaSplitPowerControl: ControlWidget {
    static let kind = "com.robinvivant.portasplit.control.power"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: Self.kind,
            provider: PortaSplitPowerValueProvider()
        ) { isOn in
            ControlWidgetToggle(
                isOn: isOn,
                action: SetPowerControlIntent()
            ) {
                Label(
                    "PortaSplit",
                    systemImage: isOn ? "air.conditioner.horizontal.fill" : "air.conditioner.horizontal"
                )
            } valueLabel: { active in
                Text(active ? "On" : "Off")
            }
        }
        .displayName("PortaSplit Power")
        .description("Turn your Midea PortaSplit on or off over local Wi-Fi.")
    }
}
