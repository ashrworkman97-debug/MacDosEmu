import AppKit

let output = CommandLine.arguments.dropFirst().first ?? "build/AppIcon.iconset"
let fileManager = FileManager.default
try fileManager.createDirectory(atPath: output, withIntermediateDirectories: true, attributes: nil)

let sizes = [16, 32, 64, 128, 256, 512, 1024]
for size in sizes {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let bounds = NSRect(x: 0, y: 0, width: size, height: size)

    NSColor(calibratedRed: 0.78, green: 0.72, blue: 0.58, alpha: 1).setFill()
    NSBezierPath(roundedRect: bounds.insetBy(dx: size * 0.04, dy: size * 0.04),
                 xRadius: size * 0.19, yRadius: size * 0.19).fill()

    let bezel = NSRect(x: size * 0.14, y: size * 0.25, width: size * 0.72, height: size * 0.57)
    NSColor(calibratedRed: 0.27, green: 0.28, blue: 0.25, alpha: 1).setFill()
    NSBezierPath(roundedRect: bezel, xRadius: size * 0.07, yRadius: size * 0.07).fill()

    let screen = bezel.insetBy(dx: size * 0.055, dy: size * 0.055)
    NSColor(calibratedRed: 0.09, green: 0.13, blue: 0.10, alpha: 1).setFill()
    NSBezierPath(roundedRect: screen, xRadius: size * 0.025, yRadius: size * 0.025).fill()

    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let fontSize = CGFloat(size) * 0.145
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont(name: "Menlo-Bold", size: fontSize) ?? NSFont.boldSystemFont(ofSize: fontSize),
        .foregroundColor: NSColor(calibratedRed: 0.77, green: 0.91, blue: 0.68, alpha: 1),
        .paragraphStyle: paragraph
    ]
    let label = "X8A7" as NSString
    label.draw(in: NSRect(x: screen.minX, y: screen.midY - fontSize * 0.55,
                          width: screen.width, height: fontSize * 1.3), withAttributes: attributes)

    NSColor(calibratedRed: 0.48, green: 0.45, blue: 0.37, alpha: 1).setFill()
    NSBezierPath(rect: NSRect(x: size * 0.43, y: size * 0.16, width: size * 0.14, height: size * 0.09)).fill()
    NSBezierPath(roundedRect: NSRect(x: size * 0.29, y: size * 0.10, width: size * 0.42, height: size * 0.07),
                 xRadius: size * 0.025, yRadius: size * 0.025).fill()

    image.unlockFocus()
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Could not render icon at \(size) pixels")
    }

    let suffix = size == 16 ? "16x16" : size == 32 ? "32x32" : size == 64 ? "64x64" : size == 128 ? "128x128" : size == 256 ? "256x256" : size == 512 ? "512x512" : "512x512@2x"
    let path = "\(output)/icon_\(suffix).png"
    try png.write(to: URL(fileURLWithPath: path))
}
