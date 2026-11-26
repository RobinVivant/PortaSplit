import SwiftUI

struct RootTabView: View {
    @Environment(PortaSplitStore.self) private var store
    @State private var selectedTab: Int = {
        #if DEBUG
        switch ProcessInfo.processInfo.environment["PORTASPLIT_TAB"] {
        case "telemetry": return 1
        case "device": return 2
        default: return 0
        }
        #else
        return 0
        #endif
    }()

    var body: some View {
        @Bindable var bindableStore = store

        ZStack {
            AmbientBackgroundView(powerOn: store.state.powerOn, mode: store.state.mode)

            TabView(selection: $selectedTab) {
                Tab("Control", systemImage: "dial.medium", value: 0) {
                    ControlView()
                }

                Tab("Telemetry", systemImage: "bolt.fill", value: 1) {
                    TelemetryView()
                }

                Tab("Device", systemImage: "air.conditioner.horizontal", value: 2) {
                    SettingsView()
                }
            }
            .tint(ModeTheme.accent(powerOn: store.state.powerOn, mode: store.state.mode))
        }
        .sheet(isPresented: $bindableStore.showingSetupSheet) {
            SetupView()
        }
    }
}
