// Draws the app icon's layers into Resources/AppIcon.icon/Assets.
// Run from the repository root: swift scripts/make-icon.swift
//
// The icon is the mascot, a puppy hugging a pencil (Resources/mascot.png, cut out of its
// white background), sitting on graph paper.
import AppKit

let canvas = 1024
let size = CGFloat(canvas)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let assets = URL(fileURLWithPath: "Resources/AppIcon.icon/Assets", isDirectory: true)
try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

func color(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

func draw(_ name: String, _ body: (CGContext) -> Void) throws {
    let context = CGContext(data: nil, width: canvas, height: canvas, bitsPerComponent: 8, bytesPerRow: 0,
                            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    body(context)
    let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    try png.write(to: assets.appendingPathComponent(name))
}

// Graph paper: a light blue grid, every fourth line stronger. Icon Composer fills the whole
// icon shape with this layer.
try draw("background.png") { context in
    context.setFillColor(color(0xFAFDFF))
    context.fill(CGRect(x: 0, y: 0, width: size, height: size))
    var index = 0
    var position: CGFloat = 0
    while position <= size {
        let strong = index % 4 == 0
        context.setStrokeColor(color(strong ? 0x9CC6EC : 0xCFE3F6))
        context.setLineWidth(strong ? 4 : 2.5)
        context.move(to: CGPoint(x: position, y: 0)); context.addLine(to: CGPoint(x: position, y: size))
        context.move(to: CGPoint(x: 0, y: position)); context.addLine(to: CGPoint(x: size, y: position))
        context.strokePath()
        position += 48
        index += 1
    }
}

// The mascot, 79% of the icon's height, centered and set a little low.
try draw("mascot.png") { context in
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: "Resources/mascot.png") as CFURL, nil)!
    let mascot = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let height = size * 0.79
    let width = height * CGFloat(mascot.width) / CGFloat(mascot.height)
    context.draw(mascot, in: CGRect(x: (size - width) / 2, y: (size - height) / 2 - size * 0.01,
                                    width: width, height: height))
}
print("wrote \(assets.path)")
