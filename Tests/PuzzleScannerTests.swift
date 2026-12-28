import UIKit
import XCTest
@testable import FutzKit

final class PuzzleScannerTests: XCTestCase {
    private func glyph(_ c: Character, row: Int, col: Int, dx: CGFloat = 0.5) -> PuzzleScanner.Glyph {
        PuzzleScanner.Glyph(char: c, center: CGPoint(x: (CGFloat(col) + dx) / 9, y: (CGFloat(row) + 0.5) / 9), height: 0.06)
    }

    func testDigitsLandInTheCellTheirCenterIsIn() {
        let values = PuzzleScanner.place([glyph("5", row: 0, col: 0), glyph("3", row: 4, col: 7), glyph("9", row: 8, col: 8)])
        XCTAssertEqual(values[0], 5)
        XCTAssertEqual(values[4 * 9 + 7], 3)
        XCTAssertEqual(values[80], 9)
        XCTAssertEqual(values.filter { $0 != 0 }.count, 3)
    }

    func testZeroesLettersAndHugeCharactersAreSkipped() {
        var tall = glyph("7", row: 2, col: 2)
        tall.height = 0.3
        let values = PuzzleScanner.place([glyph("0", row: 0, col: 0), glyph("x", row: 1, col: 1), tall])
        XCTAssertEqual(values, [Int](repeating: 0, count: 81))
    }

    func testLookalikeLettersCountUnlessTheyCouldBeAGridLine() {
        let values = PuzzleScanner.place([
            glyph("S", row: 0, col: 0), glyph("l", row: 0, col: 1),
            glyph("I", row: 0, col: 2, dx: 0.02), // hard against a grid line
        ])
        XCTAssertEqual(Array(values.prefix(3)), [5, 1, 0])
    }

    func testTheFirstDigitInACellWins() {
        let values = PuzzleScanner.place([glyph("4", row: 3, col: 3), glyph("8", row: 3, col: 3, dx: 0.6)])
        XCTAssertEqual(values[30], 4)
    }

    /// A puzzle printed on a page, with a heading and a margin, photographed
    /// at a slight angle: the scanner should read it back, near enough for a
    /// person to fix the rest.
    func testReadsAPrintedPuzzle() async throws {
        let puzzle = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"
        let expected = puzzle.map { Int(String($0)) ?? 0 }
        let photo = render(puzzle, angle: 0.04)

        let result = try await PuzzleScanner.scan(photo)
        XCTAssertTrue(result.foundGrid)
        let wrong = (0..<81).filter { result.values[$0] != expected[$0] }
        XCTAssertEqual(wrong.count, 0, "misread cells: \(wrong.map { "r\($0 / 9 + 1)c\($0 % 9 + 1)=\(result.values[$0])" })")
    }

    /// Every cell, at other angles and in a newspaper's sort of type.
    func testReadsOtherPrintings() async throws {
        let puzzle = "..69..5.19.4.6.2...7...3.9.6...5...92..4.9..75...8...6.4.6...8...3.7.9.56.5..81.."
        let expected = puzzle.map { Int(String($0)) ?? 0 }
        let serif = try XCTUnwrap(UIFont(name: "TimesNewRomanPSMT", size: 66))
        for (angle, font) in [(-0.05, nil), (0, nil), (0.02, nil), (0, serif), (0.03, serif)] as [(CGFloat, UIFont?)] {
            let photo = render(puzzle, angle: angle, font: font)
            let start = ContinuousClock.now
            let result = try await PuzzleScanner.scan(photo)
            // How long each took, as on CI they've sometimes stalled.
            print("Scanned \(font?.fontName ?? "system") at \(angle) in \(ContinuousClock.now - start)")
            let wrong = (0..<81).filter { result.values[$0] != expected[$0] }
            XCTAssertEqual(wrong.count, 0, "\(font?.fontName ?? "system") at \(angle), misread cells: \(wrong.map { "r\($0 / 9 + 1)c\($0 % 9 + 1)=\(result.values[$0]) not \(expected[$0])" })")
        }
    }

    func testDigitsReadUpsideDownAreTurnedOver() {
        XCTAssertEqual(String("1689".map(PuzzleScanner.turnedOver)), "1986")
    }

    private func render(_ puzzle: String, angle: CGFloat, font printed: UIFont? = nil) -> UIImage {
        let size = CGSize(width: 1200, height: 1500)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let g = ctx.cgContext
            UIColor(white: 0.93, alpha: 1).setFill()
            g.fill(CGRect(origin: .zero, size: size))
            ("SUDOKU No. 412 — Medium" as NSString).draw(at: CGPoint(x: 160, y: 120),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 48), .foregroundColor: UIColor.black])

            g.translateBy(x: size.width / 2, y: size.height / 2 + 80)
            g.rotate(by: angle)
            let side: CGFloat = 900, unit = side / 9
            g.translateBy(x: -side / 2, y: -side / 2)
            UIColor.white.setFill()
            g.fill(CGRect(x: 0, y: 0, width: side, height: side))
            UIColor.black.setStroke()
            for k in 0...9 {
                g.setLineWidth(k % 3 == 0 ? 6 : 1.5)
                let p = CGFloat(k) * unit
                g.strokeLineSegments(between: [CGPoint(x: p, y: 0), CGPoint(x: p, y: side),
                                               CGPoint(x: 0, y: p), CGPoint(x: side, y: p)])
            }
            let font = printed ?? UIFont.systemFont(ofSize: unit * 0.62)
            for (i, ch) in puzzle.enumerated() where ch != "." {
                let s = String(ch) as NSString
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
                let t = s.size(withAttributes: attrs)
                s.draw(at: CGPoint(x: CGFloat(i % 9) * unit + (unit - t.width) / 2,
                                   y: CGFloat(i / 9) * unit + (unit - t.height) / 2), withAttributes: attrs)
            }
        }
    }
}
