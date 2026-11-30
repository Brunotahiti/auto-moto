// Assemble plusieurs captures côte à côte pour une relecture rapide.
// Usage : swift tools/planche.swift sortie.png image1.png image2.png …
import AppKit

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else { exit(1) }
let images = arguments.dropFirst().compactMap { NSImage(contentsOfFile: $0) }
let width: CGFloat = 520
let heights = images.map { $0.size.height / $0.size.width * width }
let total = NSSize(width: width * CGFloat(images.count) + 12 * CGFloat(images.count - 1), height: heights.max() ?? 0)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(total.width), pixelsHigh: Int(total.height), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor.darkGray.setFill()
NSRect(origin: .zero, size: total).fill()
var x: CGFloat = 0
for (image, height) in zip(images, heights) {
    image.draw(in: NSRect(x: x, y: total.height - height, width: width, height: height))
    x += width + 12
}
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: arguments[0]))
