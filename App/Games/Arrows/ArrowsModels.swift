import Foundation

/// A level (core/src/arrows/mod.rs): how big the cube's faces are.
struct ArrowsLevel: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let blurb: String
    /// Squares along each edge of a face.
    let size: Int
}

/// Arrows' front page (`arrows.catalog`): the levels and how you've done.
struct ArrowsCatalog: Codable, Equatable, Sendable {
    struct Entry: Codable, Hashable, Identifiable, Sendable {
        let level: ArrowsLevel
        let cleared: Int
        /// Cleared without a miss.
        let clean: Int
        let fewestMisses: Int?
        var id: String { level.id }
    }
    let levels: [Entry]
    let inProgress: Bool
}

struct CubeArrow: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let face: Int
    /// Its squares as [row, column], head first; always two or more.
    let cells: [[Int]]

    /// The way it points, as (rows, columns).
    var heading: (row: Int, col: Int) { (cells[0][0] - cells[1][0], cells[0][1] - cells[1][1]) }
    var direction: String {
        switch heading {
        case (-1, _): "up"
        case (1, _): "down"
        case (_, -1): "left"
        default: "right"
        }
    }
}

/// A cube in play (core/src/arrows/game.rs).
struct ArrowsGame: Codable, Equatable, Sendable {
    let id: String
    let level: ArrowsLevel
    /// The arrows still on the cube.
    let arrows: [CubeArrow]
    /// How many there were.
    let total: Int
    /// Taps on an arrow that hit another.
    let misses: Int
    let solved: Bool

    /// Taps so far: each either clears an arrow or misses.
    var taps: Int { total - arrows.count + misses }
    func left(on face: Int) -> Int { arrows.count { $0.face == face } }
}

/// What a tap did.
struct ArrowSlide: Codable, Equatable, Sendable {
    let arrow: Int
    /// Empty squares its head crossed.
    let clear: Int
    /// The arrow it hit, if it didn't get to the edge.
    let hit: Int?
}

struct ArrowsTapResult: Codable, Equatable, Sendable {
    let slide: ArrowSlide
    let game: ArrowsGame
}
