// Draws the app icon: `swift tools/gen_icon.swift App/Assets.xcassets/AppIcon.appiconset/icon-1024.png`
//
// Android cuts its icons to whatever shape the phone likes, all of them round
// the middle two thirds, so its one is drawn smaller:
//   swift tools/gen_icon.swift icon.png 0.55
//   sips -z 432 432 icon.png --out android/app/src/main/res/drawable-nodpi/icon_full.png
//
// Idle hands are the devil's workshop: a brass hourglass with devil's horns,
// running with embers instead of sand, on the home page's soot and oxblood.

import AppKit

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
// No alpha channel: App Store Connect rejects icons that have one.
let ctx = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }
func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)!
}

let soot = rgb(0.06, 0.04, 0.04), char = rgb(0.14, 0.07, 0.06), oxblood = rgb(0.36, 0.06, 0.05)
let ember = rgb(1.0, 0.42, 0.14), flame = rgb(1.0, 0.74, 0.32), whiteHot = rgb(1.0, 0.93, 0.72)
let brass = gradient([rgb(0.98, 0.86, 0.55), rgb(0.80, 0.60, 0.28), rgb(0.55, 0.38, 0.14)], [0, 0.5, 1])
let sand = gradient([whiteHot, flame, ember, rgb(0.62, 0.10, 0.05)], [0, 0.3, 0.65, 1])

// CoreGraphics is y-up: 0 is the bottom.

// Soot above, the forge's glow below.
ctx.drawLinearGradient(gradient([oxblood, char, soot], [0, 0.45, 1]),
                       start: CGPoint(x: 512, y: 0), end: CGPoint(x: 512, y: 1024), options: [])
ctx.drawRadialGradient(gradient([rgb(1.0, 0.42, 0.14, 0.45), rgb(1.0, 0.42, 0.14, 0)], [0, 1]),
                       startCenter: CGPoint(x: 512, y: 120), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 120), endRadius: 640, options: [])

/// Fills `path` with a vertical gradient from `top` to `bottom` (y values).
func fill(_ path: CGPath, _ g: CGGradient, top: CGFloat, bottom: CGFloat) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom), options: [])
    ctx.restoreGState()
}

/// A brass bar, lit across: brighter in the middle, darker at the ends.
func brassBar(_ rect: CGRect, radius: CGFloat) {
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(brass, start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY), options: [])
    ctx.restoreGState()
}

// Everything but the background, centred with room for the icon's corners:
// the drawing runs from the bottom cap (178) to the horns' tips (~990).
ctx.saveGState()
ctx.translateBy(x: 512, y: 512)
let scale = CommandLine.arguments.count > 2 ? CGFloat(Double(CommandLine.arguments[2])!) : 0.9
ctx.scaleBy(x: scale, y: scale)
ctx.translateBy(x: -512, y: -584)

// Devil's horns on the top cap: thick at the root, sweeping out, then
// curling up to a point.
func horn(mirrored: Bool) -> CGPath {
    let p = CGMutablePath()
    let s: CGFloat = mirrored ? -1 : 1
    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: 512 + s * (x - 512), y: y) }
    p.move(to: pt(352, 840))
    p.addCurve(to: pt(318, 992), control1: pt(276, 880), control2: pt(268, 960))
    p.addCurve(to: pt(458, 840), control1: pt(338, 930), control2: pt(400, 880))
    p.closeSubpath()
    return p
}
for mirrored in [false, true] {
    let h = horn(mirrored: mirrored)
    fill(h, gradient([rgb(1.0, 0.42, 0.26), rgb(0.82, 0.12, 0.08), rgb(0.45, 0.04, 0.03)], [0, 0.45, 1]), top: 992, bottom: 840)
    ctx.addPath(h)
    ctx.setStrokeColor(rgb(0.25, 0.03, 0.02))
    ctx.setLineWidth(6)
    ctx.strokePath()
}

// The frame: two posts between the caps.
brassBar(CGRect(x: 286, y: 220, width: 30, height: 590), radius: 15)
brassBar(CGRect(x: 708, y: 220, width: 30, height: 590), radius: 15)

// The glass: two bulbs meeting at a narrow neck.
let neck: CGFloat = 26
let glass = CGMutablePath()
glass.move(to: CGPoint(x: 352, y: 790))
glass.addCurve(to: CGPoint(x: 512 - neck, y: 512), control1: CGPoint(x: 340, y: 640), control2: CGPoint(x: 470, y: 572))
glass.addCurve(to: CGPoint(x: 352, y: 234), control1: CGPoint(x: 470, y: 452), control2: CGPoint(x: 340, y: 384))
glass.addLine(to: CGPoint(x: 672, y: 234))
glass.addCurve(to: CGPoint(x: 512 + neck, y: 512), control1: CGPoint(x: 684, y: 384), control2: CGPoint(x: 554, y: 452))
glass.addCurve(to: CGPoint(x: 672, y: 790), control1: CGPoint(x: 554, y: 572), control2: CGPoint(x: 684, y: 640))
glass.closeSubpath()

ctx.addPath(glass)
ctx.setFillColor(rgb(1, 0.9, 0.8, 0.08))
ctx.fillPath()

// Embers for sand, glowing: what's left above, the heap below, and the
// thread falling between.
ctx.saveGState()
ctx.addPath(glass)
ctx.clip()
ctx.setShadow(offset: .zero, blur: 40, color: rgb(1.0, 0.45, 0.15, 0.9))
let upper = CGMutablePath()
upper.move(to: CGPoint(x: 300, y: 650))
upper.addQuadCurve(to: CGPoint(x: 724, y: 650), control: CGPoint(x: 512, y: 600))
upper.addLine(to: CGPoint(x: 724, y: 440))
upper.addLine(to: CGPoint(x: 300, y: 440))
upper.closeSubpath()
fill(upper, sand, top: 640, bottom: 470)
let heap = CGMutablePath()
heap.move(to: CGPoint(x: 300, y: 330))
heap.addQuadCurve(to: CGPoint(x: 724, y: 330), control: CGPoint(x: 512, y: 470))
heap.addLine(to: CGPoint(x: 724, y: 200))
heap.addLine(to: CGPoint(x: 300, y: 200))
heap.closeSubpath()
fill(heap, sand, top: 400, bottom: 234)
ctx.setFillColor(flame)
ctx.fill(CGRect(x: 505, y: 380, width: 14, height: 140))
ctx.restoreGState()

// The glass's edge and a highlight down its left side.
ctx.addPath(glass)
ctx.setStrokeColor(rgb(1, 0.92, 0.84, 0.55))
ctx.setLineWidth(12)
ctx.strokePath()
let shine = CGMutablePath()
shine.move(to: CGPoint(x: 384, y: 760))
shine.addCurve(to: CGPoint(x: 470, y: 560), control1: CGPoint(x: 380, y: 660), control2: CGPoint(x: 430, y: 600))
ctx.addPath(shine)
ctx.setStrokeColor(rgb(1, 1, 1, 0.35))
ctx.setLineWidth(10)
ctx.setLineCap(.round)
ctx.strokePath()

// The caps.
brassBar(CGRect(x: 250, y: 790, width: 524, height: 56), radius: 18)
brassBar(CGRect(x: 250, y: 178, width: 524, height: 56), radius: 18)

ctx.restoreGState()

// Sparks drifting up.
let sparks: [(CGFloat, CGFloat, CGFloat)] = [
    (150, 300, 9), (200, 560, 6), (128, 760, 5), (860, 260, 8), (900, 520, 6), (820, 700, 5),
    (176, 930, 4), (880, 900, 4), (90, 470, 4), (950, 380, 5),
]
for (x, y, r) in sparks {
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: r * 4, color: ember)
    ctx.setFillColor(flame)
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    ctx.restoreGState()
}

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
