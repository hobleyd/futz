// Draws the app icon: `swift tools/gen_icon.swift App/Assets.xcassets/AppIcon.appiconset/icon-1024.png`
//
// A 3×3 box of tiles, one lit like a hint pointing the way.

import AppKit

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
// No alpha channel: App Store Connect rejects icons that have one.
let context = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

let colors = [CGColor(red: 0.16, green: 0.13, blue: 0.42, alpha: 1), CGColor(red: 0.33, green: 0.30, blue: 0.78, alpha: 1)]
let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: size, y: size), options: [])

let tile: CGFloat = 196, gap: CGFloat = 34
let total = 3 * tile + 2 * gap
let origin = (CGFloat(size) - total) / 2
for row in 0..<3 {
    for col in 0..<3 {
        let rect = CGRect(x: origin + CGFloat(col) * (tile + gap), y: origin + CGFloat(row) * (tile + gap), width: tile, height: tile)
        // CoreGraphics is y-up: row 2 is the top row. Light the top-right tile.
        let lit = row == 2 && col == 2
        let alpha: CGFloat = lit ? 1 : 0.22 + 0.12 * CGFloat((row + col) % 3)
        context.setFillColor(lit ? CGColor(red: 1.0, green: 0.62, blue: 0.22, alpha: 1) : CGColor(red: 1, green: 1, blue: 1, alpha: alpha))
        context.addPath(CGPath(roundedRect: rect, cornerWidth: 44, cornerHeight: 44, transform: nil))
        context.fillPath()
    }
}

let image = context.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
