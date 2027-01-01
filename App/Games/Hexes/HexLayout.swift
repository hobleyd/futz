import Foundation

/// Which way you're looking at the board, in radians: how far it's been spun
/// round, and how far over it's tilted, from nearly side on to straight above.
/// It can't be turned over: there's nothing underneath.
struct HexSpin: Equatable {
    var yaw: CGFloat = 0
    var tilt: CGFloat = HexSpin.homeTilt

    /// How much closer rows are, as the board's dealt, than they'd be seen from straight above.
    static let squash: CGFloat = 0.82
    static let homeTilt: CGFloat = asin(squash)
    static let lowest: CGFloat = 0.3

    /// Dragged across the screen by this many radians: the front of the board follows the finger.
    func dragged(by d: CGSize) -> HexSpin {
        HexSpin(yaw: yaw - d.width, tilt: min(max(Self.lowest, tilt + d.height), .pi / 2))
    }

    /// The same view, with no more than half a turn to undo to get back.
    var nearest: HexSpin { HexSpin(yaw: yaw - 2 * .pi * (yaw / (2 * .pi)).rounded(), tilt: tilt) }

    /// `t` of the way back to how the board's dealt.
    func home(_ t: CGFloat) -> HexSpin {
        HexSpin(yaw: yaw * (1 - t), tilt: tilt + (Self.homeTilt - tilt) * t)
    }

    var isHome: Bool { abs(nearest.yaw) < 0.01 && abs(tilt - Self.homeTilt) < 0.01 }
}

/// How the board's turned over time: still, coasting after a flick, or on its
/// way back to how it was dealt.
struct HexMotion: Equatable {
    private enum Kind: Equatable {
        case still
        /// Round, at `speed` radians a second at first, slowing.
        case coasting(speed: CGFloat)
        case home
    }

    private let kind: Kind
    private let from: HexSpin
    private let start: Date
    /// How long till it's still.
    let duration: Double

    private static let drag: CGFloat = 3.5

    static func still(_ spin: HexSpin) -> HexMotion {
        HexMotion(kind: .still, from: spin.nearest, start: .distantPast, duration: 0)
    }

    /// Carries on round after a flick, `speed` in radians a second across the screen.
    static func coasting(from spin: HexSpin, speed: CGFloat, at start: Date) -> HexMotion {
        guard abs(speed) > 0.3 else { return still(spin) }
        return HexMotion(kind: .coasting(speed: min(max(-9, speed), 9)), from: spin, start: start, duration: 1.6)
    }

    static func home(from spin: HexSpin, at start: Date) -> HexMotion {
        HexMotion(kind: .home, from: spin.nearest, start: start, duration: 0.45)
    }

    func spin(at now: Date) -> HexSpin {
        let t = CGFloat(min(max(0, now.timeIntervalSince(start)), duration))
        switch kind {
        case .still:
            return from
        case let .coasting(speed):
            return from.dragged(by: CGSize(width: speed / Self.drag * (1 - exp(-Self.drag * t)), height: 0))
        case .home:
            let u = t / CGFloat(duration)
            return from.home(u * u * (3 - 2 * u))
        }
    }
}

/// A hexagon lying flat on the board, as it's seen, its corners in order.
struct HexOutline {
    /// An edge whose side can be seen, from corner `corner` to the next.
    struct Edge: Equatable {
        let corner: Int
        /// How far it faces right, from -1 to 1.
        let right: CGFloat
    }

    /// How much closer rows are than from straight above.
    let depth: CGFloat
    /// Each corner, for a hexagon of radius 1 about nothing.
    let corners: [CGPoint]
    /// The edges whose sides can be seen, each joined to the next.
    let front: [Edge]

    /// As the board's dealt.
    static let home = HexOutline(HexSpin())

    init(_ spin: HexSpin) {
        let depth = sin(spin.tilt)
        let turns: [CGFloat] = (0..<6).map { CGFloat.pi / 6 + CGFloat($0) * .pi / 3 + spin.yaw }
        let seen: [Bool] = turns.map { sin($0 + .pi / 6) > 0.001 }
        let first = (0..<6).first { seen[$0] && !seen[($0 + 5) % 6] } ?? 0
        self.depth = depth
        corners = turns.map { CGPoint(x: cos($0), y: sin($0) * depth) }
        front = (0..<6).map { (first + $0) % 6 }.filter { seen[$0] }.map { Edge(corner: $0, right: cos(turns[$0] + .pi / 6)) }
    }

    func corner(_ i: Int, at center: CGPoint, radius: CGFloat) -> CGPoint {
        CGPoint(x: center.x + corners[i % 6].x * radius, y: center.y + corners[i % 6].y * radius)
    }

    /// Every corner.
    func points(at center: CGPoint, radius: CGFloat) -> [CGPoint] {
        (0..<6).map { corner($0, at: center, radius: radius) }
    }

    /// The corners along the edges nearest you.
    func rim(at center: CGPoint, radius: CGFloat) -> [CGPoint] {
        (front.prefix(1).map(\.corner) + front.map { $0.corner + 1 }).map { corner($0, at: center, radius: radius) }
    }
}

/// Where each cell and tile goes: pointy-topped hexagons on a flat board, rows
/// half a cell apart, seen from wherever `spin` says, with room above the top
/// row for its stacks.
struct HexLayout {
    let cells: [[Int]]
    let radius: Int
    let size: CGSize
    /// Centre to corner of a cell: the same however it's turned.
    let hex: CGFloat
    let outline: HexOutline
    /// How much of anything's height shows: 1 as the board's dealt, 0 from straight above.
    let upright: CGFloat
    /// The cells, farthest from you first: the order to draw them in.
    let order: [Int]
    private let across: CGFloat
    private let round: CGFloat

    /// Room above the board for stacks, in cells.
    private static let headroom: CGFloat = 2

    init(cells: [[Int]], radius: Int, size: CGSize, spin: HexSpin = HexSpin()) {
        self.cells = cells
        self.radius = radius
        self.size = size
        let r = CGFloat(radius)
        let wide = (2 * r + 1) * CGFloat(3).squareRoot()
        let tall = (3 * r + 2) * HexSpin.squash + Self.headroom
        hex = max(1, min(size.width / wide, size.height / tall))
        outline = HexOutline(spin)
        upright = cos(spin.tilt) / cos(HexSpin.homeTilt)
        let across = cos(spin.yaw), round = sin(spin.yaw)
        self.across = across
        self.round = round
        let depths = cells.map { Self.place($0, across, round).y }
        order = cells.indices.sorted { depths[$0] < depths[$1] }
    }

    /// The same board, seen from somewhere else.
    func seen(_ spin: HexSpin) -> HexLayout {
        HexLayout(cells: cells, radius: radius, size: size, spin: spin)
    }

    /// A tile's radius: a little inside its cell.
    var tile: CGFloat { hex * 0.88 }
    /// How much of a tile's edge shows, and how far each tile sits above
    /// the one below.
    var thickness: CGFloat { hex * 0.25 * upright }

    /// A cell's place once it's spun, in `hex`es from the middle: x across, y towards you.
    private static func place(_ cell: [Int], _ across: CGFloat, _ round: CGFloat) -> CGPoint {
        let (q, r) = (CGFloat(cell[0]), CGFloat(cell[1]))
        let x = CGFloat(3).squareRoot() * (q + r / 2), y = 1.5 * r
        return CGPoint(x: x * across - y * round, y: x * round + y * across)
    }

    func center(_ i: Int) -> CGPoint {
        let at = Self.place(cells[i], across, round)
        return CGPoint(x: size.width / 2 + hex * at.x,
                       y: size.height / 2 + hex * (at.y * outline.depth + Self.headroom / 2 * upright))
    }

    /// Where the top of the `height`th tile of a cell's stack goes (0 at the bottom).
    func spot(_ cell: Int, _ height: Int) -> CGPoint {
        let c = center(cell)
        return CGPoint(x: c.x, y: c.y - thickness * CGFloat(height + 1))
    }

    /// The cell under a point: the nearest stack there, or else the bare
    /// cell. `heights` is how many tiles are on each.
    func cell(at point: CGPoint, heights: [Int]) -> Int? {
        let stack = order.last { i in
            guard heights[i] > 0 else { return false }
            let c = center(i)
            return (0...heights[i] * 2).contains { within(point, CGPoint(x: c.x, y: c.y - thickness * CGFloat($0) / 2), tile) }
        }
        return stack ?? order.last { within(point, center($0), hex) }
    }

    private func within(_ point: CGPoint, _ center: CGPoint, _ radius: CGFloat) -> Bool {
        // Back flat on the board, and unspun.
        let x = (point.x - center.x) / radius, y = (point.y - center.y) / radius / outline.depth
        let a = abs(x * across + y * round), b = abs(y * across - x * round)
        let root = CGFloat(3).squareRoot()
        return a <= root / 2 && b + a / root <= 1
    }
}
