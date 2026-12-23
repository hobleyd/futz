import SwiftUI

/// The other player's board, as much as the match bar shows in miniature.
/// Sudoku sends where the digits are, not what they are: seeing which
/// squares the other player has filled is fair, copying their answers isn't.
enum MatchBoard: Codable, Equatable, Sendable {
    /// Each square: 0 empty, 1 given, 2 filled in, 3 filled in and clashing.
    case sudoku(cells: [Int])
    /// Each flask's layers, bottom first, and which are sealed.
    case lab(flasks: [[Int]], capacity: Int, sealed: [Bool])
    /// Each cell's place (`[q, r]`, axial) and its tiles, bottom first.
    case hexes(cells: [[Int]], stacks: [[Int]])
    /// The tray, row by row: each square's kind of block, or nil.
    case blocks(size: Int, board: [Int?])

    static func sudoku(_ game: SudokuGame) -> MatchBoard {
        .sudoku(cells: game.cells.map { $0.given ? 1 : $0.value == 0 ? 0 : $0.conflict ? 3 : 2 })
    }

    static func lab(_ game: LabGame) -> MatchBoard {
        .lab(flasks: game.flasks, capacity: game.capacity, sealed: game.complete)
    }

    static func hexes(_ game: HexesGame) -> MatchBoard {
        .hexes(cells: game.cells, stacks: game.stacks)
    }

    static func blocks(_ game: BlocksGame) -> MatchBoard {
        .blocks(size: game.size, board: game.board)
    }

    /// Width over height, to lay it out.
    var aspect: CGFloat {
        switch self {
        case .sudoku, .blocks:
            return 1
        case let .lab(flasks, _, _):
            let rows = flasks.count > 7 ? 2 : 1
            let perRow = (flasks.count + rows - 1) / rows
            return CGFloat(perRow) * 0.42 / (CGFloat(rows) * 1.25)
        case let .hexes(cells, _):
            let (xs, ys) = (cells.map(HexPlace.x), cells.map(HexPlace.y))
            guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return 1 }
            return (maxX - minX + 1) / (maxY - minY + 2 / sqrt(3))
        }
    }
}

/// Where a pointy-topped hexagon sits, a cell's width apart.
private enum HexPlace {
    static func x(_ c: [Int]) -> CGFloat { CGFloat(c[0]) + CGFloat(c[1]) / 2 }
    static func y(_ c: [Int]) -> CGFloat { CGFloat(c[1]) * sqrt(3) / 2 }
}

/// A board drawn small: no symbols or digits, just the colours, in each
/// game's own palette.
struct MiniBoard: View {
    let board: MatchBoard

    var body: some View {
        Canvas { gc, size in
            switch board {
            case let .sudoku(cells): sudoku(gc, size, cells)
            case let .lab(flasks, capacity, sealed): lab(gc, size, flasks, capacity, sealed)
            case let .hexes(cells, stacks): hexes(gc, size, cells, stacks)
            case let .blocks(n, squares): blocks(gc, size, n, squares)
            }
        }
        .aspectRatio(board.aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func sudoku(_ gc: GraphicsContext, _ size: CGSize, _ cells: [Int]) {
        let side = min(size.width, size.height) / 9
        for (i, cell) in cells.enumerated() {
            let rect = CGRect(x: CGFloat(i % 9) * side, y: CGFloat(i / 9) * side, width: side, height: side).insetBy(dx: side * 0.08, dy: side * 0.08)
            let color: Color = switch cell {
            case 1: Chalk.white.opacity(0.4)
            case 2: Chalk.yellow
            case 3: Color.red
            default: .white.opacity(0.06)
            }
            gc.fill(Path(roundedRect: rect, cornerRadius: side * 0.15), with: .color(color))
        }
        for k in 1..<3 {
            let at = CGFloat(k * 3) * side
            gc.stroke(Path { $0.move(to: CGPoint(x: at, y: 0)); $0.addLine(to: CGPoint(x: at, y: side * 9)) }, with: .color(.white.opacity(0.5)), lineWidth: 1)
            gc.stroke(Path { $0.move(to: CGPoint(x: 0, y: at)); $0.addLine(to: CGPoint(x: side * 9, y: at)) }, with: .color(.white.opacity(0.5)), lineWidth: 1)
        }
    }

    private func lab(_ gc: GraphicsContext, _ size: CGSize, _ flasks: [[Int]], _ capacity: Int, _ sealed: [Bool]) {
        let rows = flasks.count > 7 ? 2 : 1
        let perRow = (flasks.count + rows - 1) / rows
        let slot = CGSize(width: size.width / CGFloat(perRow), height: size.height / CGFloat(rows))
        let tube = CGSize(width: slot.width * 0.7, height: slot.height * 0.88)
        let layer = tube.height / CGFloat(max(1, capacity))
        for (i, flask) in flasks.enumerated() {
            let origin = CGPoint(x: CGFloat(i % perRow) * slot.width + (slot.width - tube.width) / 2,
                                 y: CGFloat(i / perRow) * slot.height + (slot.height - tube.height) / 2)
            let glass = Path(roundedRect: CGRect(origin: origin, size: tube), cornerRadius: tube.width / 2)
            var inside = gc
            inside.clip(to: glass)
            for (k, reagent) in flask.enumerated() {
                let rect = CGRect(x: origin.x, y: origin.y + tube.height - CGFloat(k + 1) * layer, width: tube.width, height: layer + 0.5)
                inside.fill(Path(rect), with: .color(Reagent.of(reagent).color))
            }
            let done = sealed.indices.contains(i) && sealed[i]
            gc.stroke(glass, with: .color(done ? Color.labGlow : .white.opacity(0.45)), lineWidth: done ? 1.5 : 0.75)
        }
    }

    private func hexes(_ gc: GraphicsContext, _ size: CGSize, _ cells: [[Int]], _ stacks: [[Int]]) {
        let (xs, ys) = (cells.map(HexPlace.x), cells.map(HexPlace.y))
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return }
        // A cell's width, so the board fits.
        let unit = min(size.width / (maxX - minX + 1), size.height / (maxY - minY + 2 / sqrt(3)))
        let radius = unit / sqrt(3)
        let offset = CGPoint(x: (size.width - (maxX - minX + 1) * unit) / 2, y: (size.height - (maxY - minY + 2 / sqrt(3)) * unit) / 2)
        for (i, cell) in cells.enumerated() {
            let centre = CGPoint(x: offset.x + (HexPlace.x(cell) - minX + 0.5) * unit, y: offset.y + (HexPlace.y(cell) - minY) * unit + radius)
            let hex = Path { p in
                for k in 0..<6 {
                    let angle = Double.pi / 3 * Double(k) - Double.pi / 2
                    let point = CGPoint(x: centre.x + radius * 0.9 * cos(angle), y: centre.y + radius * 0.9 * sin(angle))
                    if k == 0 { p.move(to: point) } else { p.addLine(to: point) }
                }
                p.closeSubpath()
            }
            if let top = stacks[i].last {
                // Taller stacks, brighter: a cell's height at a glance.
                gc.fill(hex, with: .color(Gem.of(top).color.opacity(0.55 + 0.45 * min(1, Double(stacks[i].count) / 6))))
            } else {
                gc.stroke(hex, with: .color(.white.opacity(0.25)), lineWidth: 0.75)
            }
        }
    }

    private func blocks(_ gc: GraphicsContext, _ size: CGSize, _ n: Int, _ squares: [Int?]) {
        let side = min(size.width, size.height) / CGFloat(max(1, n))
        gc.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: side * CGFloat(n), height: side * CGFloat(n)), cornerRadius: side * 0.3),
                with: .color(ToyBox.mapleDark.opacity(0.5)))
        for (i, kind) in squares.enumerated() {
            guard let kind else { continue }
            let rect = CGRect(x: CGFloat(i % n) * side, y: CGFloat(i / n) * side, width: side, height: side).insetBy(dx: side * 0.06, dy: side * 0.06)
            gc.fill(Path(roundedRect: rect, cornerRadius: side * 0.2), with: .color(ToyBox.paint(kind)))
        }
    }
}
