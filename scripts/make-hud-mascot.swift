// Draws the dog the correction badge shows into Resources/HUD, from Resources/mascot.png.
// Run from the repository root: swift scripts/make-hud-mascot.swift
//
// Three faces: as drawn, eyes closed for a blink, and smiling eyes with blush for a finished
// correction. The eyes are painted over with the face's own color and redrawn as short strokes
// in the ink's color, tilted with the head. Each face is written at 1x and 2x for a badge
// 40 points tall.
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: "Resources/mascot.png") as CFURL, nil)!
let mascot = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let width = mascot.width, height = mascot.height
let points = 40.0
let output = URL(fileURLWithPath: "Resources/HUD", isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

// Rows run top-down in this buffer, matching image coordinates.
var rgba = [UInt8](repeating: 0, count: width * height * 4)
do {
    let context = CGContext(data: &rgba, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(mascot, in: CGRect(x: 0, y: 0, width: width, height: height))
}
func pixel(_ x: Int, _ y: Int) -> (r: Double, g: Double, b: Double, a: Double) {
    let i = (y * width + x) * 4
    let a = Double(rgba[i + 3]) / 255
    guard a > 0 else { return (0, 0, 0, 0) }
    return (Double(rgba[i]) / 255 / a, Double(rgba[i + 1]) / 255 / a, Double(rgba[i + 2]) / 255 / a, a)
}
func isInk(_ x: Int, _ y: Int) -> Bool {
    let p = pixel(x, y)
    return p.a > 0.5 && 0.3 * p.r + 0.59 * p.g + 0.11 * p.b < 0.35
}

/// The dark dot inside a box (image coordinates): its center and radius.
func eye(_ box: (x: Int, y: Int, w: Int, h: Int)) -> (x: Double, y: Double, r: Double) {
    var sx = 0.0, sy = 0.0, n = 0.0
    for y in box.y..<(box.y + box.h) {
        for x in box.x..<(box.x + box.w) where isInk(x, y) {
            sx += Double(x); sy += Double(y); n += 1
        }
    }
    return (sx / n, sy / n, (n / .pi).squareRoot())
}
let eyes = [eye((355, 285, 75, 75)), eye((590, 215, 75, 75))]
let tilt = atan2(eyes[1].y - eyes[0].y, eyes[1].x - eyes[0].x)  // the head leans; strokes follow it

/// The average color of pixels in a ring around a point that aren't ink: the face's cream.
func ringColor(_ cx: Double, _ cy: Double, _ inner: Double, _ outer: Double) -> CGColor {
    var r = 0.0, g = 0.0, b = 0.0, n = 0.0
    for y in Int(cy - outer)...Int(cy + outer) {
        for x in Int(cx - outer)...Int(cx + outer) {
            let d = hypot(Double(x) - cx, Double(y) - cy)
            guard d >= inner, d <= outer, !isInk(x, y) else { continue }
            let p = pixel(x, y)
            guard p.a > 0.99 else { continue }
            r += p.r; g += p.g; b += p.b; n += 1
        }
    }
    return CGColor(colorSpace: space, components: [r / n, g / n, b / n, 1])!
}
func inkColor() -> CGColor {
    var r = 0.0, g = 0.0, b = 0.0, n = 0.0
    for e in eyes {
        for y in Int(e.y - e.r)...Int(e.y + e.r) {
            for x in Int(e.x - e.r)...Int(e.x + e.r) where isInk(x, y) && hypot(Double(x) - e.x, Double(y) - e.y) < e.r * 0.6 {
                let p = pixel(x, y)
                r += p.r; g += p.g; b += p.b; n += 1
            }
        }
    }
    return CGColor(colorSpace: space, components: [r / n, g / n, b / n, 1])!
}
let ink = inkColor()
let blush = CGColor(colorSpace: space, components: [0.98, 0.58, 0.55, 0.55])!

enum Face: String, CaseIterable { case plain = "", blink = "-blink", happy = "-happy" }

/// The full-size drawing with one face. Coordinates are flipped to match the image (y down).
func draw(_ face: Face) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(mascot, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard face != .plain else { return context.makeImage()! }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)

    for e in eyes {
        // Paint the dot out with the cream around it.
        context.setFillColor(ringColor(e.x, e.y, e.r * 1.5, e.r * 2.1))
        let cover = e.r * 1.35
        context.fillEllipse(in: CGRect(x: e.x - cover, y: e.y - cover, width: cover * 2, height: cover * 2))

        context.saveGState()
        context.translateBy(x: e.x, y: e.y)
        context.rotate(by: tilt)
        if face == .happy {
            context.setFillColor(blush)
            context.fillEllipse(in: CGRect(x: -e.r * 1.25, y: e.r * 1.2, width: e.r * 2.5, height: e.r * 1.3))
        }
        context.setStrokeColor(ink)
        context.setLineWidth(e.r * 0.95)
        context.setLineCap(.round)
        let half = e.r * 1.05
        let path = CGMutablePath()
        switch face {
        case .blink:  // a short line that sags a little: eyes shut
            path.move(to: CGPoint(x: -half, y: -e.r * 0.05))
            path.addQuadCurve(to: CGPoint(x: half, y: -e.r * 0.05), control: CGPoint(x: 0, y: e.r * 0.35))
        case .happy:  // an arch: ^ ^
            path.move(to: CGPoint(x: -half, y: e.r * 0.35))
            path.addQuadCurve(to: CGPoint(x: half, y: e.r * 0.35), control: CGPoint(x: 0, y: -e.r * 0.95))
        case .plain:
            break
        }
        context.addPath(path)
        context.strokePath()
        context.restoreGState()
    }
    return context.makeImage()!
}

func write(_ image: CGImage, scale: Int, name: String) throws {
    let h = Int((points * Double(scale)).rounded())
    let w = Int((Double(h) * Double(width) / Double(height)).rounded())
    let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let rep = NSBitmapImageRep(cgImage: context.makeImage()!)
    rep.size = NSSize(width: Double(w) / Double(scale), height: points)
    try rep.representation(using: .png, properties: [:])!
        .write(to: output.appendingPathComponent(name + (scale == 1 ? "" : "@\(scale)x") + ".png"))
}

for face in Face.allCases {
    let image = draw(face)
    try write(image, scale: 1, name: "hud-dog" + face.rawValue)
    try write(image, scale: 2, name: "hud-dog" + face.rawValue)
    if CommandLine.arguments.count > 1 {  // a full-size copy to look at
        let rep = NSBitmapImageRep(cgImage: image)
        try rep.representation(using: .png, properties: [:])!
            .write(to: URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("full" + face.rawValue + ".png"))
    }
}
print("eyes:", eyes.map { "(\(Int($0.x)), \(Int($0.y)), r \(Int($0.r)))" }, "tilt:", Int(tilt * 180 / .pi), "°")
