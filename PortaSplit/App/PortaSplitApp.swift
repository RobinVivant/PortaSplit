import SwiftUI

@main
struct PortaSplitApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = PortaSplitStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
        }
        .onChange(of: scenePhase) { _, newPhase in
            store.handleScenePhase(newPhase)
        }
    }
}
