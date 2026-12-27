import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var console: NSTextView!
    private var statusField: NSTextField!
    private var machine: UnsafeMutableRawPointer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        machine = x8a7_machine_new()
        buildWindow()
        appendLine("MacDosEmu — X8A7-6432")
        appendLine("Native macOS front end. Rust CPU core is ready.")
        if let machine = machine {
            let ramMiB = x8a7_machine_ram_size(machine) / (1024 * 1024)
            appendLine("Guest RAM: \(ramMiB) MiB allocated by the Rust machine.")
        } else {
            appendLine("ERROR: The Rust machine could not allocate guest RAM.")
        }
        appendLine("Press Power On to execute the guest bring-up program.")
        updateStatus(machine == nil ? "Machine Unavailable" : "Powered Off")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let machine = machine { x8a7_machine_free(machine) }
        machine = nil
    }

    private func buildWindow() {
        let frame = NSRect(x: 0, y: 0, width: 760, height: 500)
        window = NSWindow(contentRect: frame,
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "MacDosEmu — X8A7-6432"
        window.minSize = NSSize(width: 560, height: 360)
        window.center()

        let root = NSView(frame: frame)
        root.autoresizingMask = [.width, .height]
        window.contentView = root

        let title = NSTextField(labelWithString: "X8A7-6432  /  MACINTOSH EDITION")
        title.font = NSFont(name: "Menlo-Bold", size: 15) ?? .boldSystemFont(ofSize: 15)
        title.frame = NSRect(x: 22, y: 452, width: 500, height: 22)
        root.addSubview(title)

        statusField = NSTextField(labelWithString: "Powered Off")
        statusField.alignment = .right
        statusField.frame = NSRect(x: 550, y: 452, width: 185, height: 22)
        statusField.autoresizingMask = [.minXMargin]
        root.addSubview(statusField)

        let scroll = NSScrollView(frame: NSRect(x: 22, y: 70, width: 716, height: 365))
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.autoresizingMask = [.width, .height]
        console = NSTextView(frame: scroll.bounds)
        console.isEditable = false
        console.isSelectable = true
        console.font = NSFont(name: "Menlo", size: 12) ?? .monospacedSystemFont(ofSize: 12, weight: .regular)
        console.textColor = NSColor(calibratedRed: 0.78, green: 0.91, blue: 0.72, alpha: 1)
        console.backgroundColor = NSColor(calibratedRed: 0.10, green: 0.13, blue: 0.10, alpha: 1)
        console.textContainerInset = NSSize(width: 12, height: 12)
        scroll.documentView = console
        root.addSubview(scroll)

        let powerButton = NSButton(title: "Power On", target: self, action: #selector(powerOn))
        powerButton.bezelStyle = .rounded
        powerButton.frame = NSRect(x: 22, y: 22, width: 110, height: 32)
        root.addSubview(powerButton)

        let stepButton = NSButton(title: "Single Step", target: self, action: #selector(singleStep))
        stepButton.bezelStyle = .rounded
        stepButton.frame = NSRect(x: 142, y: 22, width: 110, height: 32)
        root.addSubview(stepButton)

        let resetButton = NSButton(title: "Reset", target: self, action: #selector(resetMachine))
        resetButton.bezelStyle = .rounded
        resetButton.frame = NSRect(x: 262, y: 22, width: 90, height: 32)
        root.addSubview(resetButton)
    }

    @objc private func powerOn() {
        guard let machine = machine else { return }
        let steps = x8a7_machine_run(machine)
        displayGuestConsole()
        updateStatus("Halted · \(steps) instructions")
    }

    @objc private func singleStep() {
        guard let machine = machine else { return }
        let steps = x8a7_machine_step(machine)
        displayGuestConsole()
        let halted = x8a7_machine_is_halted(machine)
        updateStatus(halted ? "Halted · \(steps) instructions" : "Running · \(steps) instructions")
    }

    @objc private func resetMachine() {
        guard let machine = machine else { return }
        x8a7_machine_reset(machine)
        console.string = ""
        appendLine("Machine reset. Guest RAM cleared.")
        updateStatus("Powered Off")
    }

    private func displayGuestConsole() {
        guard let machine = machine else { return }
        let count = Int(x8a7_machine_console_len(machine))
        guard count > 0 else { return }
        var bytes = [UInt8](repeating: 0, count: count)
        let copied = bytes.withUnsafeMutableBufferPointer {
            x8a7_machine_console_copy(machine, $0.baseAddress, $0.count)
        }
        let text = String(decoding: bytes.prefix(Int(copied)), as: UTF8.self)
        console.string = text
        console.scrollToEndOfDocument(nil)
    }

    private func appendLine(_ line: String) {
        let current = console.string
        console.string = current + line + "\n"
    }

    private func updateStatus(_ value: String) {
        statusField.stringValue = value
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.setActivationPolicy(.regular)
application.delegate = delegate
application.run()
