import AppIntents
import Foundation

@MainActor
private final class NotificationRecorder: NSObject {
    var count = 0

    @objc func record(_ notification: Notification) {
        count += 1
    }
}

@main
struct IntentSmoke {
    static func main() async throws {
        let recorder = await MainActor.run { NotificationRecorder() }
        await MainActor.run {
            NotificationCenter.default.addObserver(
                recorder, selector: #selector(NotificationRecorder.record(_:)),
                name: .showNebulaActions, object: nil
            )
        }

        guard ShowActionsIntent().target == .actions else {
            fatalError("The control no longer opens the actions chooser")
        }
        _ = try await ShowActionsIntent().perform()
        guard await MainActor.run(body: { recorder.count == 1 }) else {
            fatalError("Activating the intent did not request the actions chooser")
        }
        await MainActor.run { NotificationCenter.default.removeObserver(recorder) }
        print("Intent opens the actions chooser")
    }
}
