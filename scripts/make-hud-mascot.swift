// Draws the dog's face the correction bubble shows into Resources/HUD, from Resources/mascot.png.
// Run from the repository root: swift scripts/make-hud-mascot.swift [folder for full-size copies]
//
// Three faces: as drawn, eyes closed for a blink, and smiling eyes with blush for a finished
// correction. The eyes are painted over with the face's own color and redrawn as short strokes
// in the ink's color, tilted with the head. Then only the head is kept: the pencil tip on the
// cheek is painted over, everything under the chin is cleared, and a chin line is drawn where
// the body used to begin. The head is that small on screen, so its eyes are drawn a little bolder.
// Each face is written at 1x and 2x, 22 points tall.
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: "Resources/mascot.png") as CFURL, nil)!
let mascot = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let width = mascot.width, height = mascot.height
let points = 22.0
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
func draw(_ face: Face, bold: Bool = false) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(mascot, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard face != .plain || bold else { return context.makeImage()! }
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
            context.setFillColor(bold ? blush.copy(alpha: 0.8)! : blush)
            context.fillEllipse(in: CGRect(x: -e.r * 1.25, y: e.r * 1.2, width: e.r * 2.5, height: e.r * 1.3))
        }
        if face == .plain {  // bold: the same dot, a little larger
            context.setFillColor(ink)
            let r = e.r * 1.25
            context.fillEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
        }
        context.setStrokeColor(ink)
        context.setLineWidth(e.r * (bold ? 1.35 : 0.95))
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

// The chin: from the left cheek line, under the mouth, up to where the right ear meets the head.
// The head leans like the eyes do, so the low point sits left of center.
let chinStart = CGPoint(x: 232, y: 515), chinBend = CGPoint(x: 470, y: 637), chinEnd = CGPoint(x: 750, y: 378)
let chinPen: CGFloat = 28  // as thick as the drawing's own outline
/// The pencil tip that rests on the cheek, in image coordinates.
let pencil: [CGPoint] = [(480, 565), (578, 444), (668, 388), (748, 366), (752, 378), (750, 600), (480, 600)]
    .map { CGPoint(x: $0.0, y: $0.1) }

/// Just the head of a face, cropped to its ears and chin.
func head(_ face: Face) -> CGImage {
    let full = draw(face, bold: true)
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(full, in: CGRect(x: 0, y: 0, width: width, height: height))
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)

    let below = CGMutablePath()  // under the chin, and the body under the right ear
    below.move(to: chinStart)
    below.addQuadCurve(to: chinEnd, control: chinBend)
    below.addLine(to: CGPoint(x: chinEnd.x, y: 470))
    below.addLine(to: CGPoint(x: CGFloat(width), y: 470))
    below.addLine(to: CGPoint(x: CGFloat(width), y: CGFloat(height)))
    below.addLine(to: CGPoint(x: chinStart.x, y: CGFloat(height)))
    below.closeSubpath()
    below.addRect(CGRect(x: 0, y: 600, width: width, height: height - 600))  // under the ears: the body
    below.addLines(between: [(209, 556), (226, 549), (245, 549), (245, 600), (190, 600), (192, 575)]  // the shoulder line
        .map { CGPoint(x: $0.0, y: $0.1) })                                                          // under the left ear
    below.closeSubpath()
    below.addRect(CGRect(x: 752, y: 398, width: 12, height: 72))  // the pencil's edge by the right ear

    context.setFillColor(ringColor(560, 400, 10, 30))
    context.addLines(between: pencil)
    context.closePath()
    context.fillPath()
    context.setBlendMode(.clear)
    context.addPath(below)
    context.fillPath()
    context.setBlendMode(.normal)
    context.setStrokeColor(ink)
    context.setLineWidth(chinPen)
    context.setLineCap(.round)
    context.move(to: chinStart)
    context.addQuadCurve(to: chinEnd, control: chinBend)
    context.strokePath()

    // Crop to what's left, with a little room for the pen's edge.
    let image = context.makeImage()!
    var data = [UInt8](repeating: 0, count: width * height * 4)
    let reader = CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                           space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    reader.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    var minX = width, maxX = 0, minY = height, maxY = 0
    for y in 0..<height {
        for x in 0..<width where data[(y * width + x) * 4 + 3] > 8 {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        }
    }
    let pad = 6
    return image.cropping(to: CGRect(x: max(0, minX - pad), y: max(0, minY - pad),
                                     width: min(width, maxX + pad) - max(0, minX - pad),
                                     height: min(height, maxY + pad) - max(0, minY - pad)))!
}

func write(_ image: CGImage, scale: Int, name: String) throws {
    let h = Int((points * Double(scale)).rounded())
    let w = Int((Double(h) * Double(image.width) / Double(image.height)).rounded())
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
    let cropped = head(face)
    try write(cropped, scale: 1, name: "hud-face" + face.rawValue)
    try write(cropped, scale: 2, name: "hud-face" + face.rawValue)
    if CommandLine.arguments.count > 1 {  // full-size copies to look at
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        for (image, name) in [(draw(face), "full"), (cropped, "face")] {
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
                .write(to: folder.appendingPathComponent(name + face.rawValue + ".png"))
        }
    }
}
print("eyes:", eyes.map { "(\(Int($0.x)), \(Int($0.y)), r \(Int($0.r)))" }, "tilt:", Int(tilt * 180 / .pi), "°")
