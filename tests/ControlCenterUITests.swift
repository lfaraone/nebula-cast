import XCTest
import AppKit

@MainActor
final class ControlCenterUITests: XCTestCase {
    func testReopeningRunningAppRestoresChooser() async throws {
        let app = XCUIApplication()
        app.launchArguments = []
        app.launchEnvironment["NEBULA_FOCUS_ADB"] = "/usr/bin/false"
        app.launch()
        defer { app.terminate() }

        let chooser = app.windows["Projector"]
        XCTAssertTrue(chooser.waitForExistence(timeout: 10), app.debugDescription)
        let running = try XCTUnwrap(NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.local.nebulafocus"
        ).first(where: { $0.isActive }))
        let url = try XCTUnwrap(running.bundleURL)

        for _ in 0..<3 {
            app.activate()
            chooser.buttons["_XCUI:CloseWindow"].click()
            XCTAssertTrue(chooser.waitForNonExistence(timeout: 5), app.debugDescription)
            XCTAssertNotEqual(app.state, .notRunning)
            let reopened = try await NSWorkspace.shared.openApplication(
                at: url, configuration: NSWorkspace.OpenConfiguration()
            )
            XCTAssertEqual(reopened.processIdentifier, running.processIdentifier)
            XCTAssertTrue(chooser.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(chooser.buttons["Power On"].exists)
            XCTAssertTrue(chooser.buttons["Open Focus"].exists)
            XCTAssertTrue(chooser.buttons["Switch to Mac"].exists)
        }
    }

    func testDirectFocusLaunchSkipsChooser() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--open-focus"]
        app.launchEnvironment["NEBULA_FOCUS_ADB"] = "/usr/bin/false"
        app.launch()
        defer { app.terminate() }

        let focus = app.windows["Nebula Focus"]
        XCTAssertTrue(focus.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.windows["Projector"].exists, app.debugDescription)
        XCTAssertTrue(focus.staticTexts["Focus Error"].waitForExistence(timeout: 10),
                      app.debugDescription)
        focus.buttons["_XCUI:CloseWindow"].click()
        XCTAssertTrue(focus.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertNotEqual(app.state, .notRunning)
    }

    func testOpenFocusAndCloseWindowsKeepsAppRunning() throws {
        let app = XCUIApplication()
        app.launchArguments = []
        // Exercise the window lifecycle without contacting a projector. ADB
        // failure must leave the focus window open with an error, not crash.
        app.launchEnvironment["NEBULA_FOCUS_ADB"] = "/usr/bin/false"
        app.launch()
        defer { app.terminate() }

        let chooser = app.windows["Projector"]
        XCTAssertTrue(chooser.waitForExistence(timeout: 10), app.debugDescription)
        chooser.buttons["Open Focus"].click()
        XCTAssertTrue(chooser.waitForNonExistence(timeout: 5), app.debugDescription)

        let focus = app.windows["Nebula Focus"]
        for iteration in 0..<3 {
            if iteration > 0 {
                app.typeKey("f", modifierFlags: [.command, .option])
            }
            XCTAssertTrue(focus.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(focus.staticTexts["Focus Error"].waitForExistence(timeout: 10),
                          app.debugDescription)
            focus.buttons["_XCUI:CloseWindow"].click()
            XCTAssertTrue(focus.waitForNonExistence(timeout: 5), app.debugDescription)
            XCTAssertNotEqual(app.state, .notRunning)
        }
    }

    func testProjectorCanBeAddedAndOpensTheChooser() throws {
        let installedPath = ProcessInfo.processInfo.environment["NEBULA_INSTALLED_APP"]
            ?? NSHomeDirectory() + "/Applications/Nebula Focus.app"
        let app = XCUIApplication(url: URL(fileURLWithPath: installedPath))
        app.launchArguments = []
        app.launch()
        let chooser = app.windows["Projector"]
        XCTAssertTrue(chooser.waitForExistence(timeout: 10), app.debugDescription)
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(chooser.waitForNonExistence(timeout: 5), app.debugDescription)

        let controlCenter = XCUIApplication(bundleIdentifier: "com.apple.controlcenter")
        let menuBarItem = controlCenter.menuBars.statusItems["Control Center"]
        XCTAssertTrue(menuBarItem.waitForExistence(timeout: 10), controlCenter.debugDescription)
        menuBarItem.click()

        let edit = controlCenter.buttons["Edit Controls"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5), controlCenter.debugDescription)
        edit.click()

        let search = controlCenter.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), controlCenter.debugDescription)
        search.click()
        search.typeText("Nebula")
        XCTAssertTrue(controlCenter.staticTexts["Nebula Focus"].waitForExistence(timeout: 10),
                      controlCenter.debugDescription)

        let projector = controlCenter.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Projector")
        ).firstMatch
        XCTAssertTrue(projector.waitForExistence(timeout: 10), controlCenter.debugDescription)

        // The gallery is the large window; the smaller window is Control Center's
        // editable panel. Drag into that panel as a user does in Edit Controls.
        guard let panel = controlCenter.windows.allElementsBoundByIndex.first(where: {
            $0.frame.width > 0 && $0.frame.width < 600
        }) else {
            XCTFail("No editable Control Center panel: \(controlCenter.debugDescription)")
            return
        }
        let destination = panel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        projector.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 1, thenDragTo: destination)

        let done = controlCenter.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), controlCenter.debugDescription)
        done.click()
        let placed = controlCenter.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Projector")
        ).firstMatch
        XCTAssertTrue(placed.waitForExistence(timeout: 10), controlCenter.debugDescription)
        placed.click()

        XCTAssertTrue(chooser.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(chooser.buttons["Power On"].exists)
        XCTAssertTrue(chooser.buttons["Open Focus"].exists)
        XCTAssertTrue(chooser.buttons["Switch to Mac"].exists)
    }
}
