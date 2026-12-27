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
    private var hddWindow: NSWindow?
    private var hddFilenameField: NSTextField?
    private var hddStateField: NSTextField?
    private var hddReadField: NSTextField?
    private var hddWriteField: NSTextField?
    private var hddReadRateField: NSTextField?
    private var hddWriteRateField: NSTextField?
    private var hddCapacityField: NSTextField?
    private var hddUsageField: NSTextField?
    private var cachedUsageURL: URL?
    private var cachedUsageStamp: Date?
    private var cachedUsageText = "Filesystem usage: unavailable"
    private var hddLastRead: UInt64 = 0
    private var hddLastWritten: UInt64 = 0
    private var hddLastSample = Date()
    private var hddTimer: Timer?
    private var attachedDiskURL: URL?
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
        hddTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshHDDWindow()
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let machine = machine { x8a7_machine_free(machine) }
        machine = nil
        hddTimer?.invalidate()
        hddTimer = nil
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

        let hddButton = NSButton(title: "HDD Window…", target: self, action: #selector(showHDDWindow))
        hddButton.bezelStyle = .rounded
        hddButton.frame = NSRect(x: 650, y: 22, width: 145, height: 32)
        root.addSubview(hddButton)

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
            attachedDiskURL = url
            cachedUsageURL = nil
            cachedUsageStamp = nil
            appendLine(created ? "Created disk image: \(url.lastPathComponent)" : "Disk attached: \(url.lastPathComponent)")
            appendLine(created ? "Created 16 MiB disk image." : "Existing image opened for read/write.")
        } else {
            appendLine("ERROR: Could not open disk image: \(url.lastPathComponent)")
        }
        refreshDiskStatus()
        refreshHardwareStatus()
        refreshHDDWindow()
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
        refreshHDDWindow()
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
        refreshHDDWindow()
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

    @objc private func showHDDWindow() {
        if hddWindow == nil {
            let frame = NSRect(x: 0, y: 0, width: 500, height: 310)
            let panel = NSWindow(contentRect: frame,
                                 styleMask: [.titled, .closable, .miniaturizable],
                                 backing: .buffered, defer: false)
            panel.title = "X8A7 — Virtual HDD"
            panel.center()
            let root = NSView(frame: frame)
            panel.contentView = root

            func addLabel(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat, bold: Bool = false) -> NSTextField {
                let field = NSTextField(labelWithString: text)
                field.font = NSFont(name: bold ? "Menlo-Bold" : "Menlo", size: 12) ?? .systemFont(ofSize: 12)
                field.frame = NSRect(x: x, y: y, width: width, height: 22)
                root.addSubview(field)
                return field
            }

            _ = addLabel("VIRTUAL HARD DISK MONITOR", x: 20, y: 270, width: 460, bold: true)
            hddFilenameField = addLabel("Image: No disk attached", x: 20, y: 230, width: 460)
            hddStateField = addLabel("Activity: IDLE", x: 20, y: 195, width: 460, bold: true)
            hddReadField = addLabel("Total read: 0 B", x: 20, y: 150, width: 220)
            hddWriteField = addLabel("Total written: 0 B", x: 250, y: 150, width: 230)
            hddReadRateField = addLabel("Read rate: 0 B/s", x: 20, y: 115, width: 220)
            hddWriteRateField = addLabel("Write rate: 0 B/s", x: 250, y: 115, width: 230)
            hddCapacityField = addLabel("Image capacity: —", x: 20, y: 75, width: 460)
            hddUsageField = addLabel("Filesystem usage: —", x: 20, y: 45, width: 460)
            _ = addLabel("Usage is calculated from FAT allocation tables when the image contains FAT12/16/32.", x: 20, y: 15, width: 470)
            hddWindow = panel
        }
        refreshHDDWindow()
        hddWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func formatByteCount(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .file)
    }

    private func refreshHDDWindow() {
        guard let machine = machine, let filename = hddFilenameField,
              let state = hddStateField, let readField = hddReadField,
              let writeField = hddWriteField, let readRate = hddReadRateField,
              let writeRate = hddWriteRateField, let capacity = hddCapacityField, let usage = hddUsageField else { return }

        let read = x8a7_machine_disk_read_bytes(machine)
        let written = x8a7_machine_disk_written_bytes(machine)
        let now = Date()
        let elapsed = max(now.timeIntervalSince(hddLastSample), 0.001)
        let readDelta = read >= hddLastRead ? read - hddLastRead : 0
        let writeDelta = written >= hddLastWritten ? written - hddLastWritten : 0
        let readPerSecond = UInt64(Double(readDelta) / elapsed)
        let writePerSecond = UInt64(Double(writeDelta) / elapsed)

        let nameLength = Int(x8a7_machine_disk_name_len(machine))
        if nameLength > 0 {
            var bytes = [UInt8](repeating: 0, count: nameLength)
            let copied = bytes.withUnsafeMutableBufferPointer {
                x8a7_machine_disk_name_copy(machine, $0.baseAddress, $0.count)
            }
            filename.stringValue = "Image: " + String(decoding: bytes.prefix(Int(copied)), as: UTF8.self)
        } else {
            filename.stringValue = "Image: No disk attached"
        }
        state.stringValue = nameLength == 0 ? "Activity: NO DISK" :
            (readDelta > 0 && writeDelta > 0 ? "Activity: READING + WRITING" :
             (readDelta > 0 ? "Activity: READING" :
              (writeDelta > 0 ? "Activity: WRITING" : "Activity: IDLE")))
        readField.stringValue = "Total read: " + formatByteCount(read)
        writeField.stringValue = "Total written: " + formatByteCount(written)
        readRate.stringValue = "Read rate: " + formatByteCount(readPerSecond) + "/s"
        writeRate.stringValue = "Write rate: " + formatByteCount(writePerSecond) + "/s"

        if let url = attachedDiskURL,
           let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attributes[.size] as? NSNumber {
            capacity.stringValue = "Image capacity: " + formatByteCount(size.uint64Value)
            usage.stringValue = filesystemUsageText(for: url)
        } else {
            capacity.stringValue = "Image capacity: —"
            usage.stringValue = "Filesystem usage: unavailable"
        }

        hddLastRead = read
        hddLastWritten = written
        hddLastSample = now
    }


    // Decode FAT12/16/32 allocation tables from a raw disk image. This reports
    // allocated data clusters, not directory-entry file sizes (which can differ).
    private func filesystemUsageText(for url: URL) -> String {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let stamp = attrs?[.modificationDate] as? Date
        if cachedUsageURL == url, cachedUsageStamp == stamp {
            return cachedUsageText
        }
        cachedUsageURL = url
        cachedUsageStamp = stamp
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            cachedUsageText = "Filesystem usage: cannot read image"
            return cachedUsageText
        }
        defer { try? handle.close() }
        do {
            let boot = try handle.read(upToCount: 512) ?? Data()
            func u16(_ offset: Int) -> UInt64 {
                guard offset + 1 < boot.count else { return 0 }
                return UInt64(boot[offset]) | (UInt64(boot[offset + 1]) << 8)
            }
            func u32(_ offset: Int) -> UInt64 {
                guard offset + 3 < boot.count else { return 0 }
                return u16(offset) | (u16(offset + 2) << 16)
            }
            guard boot.count >= 512, boot[510] == 0x55, boot[511] == 0xAA else {
                cachedUsageText = "Filesystem usage: no FAT boot sector detected"
                return cachedUsageText
            }
            let bytesPerSector = u16(11)
            let sectorsPerCluster = u64(13)
            let reserved = u16(14)
            let fatCount = u64(16)
            let rootEntries = u16(17)
            let total16 = u16(19)
            let fat16 = u16(22)
            let total32 = u32(32)
            let fat32 = u32(36)
            let totalSectors = total16 != 0 ? total16 : total32
            let fatSectors = fat16 != 0 ? fat16 : fat32
            guard bytesPerSector >= 512, bytesPerSector <= 4096,
                  sectorsPerCluster > 0, sectorsPerCluster <= 128,
                  reserved > 0, fatCount > 0, fatSectors > 0, totalSectors > 0 else {
                cachedUsageText = "Filesystem usage: invalid FAT geometry"
                return cachedUsageText
            }
            let rootDirSectors = ((rootEntries * 32) + bytesPerSector - 1) / bytesPerSector
            let metadataSectors = UInt64(reserved) + fatCount * fatSectors + rootDirSectors
            guard metadataSectors < totalSectors else {
                cachedUsageText = "Filesystem usage: invalid FAT layout"
                return cachedUsageText
            }
            let dataSectors = totalSectors - metadataSectors
            guard dataSectors > 0 else {
                cachedUsageText = "Filesystem usage: invalid FAT layout"
                return cachedUsageText
            }
            let clusterCount = dataSectors / (sectorsPerCluster * bytesPerSector)
            let fatType = clusterCount < 4085 ? 12 : (clusterCount < 65525 ? 16 : 32)
            let fatOffset = UInt64(reserved) * bytesPerSector
            let fatByteCount = fatSectors * bytesPerSector
            guard fatByteCount <= 64 * 1024 * 1024 else {
                cachedUsageText = "Filesystem usage: FAT table too large to inspect"
                return cachedUsageText
            }
            try handle.seek(toOffset: fatOffset)
            let fat = try handle.read(upToCount: Int(fatByteCount)) ?? Data()
            let count = Int(min(clusterCount, UInt64(Int.max - 2)))
            var allocated: UInt64 = 0
            if fatType == 12 {
                for cluster in 2..<(count + 2) {
                    let offset = cluster + cluster / 2
                    guard offset + 1 < fat.count else { break }
                    let pair = UInt16(fat[offset]) | (UInt16(fat[offset + 1]) << 8)
                    let value = cluster % 2 == 0 ? (pair & 0x0FFF) : (pair >> 4)
                    if value >= 0x002 && value < 0x0FF7 { allocated += 1 }
                }
            } else if fatType == 16 {
                for cluster in 2..<(count + 2) {
                    let offset = cluster * 2
                    guard offset + 1 < fat.count else { break }
                    let value = UInt16(fat[offset]) | (UInt16(fat[offset + 1]) << 8)
                    if value >= 0x0002 && value < 0xFFF7 { allocated += 1 }
                }
            } else {
                for cluster in 2..<(count + 2) {
                    let offset = cluster * 4
                    guard offset + 3 < fat.count else { break }
                    let value = (UInt32(fat[offset]) | (UInt32(fat[offset + 1]) << 8) |
                                 (UInt32(fat[offset + 2]) << 16) | (UInt32(fat[offset + 3]) << 24)) & 0x0FFFFFFF
                    if value >= 0x00000002 && value < 0x0FFFFFF7 { allocated += 1 }
                }
            }
            let clusterBytes = sectorsPerCluster * bytesPerSector
            let used = allocated * clusterBytes
            let total = clusterCount * clusterBytes
            let free = total > used ? total - used : 0
            cachedUsageText = "FAT\(fatType) · Used: \(formatByteCount(used)) · Free: \(formatByteCount(free))"
            return cachedUsageText
        } catch {
            cachedUsageText = "Filesystem usage: read error"
            return cachedUsageText
        }
    }

    private func u64(_ value: UInt64) -> UInt64 { value }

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
