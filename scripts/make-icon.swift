// Draws the app icon's layers into Resources/AppIcon.icon/Assets.
// Run from the repository root: swift scripts/make-icon.swift
//
// The icon is the syllable 맞 (as in 맞춤법, and 맞다: "that's right") circled in red pen,
// the way Korean teachers mark a correct answer.
import AppKit

let canvas: CGFloat = 1024
let center = CGPoint(x: canvas / 2, y: canvas / 2)
let assets = URL(fileURLWithPath: "Resources/AppIcon.icon/Assets", isDirectory: true)

func draw(_ name: String, _ body: (CGContext) -> Void) throws {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(canvas), pixelsHigh: Int(canvas),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    body(NSGraphicsContext.current!.cgContext)
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: assets.appendingPathComponent(name))
}

// The syllable, centered on its ink rather than its line box.
try draw("syllable.png") { context in
    let font = NSFont(name: "AppleSDGothicNeo-Heavy", size: 470)!
    let ink = NSColor(srgbRed: 0.11, green: 0.13, blue: 0.18, alpha: 1)
    let line = CTLineCreateWithAttributedString(NSAttributedString(
        string: "맞", attributes: [.font: font, .foregroundColor: ink]))
    let bounds = CTLineGetImageBounds(line, context)
    context.textPosition = CGPoint(x: center.x - bounds.midX, y: center.y - bounds.midY + 6)
    CTLineDraw(line, context)
}

// A quick pen circle: slightly tilted, wider than tall, thin where the pen lands and lifts,
// and running past its start on a wider path so the tail crosses outside.
try draw("circle.png") { context in
    let start = CGFloat.pi * 0.62
    let sweep = CGFloat.pi * 2.18
    let steps = 600
    let tilt: CGFloat = -0.14
    func point(_ progress: CGFloat) -> CGPoint {
        let angle = start - sweep * progress
        let grow = 0.985 + 0.14 * pow(progress, 4)
        let x = 350 * grow * cos(angle), y = 322 * grow * sin(angle)
        return CGPoint(x: center.x + x * cos(tilt) - y * sin(tilt),
                       y: center.y - 6 + x * sin(tilt) + y * cos(tilt))
    }
    func width(_ progress: CGFloat) -> CGFloat {
        let land = min(1, 0.35 + progress / 0.08 * 0.65)
        let lift = min(1, 0.25 + (1 - progress) / 0.16 * 0.75)
        return 50 * min(land, lift)
    }
    context.setStrokeColor(NSColor(srgbRed: 0.90, green: 0.20, blue: 0.16, alpha: 1).cgColor)
    context.setLineCap(.round)
    var previous = point(0)
    for step in 1...steps {
        let progress = CGFloat(step) / CGFloat(steps)
        let next = point(progress)
        context.setLineWidth(width(progress))
        context.move(to: previous)
        context.addLine(to: next)
        context.strokePath()
        previous = next
    }
}
print("wrote \(assets.path)")
