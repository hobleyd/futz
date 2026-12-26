import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// Reads a Sudoku's givens from a photo: finds the grid, straightens it, and
/// reads the digit in each cell. It's a first draft for the person to check
/// against the paper, not something to trust blindly.
enum PuzzleScanner {
    struct Result {
        /// 81 cells, 0 where nothing was read.
        var values: [Int]
        /// The straightened grid (or the whole photo if no grid was found),
        /// to compare the board against.
        var grid: UIImage
        var foundGrid: Bool
        var clues: Int { values.filter { $0 != 0 }.count }
    }

    enum ScanError: LocalizedError {
        case unreadable
        var errorDescription: String? { "Couldn't read that photo." }
    }

    /// A character Vision read, with where it sits on the straightened grid
    /// (0...1, origin top-left).
    struct Glyph: Equatable {
        var char: Character
        var center: CGPoint
        var height: CGFloat
    }

    static func scan(_ image: UIImage) async throws -> Result {
        try await Task.detached(priority: .userInitiated) { try read(image) }.value
    }

    // MARK: Pipeline

    private static func read(_ image: UIImage) throws -> Result {
        guard let photo = upright(image, maxSide: 2000) else { throw ScanError.unreadable }
        let context = CIContext()
        let (grid, found) = straighten(photo, context: context)

        var values = place(glyphs(in: grid))

        // Vision misses some digits standing alone, and which ones depends on
        // their size. So wherever there's ink but nothing was read, look
        // again on a copy with the grid lines gone, at up to three sizes.
        if let ink = InkMap(grid) {
            for unit in [140, 100, 60] as [CGFloat] {
                let unread = (0..<81).filter { values[$0] == 0 && ink.hasInk(cell: $0) }
                guard !unread.isEmpty, let clean = withoutLines(grid, unit: unit) else { break }
                let again = place(glyphs(in: clean))
                for i in unread { values[i] = again[i] }
            }
        }
        return Result(values: values, grid: UIImage(cgImage: grid), foundGrid: found)
    }

    /// The photo the right way up, scaled down so Vision isn't fed 48 MP.
    private static func upright(_ image: UIImage, maxSide: CGFloat) -> CGImage? {
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }.cgImage
    }

    /// The largest squarish rectangle in the photo, corrected for
    /// perspective. If there isn't one (the photo is already cropped to the
    /// grid, say), the whole photo.
    private static func straighten(_ photo: CGImage, context: CIContext) -> (CGImage, Bool) {
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.75
        request.maximumAspectRatio = 1
        // A 3×3 box is a third of the grid's width, so it can't qualify when
        // the photo is mostly grid.
        request.minimumSize = 0.4
        request.quadratureTolerance = 25
        request.minimumConfidence = 0.5
        request.maximumObservations = 8
        try? VNImageRequestHandler(cgImage: photo).perform([request])

        let area = { (r: VNRectangleObservation) in r.boundingBox.width * r.boundingBox.height }
        guard let rect = request.results?.max(by: { area($0) < area($1) }) else { return (photo, false) }

        let input = CIImage(cgImage: photo)
        let w = input.extent.width, h = input.extent.height
        let point = { (p: CGPoint) in CGPoint(x: p.x * w, y: p.y * h) }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = input
        filter.topLeft = point(rect.topLeft)
        filter.topRight = point(rect.topRight)
        filter.bottomLeft = point(rect.bottomLeft)
        filter.bottomRight = point(rect.bottomRight)
        guard let output = filter.outputImage,
              let cg = context.createCGImage(output, from: output.extent)
        else { return (photo, false) }
        return (cg, true)
    }

    /// Every character Vision reads on the grid.
    private static func glyphs(in grid: CGImage) -> [Glyph] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.03
        try? VNImageRequestHandler(cgImage: grid).perform([request])

        var out: [Glyph] = []
        for observation in request.results ?? [] {
            guard let text = observation.topCandidates(1).first else { continue }
            let s = text.string
            var i = s.startIndex
            while i < s.endIndex {
                let next = s.index(after: i)
                if let box = try? text.boundingBox(for: i..<next)?.boundingBox {
                    out.append(Glyph(char: upsideDown(observation) ? turnedOver(s[i]) : s[i],
                                     center: CGPoint(x: box.midX, y: 1 - box.midY),
                                     height: box.height))
                }
                i = next
            }
        }
        return out
    }

    /// Vision reads a digit either way up, and a lone 6 or 9 makes sense both
    /// ways. When it's taken one to be upside down, the corner it calls the
    /// top left is below the bottom left; the grid's upright, so it's wrong.
    private static func upsideDown(_ text: VNRecognizedTextObservation) -> Bool {
        text.topLeft.y < text.bottomLeft.y
    }

    /// What a character read upside down really is.
    static func turnedOver(_ c: Character) -> Character {
        switch c {
        case "6", "b": "9"
        case "9", "g", "q": "6"
        default: c
        }
    }

    /// The grid redrawn with cells `unit` across, each cropped inside its
    /// lines and set on white. At four-fifths size, Vision missed some digits
    /// but misread none; bigger or smaller, it did both.
    private static func withoutLines(_ grid: CGImage, unit: CGFloat) -> CGImage? {
        let w = CGFloat(grid.width) / 9, h = CGFloat(grid.height) / 9
        let size = CGSize(width: unit * 9, height: unit * 9)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            for i in 0..<81 {
                let (col, row) = (CGFloat(i % 9), CGFloat(i / 9))
                let crop = CGRect(x: col * w, y: row * h, width: w, height: h).insetBy(dx: w * 0.12, dy: h * 0.12).integral
                guard let cell = grid.cropping(to: crop) else { continue }
                UIImage(cgImage: cell).draw(in: CGRect(x: col * unit, y: row * unit, width: unit, height: unit)
                    .insetBy(dx: unit * 0.1, dy: unit * 0.1))
            }
        }.cgImage
    }

    // MARK: Placing what was read

    /// Puts each digit read into the cell its center falls in. Letters that
    /// are often misreadings of digits count as those digits, except a thin
    /// stroke next to a grid line, which is more likely the line itself.
    static func place(_ glyphs: [Glyph]) -> [Int] {
        var values = [Int](repeating: 0, count: 81)
        for g in glyphs {
            // A character taller than a cell and a half isn't a cell's digit.
            guard g.height < 1.5 / 9,
                  (0...1).contains(g.center.x), (0...1).contains(g.center.y)
            else { continue }
            let fx = g.center.x * 9, fy = g.center.y * 9
            let col = min(8, Int(fx)), row = min(8, Int(fy))
            let edge = min(fx - CGFloat(col), CGFloat(col + 1) - fx) < 0.18
            guard let d = digit(g.char, nearEdge: edge) else { continue }
            let i = row * 9 + col
            if values[i] == 0 { values[i] = d }
        }
        return values
    }

    private static func digit(_ c: Character, nearEdge: Bool) -> Int? {
        if let d = c.wholeNumberValue, (1...9).contains(d) { return d }
        switch c {
        case "I", "l", "|", "i": return nearEdge ? nil : 1
        case "Z", "z": return 2
        case "S", "s": return 5
        case "b": return 6
        case "B": return 8
        case "g", "q": return 9
        default: return nil
        }
    }

    // MARK: Ink

    /// The grid in grey, small, to tell which cells have something written
    /// in them.
    private struct InkMap {
        static let unit = 40
        let pixels: [UInt8]
        let threshold: UInt8

        init?(_ image: CGImage) {
            let side = Self.unit * 9
            var pixels = [UInt8](repeating: 255, count: side * side)
            let drawn = pixels.withUnsafeMutableBytes { buf -> Bool in
                guard let ctx = CGContext(data: buf.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
                ctx.interpolationQuality = .medium
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
                return true
            }
            guard drawn else { return nil }
            self.pixels = pixels
            // Most of a Sudoku is blank paper, so the median is the paper.
            let paper = pixels.sorted()[pixels.count / 2]
            threshold = UInt8(Double(paper) * 0.6)
        }

        /// Dark pixels in the middle of the cell, clear of its grid lines.
        func hasInk(cell i: Int) -> Bool {
            let u = Self.unit, side = u * 9
            let x0 = (i % 9) * u + u / 4, y0 = (i / 9) * u + u / 4
            var dark = 0, total = 0
            for y in y0..<(y0 + u / 2) {
                for x in x0..<(x0 + u / 2) {
                    total += 1
                    if pixels[y * side + x] < threshold { dark += 1 }
                }
            }
            return Double(dark) / Double(total) > 0.04
        }
    }
}
