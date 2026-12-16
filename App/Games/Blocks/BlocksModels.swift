import Foundation

/// Toy Blocks' front page (`blocks.catalog`).
struct BlocksCatalog: Codable, Equatable, Sendable {
    let played: Int
    let best: Int?
    let inProgress: Bool
}

/// A piece (core/src/blocks/shapes.rs): `[row, column]` of each block from
/// the top-left of its bounding box.
struct BlocksShape: Codable, Hashable, Sendable {
    let kind: Int
    /// A tetromino's letter, or "V", "I5", "I3", "I2" or "X".
    let code: String
    /// What to call it: a tetromino's letter, "corner", "line of five", …
    let name: String
    let cells: [[Int]]
    let rows: Int
    let cols: Int
}

struct BlocksHandPiece: Codable, Hashable, Sendable {
    let shape: BlocksShape
    /// Whether it fits anywhere on the board.
    let fits: Bool
}

/// A game (core/src/blocks/game.rs).
struct BlocksGame: Codable, Equatable, Sendable {
    let id: String
    let size: Int
    /// Row by row: each cell the kind of block there, or nil.
    let board: [Int?]
    /// The pieces in hand; nil where one's been placed.
    let hand: [BlocksHandPiece?]
    let score: Int
    let lines: Int
    let bestClear: Int
    let pieces: Int
    let over: Bool
    /// Times the board's been emptied this game.
    let boardClears: Int

    func block(_ row: Int, _ col: Int) -> Int? { board[row * size + col] }

    /// Whether `shape` fits with its top-left at `(row, col)`.
    func fits(_ shape: BlocksShape, row: Int, col: Int) -> Bool {
        shape.cells.allSatisfy { cell in
            let (r, c) = (row + cell[0], col + cell[1])
            return (0..<size).contains(r) && (0..<size).contains(c) && block(r, c) == nil
        }
    }

    /// The rows and columns `shape` would fill there.
    func wouldClear(_ shape: BlocksShape, row: Int, col: Int) -> (rows: Set<Int>, cols: Set<Int>) {
        var filled = Set(board.indices.filter { board[$0] != nil })
        for cell in shape.cells { filled.insert((row + cell[0]) * size + col + cell[1]) }
        let rows = (0..<size).filter { r in (0..<size).allSatisfy { filled.contains(r * size + $0) } }
        let cols = (0..<size).filter { c in (0..<size).allSatisfy { filled.contains($0 * size + c) } }
        return (Set(rows), Set(cols))
    }
}

/// What placing a piece did.
struct BlocksPlacement: Codable, Equatable, Sendable {
    let placed: Bool
    let rows: [Int]
    let cols: [Int]
    /// Lines cleared at once (0 if none).
    let multiplier: Int
    /// For emptying the board (0 if it didn't): 100 times how many times
    /// it's been emptied this game. Part of `points`.
    let bonus: Int
    let points: Int
}

struct BlocksPlaceResult: Codable, Equatable, Sendable {
    let placement: BlocksPlacement
    let game: BlocksGame
    let best: Int?
}
