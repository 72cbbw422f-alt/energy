import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let context = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("Could not create icon drawing context")
}

let bounds = CGRect(x: 0, y: 0, width: size, height: size)
context.setFillColor(CGColor(red: 0.018, green: 0.025, blue: 0.042, alpha: 1))
context.fill(bounds)

// A restrained amber halo gives the mark the same warm energy as the in-app logo.
let glowColors = [
    CGColor(red: 0.95, green: 0.30, blue: 0.06, alpha: 0.24),
    CGColor(red: 0.95, green: 0.30, blue: 0.06, alpha: 0.0)
] as CFArray
let locations: [CGFloat] = [0, 1]
if let gradient = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: locations) {
    context.drawRadialGradient(
        gradient,
        startCenter: CGPoint(x: 512, y: 512), startRadius: 12,
        endCenter: CGPoint(x: 512, y: 512), endRadius: 470,
        options: [.drawsAfterEndLocation]
    )
}

let points: [CGPoint] = [
    CGPoint(x: 142, y: 512), CGPoint(x: 252, y: 512),
    CGPoint(x: 300, y: 512), CGPoint(x: 340, y: 390),
    CGPoint(x: 382, y: 650), CGPoint(x: 430, y: 300),
    CGPoint(x: 480, y: 730), CGPoint(x: 530, y: 220),
    CGPoint(x: 580, y: 730), CGPoint(x: 630, y: 300),
    CGPoint(x: 680, y: 650), CGPoint(x: 724, y: 390),
    CGPoint(x: 770, y: 512), CGPoint(x: 882, y: 512)
]
let path = CGMutablePath()
path.move(to: points[0])
for point in points.dropFirst() { path.addLine(to: point) }

context.saveGState()
context.addPath(path)
context.setLineCap(.round)
context.setLineJoin(.round)
context.setStrokeColor(CGColor(red: 1.0, green: 0.53, blue: 0.20, alpha: 0.92))
context.setLineWidth(76)
context.setShadow(
    offset: .zero,
    blur: 46,
    color: CGColor(red: 1.0, green: 0.34, blue: 0.06, alpha: 0.78)
)
context.strokePath()
context.restoreGState()

context.saveGState()
context.addPath(path)
context.setLineCap(.round)
context.setLineJoin(.round)
context.setStrokeColor(CGColor(red: 1.0, green: 0.62, blue: 0.31, alpha: 1))
context.setLineWidth(25)
context.setShadow(
    offset: .zero,
    blur: 11,
    color: CGColor(red: 1.0, green: 0.47, blue: 0.16, alpha: 0.92)
)
context.strokePath()
context.restoreGState()

context.saveGState()
context.addPath(path)
context.setLineCap(.round)
context.setLineJoin(.round)
context.setStrokeColor(CGColor(red: 1.0, green: 0.78, blue: 0.53, alpha: 0.72))
context.setLineWidth(5)
context.strokePath()
context.restoreGState()

guard let image = context.makeImage() else { fatalError("Could not render icon") }
let output = URL(fileURLWithPath: "LUMA/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
try FileManager.default.createDirectory(
    at: output.deletingLastPathComponent(),
    withIntermediateDirectories: true
)
guard let destination = CGImageDestinationCreateWithURL(
    output as CFURL, UTType.png.identifier as CFString, 1, nil
) else { fatalError("Could not create PNG destination") }
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Could not write app icon") }
print("Generated 1024×1024 LUMA waveform app icon at \(output.path)")
