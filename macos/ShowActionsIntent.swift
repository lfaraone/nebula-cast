import AppIntents
import Foundation

enum NebulaDestination: String, AppEnum {
    case actions

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Nebula Focus")
    static let caseDisplayRepresentations: [NebulaDestination: DisplayRepresentation] = [
        .actions: DisplayRepresentation(title: "Projector Controls")
    ]
}

struct ShowActionsIntent: OpenIntent {
    static let title: LocalizedStringResource = "Projector Controls"
    @available(macOS 27.0, *)
    static let allowedExecutionTargets: IntentExecutionTargets = .main

    @Parameter(title: "Destination")
    var target: NebulaDestination

    init() {
        target = .actions
    }

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            NotificationCenter.default.post(name: .showNebulaActions, object: nil)
        }
        return .result()
    }
}

extension Notification.Name {
    static let showNebulaActions = Notification.Name("showNebulaActions")
}
