import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var console: NSTextView!
    private var statusField: NSTextField!
    private var diskField: NSTextField!
    private var diskStatsField: NSTextField!
    private var hardwareField: NSTextField!
    private var memoryAddressField: NSTextField!
    private var memoryOutputField: NSTextField!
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
        appendLine("Disk controller: no image attached.")
        appendLine("Press Power On to execute the guest bring-up program.")
        updateStatus(machine == nil ? "Machine Unavailable" : "Powered Off")
        refreshDiskStatus()
        refreshHardwareStatus()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let machine = machine { x8a7_machine_free(machine) }
        machine = nil
    }

    private func buildWindow() {
        let frame = NSRect(x: 0, y: 0, width: 820, height: 570)
        window = NSWindow(contentRect: frame,
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "MacDosEmu — X8A7-6432"
        window.minSize = NSSize(width: 650, height: 470)
        window.center()

        let root = NSView(frame: frame)
        root.autoresizingMask = [.width, .height]
        window.contentView = root

        let title = NSTextField(labelWithString: "X8A7-6432  /  MACINTOSH EDITION")
        title.font = NSFont(name: "Menlo-Bold", size: 15) ?? .boldSystemFont(ofSize: 15)
        title.frame = NSRect(x: 22, y: 528, width: 500, height: 22)
        root.addSubview(title)

        statusField = NSTextField(labelWithString: "Powered Off")
        statusField.alignment = .right
        statusField.frame = NSRect(x: 590, y: 528, width: 208, height: 22)
        statusField.autoresizingMask = [.minXMargin]
        root.addSubview(statusField)

        let diskTitle = NSTextField(labelWithString: "STORAGE DEVICE")
        diskTitle.font = .boldSystemFont(ofSize: 11)
        diskTitle.frame = NSRect(x: 22, y: 492, width: 150, height: 18)
        root.addSubview(diskTitle)

        diskField = NSTextField(labelWithString: "No virtual disk attached")
        diskField.font = NSFont(name: "Menlo", size: 11) ?? .systemFont(ofSize: 11)
        diskField.frame = NSRect(x: 165, y: 492, width: 620, height: 18)
        diskField.autoresizingMask = [.width]
        root.addSubview(diskField)

        let createDiskButton = NSButton(title: "Create Disk…", target: self, action: #selector(createDisk))
        createDiskButton.bezelStyle = .rounded
        createDiskButton.frame = NSRect(x: 22, y: 452, width: 115, height: 30)
        root.addSubview(createDiskButton)

        let attachDiskButton = NSButton(title: "Attach Disk…", target: self, action: #selector(attachDisk))
        attachDiskButton.bezelStyle = .rounded
        attachDiskButton.frame = NSRect(x: 145, y: 452, width: 115, height: 30)
        root.addSubview(attachDiskButton)

        let writeButton = NSButton(title: "Write Test Sector", target: self, action: #selector(writeTestSector))
        writeButton.bezelStyle = .rounded
        writeButton.frame = NSRect(x: 270, y: 452, width: 145, height: 30)
        root.addSubview(writeButton)

        let readButton = NSButton(title: "Read Sector", target: self, action: #selector(readSector))
        readButton.bezelStyle = .rounded
        readButton.frame = NSRect(x: 425, y: 452, width: 110, height: 30)
        root.addSubview(readButton)

        diskStatsField = NSTextField(labelWithString: "Read: 0 B    Written: 0 B")
        diskStatsField.font = NSFont(name: "Menlo", size: 10) ?? .systemFont(ofSize: 10)
        diskStatsField.frame = NSRect(x: 545, y: 458, width: 245, height: 18)
        diskStatsField.autoresizingMask = [.width]
        root.addSubview(diskStatsField)

        let hardwareLabel = NSTextField(labelWithString: "HARDWARE")
        hardwareLabel.font = .boldSystemFont(ofSize: 10)
        hardwareLabel.frame = NSRect(x: 22, y: 428, width: 90, height: 16)
        root.addSubview(hardwareLabel)

        hardwareField = NSTextField(labelWithString: "CPU: —    RAM: —    DISK: —")
        hardwareField.font = NSFont(name: "Menlo", size: 10) ?? .systemFont(ofSize: 10)
        hardwareField.frame = NSRect(x: 112, y: 428, width: 686, height: 16)
        hardwareField.autoresizingMask = [.width]
        root.addSubview(hardwareField)

        let memoryLabel = NSTextField(labelWithString: "RAM ADDRESS (HEX)")
        memoryLabel.font = .boldSystemFont(ofSize: 10)
        memoryLabel.frame = NSRect(x: 22, y: 398, width: 125, height: 18)
        root.addSubview(memoryLabel)

        memoryAddressField = NSTextField(string: "00000000")
        memoryAddressField.font = NSFont(name: "Menlo", size: 10) ?? .systemFont(ofSize: 10)
        memoryAddressField.frame = NSRect(x: 150, y: 394, width: 100, height: 24)
        root.addSubview(memoryAddressField)

        let inspectButton = NSButton(title: "Inspect RAM", target: self, action: #selector(inspectMemory))
        inspectButton.bezelStyle = .rounded
        inspectButton.frame = NSRect(x: 260, y: 392, width: 105, height: 28)
        root.addSubview(inspectButton)

        memoryOutputField = NSTextField(labelWithString: "00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00")
        memoryOutputField.font = NSFont(name: "Menlo", size: 10) ?? .systemFont(ofSize: 10)
        memoryOutputField.frame = NSRect(x: 375, y: 398, width: 423, height: 18)
        memoryOutputField.autoresizingMask = [.width]
        root.addSubview(memoryOutputField)

        let scroll = NSScrollView(frame: NSRect(x: 22, y: 70, width: 776, height: 310))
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

    @objc private func createDisk() {
        guard let machine = machine else { return }
        let panel = NSSavePanel()
        panel.title = "Create X8A7 Disk Image"
        panel.nameFieldStringValue = "X8A7-Disk.img"
        panel.allowedContentTypes = [.data]
        panel.canCreateDirectories = true
        panel.message = "Choose where to create a new 16 MiB disk image."
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let self = self else { return }
            let opened = url.path.withCString {
                x8a7_machine_disk_open(machine, $0, true, 16 * 1024 * 1024)
            }
            self.reportDiskOpen(opened, url: url, created: true)
        }
    }

    @objc private func attachDisk() {
        guard let machine = machine else { return }
        let panel = NSOpenPanel()
        panel.title = "Attach Existing Disk Image"
        panel.message = "Select an existing disk image (.img, .ima, .dsk, or raw image file)."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.data]
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let self = self else { return }
            let opened = url.path.withCString {
                x8a7_machine_disk_open(machine, $0, false, 0)
            }
            self.reportDiskOpen(opened, url: url, created: false)
        }
    }

    private func reportDiskOpen(_ opened: Bool, url: URL, created: Bool) {
        if opened {
            appendLine(created ? "Created disk image: \(url.lastPathComponent)" : "Disk attached: \(url.lastPathComponent)")
            appendLine(created ? "Created 16 MiB disk image." : "Existing image opened for read/write.")
        } else {
            appendLine("ERROR: Could not open disk image: \(url.lastPathComponent)")
        }
        refreshDiskStatus()
        refreshHardwareStatus()
    }

    @objc private func writeTestSector() {
        guard let machine = machine else { return }
        var sector = [UInt8](repeating: 0, count: 512)
        let marker = Array("X8A7 DISK TEST / SECTOR 0\n".utf8)
        sector.replaceSubrange(0..<marker.count, with: marker)
        let success = sector.withUnsafeBufferPointer {
            x8a7_machine_disk_write_sector(machine, $0.baseAddress, $0.count)
        }
        appendLine(success ? "Wrote 512 bytes to virtual disk sector 0." : "Disk write failed: attach a writable disk image first.")
        refreshDiskStatus()
    }

    @objc private func readSector() {
        guard let machine = machine else { return }
        var sector = [UInt8](repeating: 0, count: 512)
        let success = sector.withUnsafeMutableBufferPointer {
            x8a7_machine_disk_read_sector(machine, $0.baseAddress, $0.count)
        }
        if success {
            let preview = String(decoding: sector.prefix(64).prefix(while: { $0 != 0 }), as: UTF8.self)
            appendLine("Read 512 bytes from virtual disk sector 0.")
            appendLine("Sector preview: \(preview)")
        } else {
            appendLine("Disk read failed: attach an image containing at least 512 bytes.")
        }
        refreshDiskStatus()
    }

    private func refreshDiskStatus() {
        guard let machine = machine else { return }
        let count = Int(x8a7_machine_disk_name_len(machine))
        if count > 0 {
            var bytes = [UInt8](repeating: 0, count: count)
            let copied = bytes.withUnsafeMutableBufferPointer {
                x8a7_machine_disk_name_copy(machine, $0.baseAddress, $0.count)
            }
            diskField.stringValue = String(decoding: bytes.prefix(Int(copied)), as: UTF8.self)
        } else {
            diskField.stringValue = "No virtual disk attached"
        }
        let read = x8a7_machine_disk_read_bytes(machine)
        let written = x8a7_machine_disk_written_bytes(machine)
        diskStatsField.stringValue = "Read: \(read) B    Written: \(written) B"
    }

    private func refreshHardwareStatus() {
        guard let machine = machine else { return }
        let cpu = x8a7_machine_device_ready(machine, 0) ? "READY" : "OFFLINE"
        let ram = x8a7_machine_device_ready(machine, 1) ? "READY" : "OFFLINE"
        let disk = x8a7_machine_device_ready(machine, 2) ? "ATTACHED" : "NOT ATTACHED"
        hardwareField.stringValue = "CPU: \(cpu)    RAM: \(ram)    VIRTUAL DISK: \(disk)"
    }

    @objc private func inspectMemory() {
        guard let machine = machine else { return }
        let rawAddress = memoryAddressField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = rawAddress.hasPrefix("0x") ? String(rawAddress.dropFirst(2)) : rawAddress
        guard let address = UInt(cleaned, radix: 16), address <= UInt(Int.max) else {
            memoryOutputField.stringValue = "INVALID ADDRESS"
            return
        }
        var bytes: [String] = []
        let baseAddress = Int(address)
        for offset in 0..<16 {
            let (location, overflow) = baseAddress.addingReportingOverflow(offset)
            if overflow {
                bytes.append("--")
                continue
            }
            var value: UInt8 = 0
            if x8a7_machine_read_byte(machine, location, &value) {
                bytes.append(String(format: "%02X", value))
            } else {
                bytes.append("--")
            }
        }
        memoryOutputField.stringValue = bytes.joined(separator: " ")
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
        appendLine("Machine reset. Guest RAM cleared; attached disk image retained.")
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
        console.string = console.string + line + "\n"
        console.scrollToEndOfDocument(nil)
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
