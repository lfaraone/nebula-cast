import AppKit
import Carbon

private let focusKeycode = "194" // Vendor remote Focus button (KEYCODE_BUTTON_7).
private let manualFocusID = "com.zhixin.nebulasmart:id/iv_manual_focus"
private let shortcutCenterID = "com.zhixin.projector.settings:id/global_menu_button_center"
private let shortcutTitleID = "com.zhixin.projector.settings:id/tv_title"
private let uiDumpPath = "/sdcard/nebula-focus-cli.xml"
private let idleSeconds = 5.0
private let hotKeySignature: OSType = 0x4E464F43
// HDMI 2 is the port where the projector reports the CEC device named "Mac".
private let macInputURI = "content://android.media.tv/passthrough/com.mediatek.tvinput%2F.hdmi.HDMIInputService%2FHW5"

private struct FocusError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private final class HierarchyReader: NSObject, XMLParserDelegate {
    var manualVisible = false
    var shortcutVisible = false
    var centerFocused = false
    var shortcutTitle: String?

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes: [String: String]) {
        guard elementName == "node" else { return }
        if attributes["resource-id"] == manualFocusID { manualVisible = true }
        if attributes["resource-id"] == shortcutCenterID {
            shortcutVisible = true
            centerFocused = attributes["focused"] == "true"
        }
        if attributes["resource-id"] == shortcutTitleID { shortcutTitle = attributes["text"] }
    }
}

private final class Adb {
    private let executable: URL
    private let serial: String?

    init() throws {
        let environment = ProcessInfo.processInfo.environment
        serial = environment["NEBULA_FOCUS_SERIAL"].flatMap { $0.isEmpty ? nil : $0 }
        let name = environment["NEBULA_FOCUS_ADB"] ?? "adb"
        let candidates: [String]
        if name.contains("/") {
            candidates = [name]
        } else {
            candidates = (environment["PATH"] ?? "").split(separator: ":").map { "\($0)/\(name)" }
                + ["/opt/homebrew/bin/\(name)", "/usr/local/bin/\(name)"]
        }
        guard let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw FocusError(message: "ADB executable not found. Install adb or set NEBULA_FOCUS_ADB.")
        }
        executable = URL(fileURLWithPath: path)
    }

    @discardableResult
    func run(_ arguments: [String], timeout: TimeInterval = 15) throws -> String {
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let errorURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        FileManager.default.createFile(atPath: errorURL.path, contents: nil)
        let output = try FileHandle(forWritingTo: outputURL)
        let errors = try FileHandle(forWritingTo: errorURL)
        defer {
            try? output.close()
            try? errors.close()
            try? FileManager.default.removeItem(at: outputURL)
            try? FileManager.default.removeItem(at: errorURL)
        }

        let process = Process()
        process.executableURL = executable
        process.arguments = (serial.map { ["-s", $0] } ?? []) + arguments
        process.standardOutput = output
        process.standardError = errors
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            throw FocusError(message: "Could not run ADB: \(error.localizedDescription)")
        }
        if finished.wait(timeout: .now() + timeout) == .timedOut {
            if process.isRunning { process.terminate() }
            _ = finished.wait(timeout: .now() + 2)
            throw FocusError(message: "ADB timed out while running: \(arguments.joined(separator: " "))")
        }
        let stdout = (try? String(contentsOf: outputURL, encoding: .utf8)) ?? ""
        let stderr = (try? String(contentsOf: errorURL, encoding: .utf8)) ?? ""
        if process.terminationStatus != 0 {
            throw FocusError(message: "ADB failed (\(arguments.joined(separator: " "))): \((stderr.isEmpty ? stdout : stderr).trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        return stdout
    }

    func key(_ name: String) throws {
        try run(["shell", "input", "keyevent", name])
    }

    func checkDevice() throws {
        if let serial {
            let state = try run(["get-state"]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard state == "device" else {
                throw FocusError(message: "ADB device \(serial) is \(state.isEmpty ? "unavailable" : state)")
            }
            return
        }
        let lines = try run(["devices"]).split(separator: "\n").dropFirst()
        let devices = lines.filter { $0.split(whereSeparator: \.isWhitespace).dropFirst().first == "device" }
        if devices.isEmpty { throw FocusError(message: "No connected, authorized ADB device found") }
        if devices.count > 1 {
            throw FocusError(message: "Multiple ADB devices found; set NEBULA_FOCUS_SERIAL")
        }
    }

    private func dumpUI() throws -> HierarchyReader {
        try run(["shell", "uiautomator", "dump", uiDumpPath], timeout: 20)
        let xml = try run(["exec-out", "cat", uiDumpPath])
        let reader = HierarchyReader()
        let parser = XMLParser(data: Data(xml.utf8))
        parser.delegate = reader
        guard parser.parse() else {
            throw FocusError(message: "Could not read the projector UI hierarchy")
        }
        return reader
    }

    func openManualFocus() throws {
        try run(["shell", "input", "keyevent", "--longpress", focusKeycode])
        let panel = try dumpUI()
        guard panel.shortcutVisible && panel.centerFocused && panel.shortcutTitle == "Manual Focus" else {
            if panel.shortcutVisible { try? key("KEYCODE_BACK") }
            throw FocusError(message: "The shortcut panel does not have Manual Focus selected at its center; check shortcut customization")
        }
        try key("KEYCODE_DPAD_CENTER")
    }

    func closeFocusOverlay() throws {
        let screen = try dumpUI()
        if screen.manualVisible || screen.shortcutVisible {
            try key("KEYCODE_BACK")
        }
    }

    func switchToMacInput() throws {
        let output = try run(["shell", "am", "start", "-W", "-a", "android.intent.action.VIEW",
                              "-d", macInputURI, "-t", "vnd.android.cursor.item/channel"], timeout: 20)
        guard output.contains("Status: ok") else {
            throw FocusError(message: "Could not switch to the Mac input: \(output.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }
}

private final class FocusWindow: NSWindow {
    var onKey: ((NSEvent) -> Void)?
    override func keyDown(with event: NSEvent) {
        onKey?(event)
    }
}

private func makeMenuBarIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.setStroke()
        NSColor.black.setFill()

        let handle = NSBezierPath()
        handle.lineWidth = 1.5
        handle.lineCapStyle = .round
        handle.move(to: NSPoint(x: 5.6, y: 13.7))
        handle.line(to: NSPoint(x: 5.6, y: 15.0))
        handle.curve(to: NSPoint(x: 7.0, y: 16.4),
                     controlPoint1: NSPoint(x: 5.6, y: 15.8),
                     controlPoint2: NSPoint(x: 6.2, y: 16.4))
        handle.line(to: NSPoint(x: 11.0, y: 16.4))
        handle.curve(to: NSPoint(x: 12.4, y: 15.0),
                     controlPoint1: NSPoint(x: 11.8, y: 16.4),
                     controlPoint2: NSPoint(x: 12.4, y: 15.8))
        handle.line(to: NSPoint(x: 12.4, y: 13.7))
        handle.stroke()

        let body = NSBezierPath(roundedRect: NSRect(x: 2.8, y: 1.8, width: 12.4, height: 12.2),
                                xRadius: 2.3, yRadius: 2.3)
        body.lineWidth = 1.5
        body.stroke()

        let lens = NSBezierPath(ovalIn: NSRect(x: 6.5, y: 6.7, width: 5.0, height: 5.0))
        lens.lineWidth = 1.5
        lens.stroke()
        NSBezierPath(ovalIn: NSRect(x: 8.35, y: 8.55, width: 1.3, height: 1.3)).fill()
        return true
    }
    image.isTemplate = true
    return image
}

private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var window: FocusWindow?
    private var titleLabel: NSTextField?
    private var detailLabel: NSTextField?
    private var timer: Timer?
    private var session = 0
    private var ready = false
    private var adb: Adb?
    private let keyQueue = DispatchQueue(label: "nebula-focus.keys")
    private var keyInFlight = false
    private var focusHotKey: EventHotKeyRef?
    private var macHotKey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = makeMenuBarIcon()
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.toolTip = "Nebula Focus"
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Open Focus  ⌘⌥F", action: #selector(openFocus), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Switch to Mac  ⌘⌥H", action: #selector(switchToMac), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Nebula Focus", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu
        let eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return noErr }
            var received = EventHotKeyID()
            let status = GetEventParameter(event, UInt32(kEventParamDirectObject), UInt32(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &received)
            if status == noErr && received.signature == hotKeySignature {
                let app = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
                switch received.id {
                case 1: app.openFocus()
                case 2: app.switchToMac()
                default: break
                }
            }
            return noErr
        }, 1, [eventType], userData, &eventHandler)
        let focusResult = RegisterEventHotKey(UInt32(kVK_ANSI_F), UInt32(cmdKey | optionKey),
                                              EventHotKeyID(signature: hotKeySignature, id: 1),
                                              GetApplicationEventTarget(), 0, &focusHotKey)
        let macResult = RegisterEventHotKey(UInt32(kVK_ANSI_H), UInt32(cmdKey | optionKey),
                                            EventHotKeyID(signature: hotKeySignature, id: 2),
                                            GetApplicationEventTarget(), 0, &macHotKey)
        if focusResult != noErr || macResult != noErr {
            let shortcuts = [(focusResult, "Cmd+Opt+F"), (macResult, "Cmd+Opt+H")]
                .filter { $0.0 != noErr }.map(\.1).joined(separator: " and ")
            showWindow()
            showError("Could not register \(shortcuts) (another app may use it)")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let focusHotKey { UnregisterEventHotKey(focusHotKey) }
        if let macHotKey { UnregisterEventHotKey(macHotKey) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }

    @objc private func quit() {
        window?.close()
        keyQueue.async {
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    @objc private func openFocus() {
        if window != nil {
            NSApp.activate(ignoringOtherApps: true)
            window?.makeKeyAndOrderFront(nil)
            return
        }
        showWindow()
        titleLabel?.stringValue = "Opening Focus"
        detailLabel?.stringValue = "Connecting to the projector…"
        ready = false
        session += 1
        let currentSession = session
        keyQueue.async {
            do {
                let adb = try Adb()
                let stillOpen = DispatchQueue.main.sync {
                    guard currentSession == self.session, self.window != nil else { return false }
                    self.adb = adb
                    return true
                }
                guard stillOpen else { return }
                try adb.checkDevice()
                try adb.openManualFocus()
                DispatchQueue.main.async {
                    guard currentSession == self.session, self.window != nil else { return }
                    self.ready = true
                    self.titleLabel?.stringValue = "Manual Focus Ready"
                    self.detailLabel?.stringValue = "← / → adjust  ·  q quits  ·  closes after 5s idle"
                    self.resetTimer()
                }
            } catch {
                DispatchQueue.main.async {
                    guard currentSession == self.session, self.window != nil else { return }
                    self.showError(error.localizedDescription)
                }
            }
        }
    }

    @objc private func switchToMac() {
        window?.close()
        keyQueue.async { [weak self] in
            do {
                let adb = try Adb()
                try adb.checkDevice()
                try adb.switchToMacInput()
            } catch {
                DispatchQueue.main.async {
                    self?.showInputError(error.localizedDescription)
                }
            }
        }
    }

    private func showInputError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Could not switch to Mac input"
        alert.informativeText = message
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func showWindow() {
        let frame = NSRect(x: 0, y: 0, width: 390, height: 130)
        let window = FocusWindow(contentRect: frame,
                                 styleMask: [.titled, .closable],
                                 backing: .buffered, defer: false)
        window.title = "Nebula Focus"
        window.center()
        window.delegate = self
        let title = NSTextField(labelWithString: "Opening Focus")
        title.font = .systemFont(ofSize: 19, weight: .semibold)
        title.frame = NSRect(x: 20, y: 70, width: 350, height: 26)
        let detail = NSTextField(labelWithString: "Connecting to the projector…")
        detail.font = .systemFont(ofSize: 12)
        detail.textColor = .secondaryLabelColor
        detail.frame = NSRect(x: 20, y: 36, width: 350, height: 20)
        window.contentView?.addSubview(title)
        window.contentView?.addSubview(detail)
        window.onKey = { [weak self] event in self?.handleKey(event) }
        self.window = window
        titleLabel = title
        detailLabel = detail
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(window)
    }

    private func handleKey(_ event: NSEvent) {
        guard ready else { return }
        if event.characters == "q" {
            window?.close()
            return
        }
        resetTimer()
        let key: String
        switch Int(event.keyCode) {
        case kVK_LeftArrow: key = "KEYCODE_DPAD_LEFT"
        case kVK_RightArrow: key = "KEYCODE_DPAD_RIGHT"
        default: return
        }
        guard let adb else { return }
        // ADB can be slower than macOS key repeat. Drop repeats while it is busy.
        guard !keyInFlight else { return }
        sendKey(key, using: adb)
    }

    private func sendKey(_ key: String, using adb: Adb) {
        keyInFlight = true
        let currentSession = session
        keyQueue.async { [weak self] in
            guard let self else { return }
            let isCurrent = DispatchQueue.main.sync {
                currentSession == self.session && self.window != nil
            }
            guard isCurrent else { return }
            let result: Result<Void, Error>
            do {
                try adb.key(key)
                result = .success(())
            } catch {
                result = .failure(error)
            }
            DispatchQueue.main.async {
                guard currentSession == self.session, self.window != nil else { return }
                self.keyInFlight = false
                switch result {
                case .failure(let error):
                    self.showError(error.localizedDescription)
                case .success:
                    break
                }
            }
        }
    }

    private func resetTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: idleSeconds, repeats: false) { [weak self] _ in
            self?.window?.close()
        }
    }

    private func showError(_ message: String) {
        ready = false
        timer?.invalidate()
        titleLabel?.stringValue = "Focus Error"
        detailLabel?.stringValue = message
        detailLabel?.lineBreakMode = .byWordWrapping
        detailLabel?.maximumNumberOfLines = 3
        detailLabel?.frame = NSRect(x: 20, y: 17, width: 350, height: 54)
    }

    func windowWillClose(_ notification: Notification) {
        if let adb {
            keyQueue.async {
                do {
                    try adb.closeFocusOverlay()
                } catch {
                    NSLog("Nebula Focus: %@", error.localizedDescription)
                }
            }
        }
        timer?.invalidate()
        timer = nil
        ready = false
        keyInFlight = false
        adb = nil
        session += 1
        window = nil
        titleLabel = nil
        detailLabel = nil
    }
}

let application = NSApplication.shared
private let delegate = AppDelegate()
application.delegate = delegate
application.run()
