import AppKit
import CoreGraphics

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output_icns_path> [preview_png_path]\n", stderr)
    exit(1)
}

let outputIcnsPath = CommandLine.arguments[1]
let previewPngPath = CommandLine.arguments.count >= 3 ? CommandLine.arguments[2] : nil

let canvasSize: CGFloat = 1024
let size = Int(canvasSize)
let colorSpace = CGColorSpaceCreateDeviceRGB()

guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}

ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

func rgba(_ rgb: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
    let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
    let b = CGFloat(rgb & 0xFF) / 255.0
    return NSColor(calibratedRed: r, green: g, blue: b, alpha: alpha).cgColor
}

// Official macOS icon geometry: 824x824 rounded square centered in 1024x1024
let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let iconRadius: CGFloat = 185.4
let iconPath = CGPath(roundedRect: iconRect, cornerWidth: iconRadius, cornerHeight: iconRadius, transform: nil)

// Subtle macOS outer drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 26, color: NSColor.black.withAlphaComponent(0.28).cgColor)
ctx.addPath(iconPath)
ctx.setFillColor(rgba(0xFA233B))
ctx.fillPath()
ctx.restoreGState()

// Clip to squircle
ctx.saveGState()
ctx.addPath(iconPath)
ctx.clip()

// Apple Music signature vibrant gradient (top coral-pink to bottom deep crimson)
if let bgGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [rgba(0xFF5C77), rgba(0xFA233B), rgba(0xDC1636)] as CFArray,
    locations: [0.0, 0.55, 1.0]
) {
    ctx.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: 512, y: 924),
        end: CGPoint(x: 512, y: 100),
        options: []
    )
}

// Minimalist 2x2 geometric album-wall glyph in crisp layered white (SF Symbols aesthetic)
let gridSpan: CGFloat = 468
let gap: CGFloat = 40
let tileSize: CGFloat = (gridSpan - gap) / 2.0 // 214
let tileRadius: CGFloat = 44
let originX: CGFloat = (canvasSize - gridSpan) * 0.5
let originY: CGFloat = (canvasSize - gridSpan) * 0.5

// Visual order: (col, rowFromBottom, alpha)
let tiles: [(Int, Int, CGFloat)] = [
    (0, 1, 0.98), // top-left: solid crisp white
    (1, 1, 0.42), // top-right: translucent glass white
    (0, 0, 0.62), // bottom-left: medium frosted white
    (1, 0, 0.92)  // bottom-right: bright white
]

for (col, row, alpha) in tiles {
    let x = originX + CGFloat(col) * (tileSize + gap)
    let y = originY + CGFloat(row) * (tileSize + gap)
    let rect = CGRect(x: x, y: y, width: tileSize, height: tileSize)
    let path = CGPath(roundedRect: rect, cornerWidth: tileRadius, cornerHeight: tileRadius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: rgba(0x8C001A, alpha: 0.22))
    ctx.addPath(path)
    ctx.setFillColor(rgba(0xFFFFFF, alpha: alpha))
    ctx.fillPath()
    ctx.restoreGState()
}

// Subtle top highlight sheen & crisp rim border
ctx.setStrokeColor(rgba(0xFFFFFF, alpha: 0.22))
ctx.setLineWidth(3.0)
ctx.addPath(iconPath)
ctx.strokePath()

ctx.restoreGState()

guard let cgImage = ctx.makeImage() else {
    fputs("Failed to make CGImage\n", stderr)
    exit(1)
}

func pngBytes(from image: CGImage, pixelSize: Int) -> Data? {
    guard let resizedCtx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    resizedCtx.interpolationQuality = .high
    resizedCtx.draw(image, in: CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    guard let resized = resizedCtx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: resized)
    return rep.representation(using: .png, properties: [:])
}

if let previewPngPath, let fullPng = pngBytes(from: cgImage, pixelSize: 1024) {
    try fullPng.write(to: URL(fileURLWithPath: previewPngPath))
}

let icnsEntries: [(String, Int)] = [
    ("icp4", 16),
    ("ic11", 32),
    ("icp5", 32),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var body = Data()
for (ostype, px) in icnsEntries {
    guard let png = pngBytes(from: cgImage, pixelSize: px) else { continue }
    let typeBytes = Array(ostype.utf8)
    let chunkLength = UInt32(8 + png.count).bigEndian
    body.append(contentsOf: typeBytes)
    withUnsafeBytes(of: chunkLength) { body.append(contentsOf: $0) }
    body.append(png)
}

var icnsData = Data()
icnsData.append(contentsOf: Array("icns".utf8))
let totalLength = UInt32(8 + body.count).bigEndian
withUnsafeBytes(of: totalLength) { icnsData.append(contentsOf: $0) }
icnsData.append(body)

try icnsData.write(to: URL(fileURLWithPath: outputIcnsPath))
print("Generated AppIcon.icns at \(outputIcnsPath) (\(icnsData.count) bytes)")
