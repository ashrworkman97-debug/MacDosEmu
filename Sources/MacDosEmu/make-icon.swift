import AppKit

let output = CommandLine.arguments.dropFirst().first ?? "build/AppIcon.iconset"
try FileManager.default.createDirectory(atPath: output, withIntermediateDirectories: true, attributes: nil)

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, size) in entries {
    let image = NSImage(size: NSSize(width: CGFloat(size), height: CGFloat(size)))
    image.lockFocus()

    let bounds = NSRect(x: 0, y: 0, width: CGFloat(size), height: CGFloat(size))
    NSColor(calibratedRed: 0.78, green: 0.72, blue: 0.58, alpha: 1).setFill()
    NSBezierPath(roundedRect: bounds.insetBy(dx: CGFloat(size) * 0.04, dy: CGFloat(size) * 0.04),
                 xRadius: CGFloat(size) * 0.19, yRadius: CGFloat(size) * 0.19).fill()

    let bezel = NSRect(x: CGFloat(size) * 0.14, y: CGFloat(size) * 0.25, width: CGFloat(size) * 0.72, height: CGFloat(size) * 0.57)
    NSColor(calibratedRed: 0.27, green: 0.28, blue: 0.25, alpha: 1).setFill()
    NSBezierPath(roundedRect: bezel, xRadius: CGFloat(size) * 0.07, yRadius: CGFloat(size) * 0.07).fill()

    let screen = bezel.insetBy(dx: CGFloat(size) * 0.055, dy: CGFloat(size) * 0.055)
    NSColor(calibratedRed: 0.09, green: 0.13, blue: 0.10, alpha: 1).setFill()
    NSBezierPath(roundedRect: screen, xRadius: CGFloat(size) * 0.025, yRadius: CGFloat(size) * 0.025).fill()

    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let fontSize = CGFloat(size) * 0.145
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont(name: "Menlo-Bold", size: fontSize) ?? NSFont.boldSystemFont(ofSize: fontSize),
        .foregroundColor: NSColor(calibratedRed: 0.77, green: 0.91, blue: 0.68, alpha: 1),
        .paragraphStyle: paragraph
    ]
    ("X8A7" as NSString).draw(in: NSRect(x: screen.minX, y: screen.midY - fontSize * 0.55,
                                         width: screen.width, height: fontSize * 1.3),
                              withAttributes: attributes)

    NSColor(calibratedRed: 0.48, green: 0.45, blue: 0.37, alpha: 1).setFill()
    NSBezierPath(rect: NSRect(x: CGFloat(size) * 0.43, y: CGFloat(size) * 0.16, width: CGFloat(size) * 0.14, height: CGFloat(size) * 0.09)).fill()
    NSBezierPath(roundedRect: NSRect(x: CGFloat(size) * 0.29, y: CGFloat(size) * 0.10, width: CGFloat(size) * 0.42, height: CGFloat(size) * 0.07),
                 xRadius: CGFloat(size) * 0.025, yRadius: CGFloat(size) * 0.025).fill()

    image.unlockFocus()
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Could not render icon at \(size) pixels")
    }
    try png.write(to: URL(fileURLWithPath: "\(output)/\(filename)"))
}
