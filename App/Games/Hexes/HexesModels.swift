import Foundation

/// A level (core/src/hexes/mod.rs): how many colours, how big a board, how
/// many stacks on it.
struct HexesLevel: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let blurb: String
    let colours: Int
    /// Cells from the centre to the edge (2: 19 cells, 3: 37).
    let radius: Int
    let stacks: Int
}

/// Hexes' front page (`hexes.catalog`): the levels and how you've done.
struct HexesCatalog: Codable, Equatable, Sendable {
    struct Entry: Codable, Hashable, Identifiable, Sendable {
        let level: HexesLevel
        /// Games finished, emptied or not.
        let played: Int
        /// The highest score.
        let best: Int?
        /// Boards emptied.
        let cleared: Int
        /// The fewest moves a board's been emptied in.
        let bestMoves: Int?
        var id: String { level.id }
    }
    let levels: [Entry]
    let inProgress: Bool
}

/// A board in play (core/src/hexes/game.rs).
struct HexesGame: Codable, Equatable, Sendable {
    let id: String
    let level: HexesLevel
    /// Each cell's place, `[q, r]` in axial coordinates (pointy-topped
    /// hexagons), row by row from the top.
    let cells: [[Int]]
    /// Each cell's tiles, bottom first, as colour numbers.
    let stacks: [[Int]]
    /// Tiles of one colour, and nothing else, that fly away.
    let clearAt: Int
    /// Tiles that have flown away: a point each.
    let score: Int
    /// Tiles dealt: the score for emptying the board.
    let total: Int
    /// Moves and undos.
    let moves: Int
    let canUndo: Bool
    /// The board is empty.
    let cleared: Bool
    /// Cleared, or ended: recorded, nothing more to do.
    let over: Bool
    /// No empty cell to move to.
    let stuck: Bool

    /// The cells touching `cell`.
    func neighbours(of cell: Int) -> [Int] {
        let (q, r) = (cells[cell][0], cells[cell][1])
        return cells.indices.filter { i in
            let (dq, dr) = (cells[i][0] - q, cells[i][1] - r)
            return [[1, 0], [1, -1], [0, -1], [-1, 0], [-1, 1], [0, 1]].contains([dq, dr])
        }
    }

    /// The top colour of a stack and how many of it are on top.
    func top(_ cell: Int) -> (colour: Int, run: Int)? {
        guard let colour = stacks[cell].last else { return nil }
        return (colour, stacks[cell].reversed().prefix { $0 == colour }.count)
    }
}

/// A top run that piled onto the moved stack.
struct HexesGather: Codable, Hashable, Sendable {
    let from: Int
    let count: Int
}

/// What a move did.
struct HexesMove: Codable, Hashable, Sendable {
    let from: Int
    let to: Int
    let colour: Int
    /// Tiles taken off `from`.
    let moved: Int
    /// The stacks touching `to` that piled on, in order.
    let gathered: [HexesGather]
    /// Tiles that flew away from `to` (0 if none did).
    let cleared: Int
    /// The merges the board made by itself afterwards, in order.
    let chain: [HexesStep]

    /// Every tile that flew away, from the move and its chain.
    var points: Int { cleared + chain.map(\.cleared).reduce(0, +) }
}

/// A merge the board made by itself as it settled: wherever two touching
/// stacks show the same colour on top, the engine moves one's top run onto
/// the other (the better place for it).
struct HexesStep: Codable, Hashable, Sendable {
    let from: Int
    let to: Int
    let colour: Int
    /// Tiles taken off `from`.
    let count: Int
    /// Tiles that then flew away from `to` (0 if none did).
    let cleared: Int
}

struct HexesMoveResult: Codable, Equatable, Sendable {
    /// Nil if it couldn't go there.
    let move: HexesMove?
    let game: HexesGame
}
