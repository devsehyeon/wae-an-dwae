// Draws the menu bar icon images into Resources/MenuBar from the mascot's own line art.
// Run from the repository root: swift scripts/make-menubar-icon.swift
//
// Takes the black ink of Resources/mascot.png and erases the pencil, the arm and the body so only
// the head is left. Shrinking that drawing as it is turns the face into one blot, so the lines are
// thinned to their center lines and redrawn with an even pen at menu bar size (1x and 2x), and
// the eyes and nose are stamped as clean dots where they are. A second face smiles with its eyes
// closed. The app tints the images as templates.
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: "Resources/mascot.png") as CFURL, nil)!
let mascot = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let width = mascot.width
let height = 592  // the head and ears; everything below is body
let points = 16.0  // the images' height; 25 pt wide
let margin = 0.5  // points around the drawing, so the pen's edge is not cut off
let output = URL(fileURLWithPath: "Resources/MenuBar", isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

/// Rows run top-down in these buffers, matching image coordinates.
func pixels(_ image: CGImage, _ w: Int, _ h: Int) -> [UInt8] {
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let context = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(h - image.height))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return data
}

// How much black ink covers each pixel, 0...1.
let rgba = pixels(mascot, width, height)
var ink = [Double](repeating: 0, count: width * height)
for i in 0..<(width * height) {
    let alpha = Double(rgba[i * 4 + 3]) / 255
    guard alpha > 0.02 else { continue }
    let luminance = (0.3 * Double(rgba[i * 4]) + 0.59 * Double(rgba[i * 4 + 1]) + 0.11 * Double(rgba[i * 4 + 2])) / alpha
    ink[i] = max(0, min(1, (150 - luminance) / 90)) * alpha
}

func contains(_ polygon: [(Double, Double)], _ x: Double, _ y: Double) -> Bool {
    var inside = false
    var j = polygon.count - 1
    for i in polygon.indices {
        let (xi, yi) = polygon[i], (xj, yj) = polygon[j]
        if (yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi { inside.toggle() }
        j = i
    }
    return inside
}

// The pencil, the arm and the two shoulder lines, in image coordinates.
let erased: [[(Double, Double)]] = [
    [(668, 388), (748, 366), (764, 398), (748, 600), (700, 700), (440, 700), (440, 600), (485, 545), (575, 458)],
    [(700, 515), (820, 515), (820, 700), (700, 700)],
    [(330, 535), (530, 535), (530, 700), (330, 700)],
    [(238, 549), (300, 549), (300, 700), (238, 700)],
]
for y in 0..<height {
    for x in 0..<width where ink[y * width + x] > 0 {
        if erased.contains(where: { contains($0, Double(x), Double(y)) }) { ink[y * width + x] = 0 }
    }
}

/// The ink's center of mass inside a box: where an eye is.
func center(_ box: CGRect) -> CGPoint {
    var sx = 0.0, sy = 0.0, total = 0.0
    for y in Int(box.minY)..<Int(box.maxY) {
        for x in Int(box.minX)..<Int(box.maxX) {
            let v = ink[y * width + x]
            sx += Double(x) * v; sy += Double(y) * v; total += v
        }
    }
    return CGPoint(x: sx / total, y: sy / total)
}
let eyes = [center(CGRect(x: 355, y: 285, width: 75, height: 75)), center(CGRect(x: 590, y: 215, width: 75, height: 75))]

/// Zhang-Suen thinning: the center line of every stroke, one pixel wide.
func thin(_ mask: [Bool]) -> [Bool] {
    var m = mask
    func at(_ x: Int, _ y: Int) -> Bool { x >= 0 && x < width && y >= 0 && y < height && m[y * width + x] }
    var changed = true
    while changed {
        changed = false
        for pass in 0..<2 {
            var remove: [Int] = []
            for y in 0..<height {
                for x in 0..<width where m[y * width + x] {
                    let n = [at(x, y - 1), at(x + 1, y - 1), at(x + 1, y), at(x + 1, y + 1),
                             at(x, y + 1), at(x - 1, y + 1), at(x - 1, y), at(x - 1, y - 1)]
                    let count = n.filter { $0 }.count
                    guard count >= 2 && count <= 6 else { continue }
                    var transitions = 0
                    for k in 0..<8 where !n[k] && n[(k + 1) % 8] { transitions += 1 }
                    guard transitions == 1 else { continue }
                    if pass == 0 {
                        guard !(n[0] && n[2] && n[4]), !(n[2] && n[4] && n[6]) else { continue }
                    } else {
                        guard !(n[0] && n[2] && n[6]), !(n[0] && n[4] && n[6]) else { continue }
                    }
                    remove.append(y * width + x)
                }
            }
            for i in remove { m[i] = false }
            if !remove.isEmpty { changed = true }
        }
    }
    return m
}

let nose = CGRect(x: 470, y: 258, width: 80, height: 48)
let noseCenter = center(nose)
/// Strokes only: the eyes and nose come out, to be stamped as dots instead.
func strokes() -> [CGPoint] {
    var mask = ink.map { $0 > 0.45 }
    for y in 0..<height {
        for x in 0..<width where mask[y * width + x] {
            let p = CGPoint(x: x, y: y)
            if eyes.contains(where: { hypot($0.x - p.x, $0.y - p.y) < 36 }) || nose.contains(p) { mask[y * width + x] = false }
        }
    }
    let line = thin(mask)
    return line.indices.filter { line[$0] }.map { CGPoint(x: $0 % width, y: $0 / width) }
}
let centerLine = strokes()
let tilt = atan2(eyes[1].y - eyes[0].y, eyes[1].x - eyes[0].x)

/// Redraws the head at w x h pixels: the center line with a round pen, then the face. Black on clear.
func render(w: Int, h: Int, smiling: Bool) -> CGImage {
    let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let pt = Double(h) / points                                   // pixels per point
    let unit = (Double(h) - 2 * margin * pt) / Double(height)     // pixels per source pixel
    let left = (Double(w) - Double(width) * unit) / 2
    func spot(_ p: CGPoint) -> CGPoint {
        CGPoint(x: left + (p.x + 0.5) * unit, y: Double(h) - margin * pt - (p.y + 0.5) * unit)
    }
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.setStrokeColor(CGColor(gray: 0, alpha: 1))

    // One path of round dabs along the center line, filled once so the edges blend cleanly.
    let pen = 1.3 * pt
    let path = CGMutablePath()
    for p in centerLine {
        let c = spot(p)
        path.addEllipse(in: CGRect(x: c.x - pen / 2, y: c.y - pen / 2, width: pen, height: pen))
    }
    context.addPath(path)
    context.fillPath()

    for eye in eyes {
        let c = spot(eye)
        if smiling {
            // A ^, tilted with the head. Image y runs down, so the angle flips.
            context.saveGState()
            context.translateBy(x: c.x, y: c.y)
            context.rotate(by: -tilt)
            context.setLineWidth(0.95 * pt)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.move(to: CGPoint(x: -1.15 * pt, y: -0.45 * pt))
            context.addLine(to: CGPoint(x: 0, y: 0.6 * pt))
            context.addLine(to: CGPoint(x: 1.15 * pt, y: -0.45 * pt))
            context.strokePath()
            context.restoreGState()
        } else {
            let r = 0.95 * pt
            context.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        }
    }
    let n = spot(noseCenter)
    context.saveGState()
    context.translateBy(x: n.x, y: n.y)
    context.rotate(by: -tilt)
    context.addPath(CGPath(roundedRect: CGRect(x: -1.2 * pt, y: -0.75 * pt, width: 2.4 * pt, height: 1.5 * pt),
                           cornerWidth: 0.75 * pt, cornerHeight: 0.75 * pt, transform: nil))
    context.fillPath()
    context.restoreGState()
    return context.makeImage()!
}

for (name, smiling) in [("menubar-face", false), ("menubar-face-happy", true)] {
    for scale in [1, 2] {
        let h = Int(points) * scale
        let w = Int(((points - 2 * margin) * Double(width) / Double(height) + 2 * margin).rounded()) * scale
        let image = render(w: w, h: h, smiling: smiling)
        let file = output.appendingPathComponent(name + (scale == 2 ? "@2x" : "") + ".png")
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: file)
        print("wrote \(file.path) \(w)x\(h)")
    }
}
