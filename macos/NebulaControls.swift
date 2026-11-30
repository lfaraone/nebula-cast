import AppIntents
import SwiftUI
import WidgetKit

struct NebulaActionsControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.local.nebulafocus.actions") {
            ControlWidgetButton(action: ShowActionsIntent()) {
                Label("Projector", systemImage: "projector")
            }
        }
        .displayName("Projector")
        .description("Open focus and input controls for the Nebula projector.")
    }
}

@main
struct NebulaControls: WidgetBundle {
    var body: some Widget {
        NebulaActionsControl()
    }
}
