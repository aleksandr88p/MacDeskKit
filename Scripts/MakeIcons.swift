import AppKit
import CoreGraphics

// Run from the repository root with: swift Scripts/MakeIcons.swift
let assets = URL(fileURLWithPath: "Assets", isDirectory: true)
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func mark() -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 64, y: 17))
    path.addCurve(to: CGPoint(x: 43, y: 16), control1: CGPoint(x: 54, y: 17), control2: CGPoint(x: 50, y: 12))
    path.addCurve(to: CGPoint(x: 12, y: 67), control1: CGPoint(x: 26, y: 21), control2: CGPoint(x: 12, y: 47))
    path.addCurve(to: CGPoint(x: 42, y: 100), control1: CGPoint(x: 12, y: 86), control2: CGPoint(x: 24, y: 100))
    path.addCurve(to: CGPoint(x: 64, y: 96), control1: CGPoint(x: 51, y: 100), control2: CGPoint(x: 58, y: 96))
    // The gear completes the same silhouette on the right.
    let gearOutline = [
        CGPoint(x: 70, y: 97), CGPoint(x: 73, y: 108), CGPoint(x: 85, y: 105),
        CGPoint(x: 86, y: 94), CGPoint(x: 93, y: 90), CGPoint(x: 104, y: 94), CGPoint(x: 111, y: 84),
        CGPoint(x: 105, y: 75), CGPoint(x: 107, y: 68), CGPoint(x: 118, y: 64), CGPoint(x: 118, y: 52),
        CGPoint(x: 107, y: 48), CGPoint(x: 104, y: 40), CGPoint(x: 110, y: 31), CGPoint(x: 102, y: 22),
        CGPoint(x: 92, y: 26), CGPoint(x: 85, y: 22), CGPoint(x: 84, y: 12), CGPoint(x: 72, y: 9),
        CGPoint(x: 68, y: 17)
    ]
    for point in gearOutline { path.addLine(to: point) }
    path.closeSubpath()
    path.addEllipse(in: CGRect(x: 53, y: 46, width: 25, height: 25))
    // An angled leaf with a pointed end gives the apple its own silhouette.
    path.move(to: CGPoint(x: 50, y: 105))
    path.addQuadCurve(to: CGPoint(x: 56, y: 119), control: CGPoint(x: 51, y: 114))
    path.addQuadCurve(to: CGPoint(x: 77, y: 125), control: CGPoint(x: 63, y: 126))
    path.addQuadCurve(to: CGPoint(x: 50, y: 105), control: CGPoint(x: 75, y: 106))
    path.closeSubpath()
    return path
}

let symbol = mark()
var menuBounds = CGRect(x: 0, y: 0, width: 128, height: 128)
let pdf = CGContext(assets.appendingPathComponent("MenuMark.pdf") as CFURL, mediaBox: &menuBounds, nil)!
pdf.beginPDFPage(nil)
pdf.setFillColor(gray: 0, alpha: 1)
pdf.addPath(symbol)
pdf.fillPath(using: .evenOdd)
pdf.endPDFPage()
pdf.closePDF()

func gradient(in context: CGContext, colors: [CGColor], from start: CGPoint, to end: CGPoint) {
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: start, end: end,
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func iconPNG(pixels: Int) -> Data {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                            bytesPerRow: pixels * 4, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 128
    context.scaleBy(x: scale, y: scale)
    let tile = CGPath(roundedRect: CGRect(x: 9, y: 9, width: 110, height: 110),
                      cornerWidth: 26, cornerHeight: 26, transform: nil)
    context.addPath(tile)
    context.clip()
    gradient(in: context, colors: [
        CGColor(srgbRed: 0.05, green: 0.37, blue: 0.38, alpha: 1),
        CGColor(srgbRed: 0.08, green: 0.12, blue: 0.24, alpha: 1)
    ], from: CGPoint(x: 26, y: 112), to: CGPoint(x: 105, y: 18))
    context.addPath(tile)
    context.setStrokeColor(CGColor(gray: 1, alpha: 0.27))
    context.setLineWidth(1)
    context.strokePath()

    context.translateBy(x: 20, y: 19)
    context.scaleBy(x: 0.69, y: 0.69)
    context.addPath(symbol)
    context.clip(using: .evenOdd)
    gradient(in: context, colors: [
        CGColor(srgbRed: 0.96, green: 1, blue: 0.96, alpha: 1),
        CGColor(srgbRed: 0.60, green: 0.91, blue: 0.82, alpha: 1)
    ], from: CGPoint(x: 48, y: 104), to: CGPoint(x: 76, y: 20))
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

func header(_ tag: String, size: Int) -> Data {
    var data = Data(tag.utf8)
    var length = UInt32(size + 8).bigEndian
    withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
    return data
}

let formats = [
    ("icp4", 16), ("icp5", 32), ("ic07", 128), ("ic08", 256), ("ic09", 512),
    ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512), ("ic10", 1024)
]
var contents = Data()
for (tag, pixels) in formats {
    let png = iconPNG(pixels: pixels)
    contents.append(header(tag, size: png.count))
    contents.append(png)
}
try (header("icns", size: contents.count) + contents).write(to: assets.appendingPathComponent("AppIcon.icns"))
