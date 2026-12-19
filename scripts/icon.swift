import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = CGFloat(pixels) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
    }
    box(100, 100, 824, 824, 185, NSColor(srgbRed: 0.153, green: 0.286, blue: 0.427, alpha: 1))
    let pale = NSColor(white: 1, alpha: 0.38)
    box(262, 690, 500, 96, 34, pale)
    box(262, 386, 500, 270, 44, .white)
    box(262, 238, 500, 114, 34, pale)
    let mark = NSColor(srgbRed: 0.851, green: 0.282, blue: 0.169, alpha: 1)
    box(206, 506, 612, 30, 15, mark)
    box(172, 482, 78, 78, 39, mark)
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try! draw(size).write(to: folder.appending(path: "icon_\(size)x\(size).png"))
    try! draw(size * 2).write(to: folder.appending(path: "icon_\(size)x\(size)@2x.png"))
}
