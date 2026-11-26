import SwiftUI
import WidgetKit

@main
struct PortaSplitWidgetBundle: WidgetBundle {
    var body: some Widget {
        PortaSplitHomeWidget()
        PortaSplitPowerControl()
    }
}
