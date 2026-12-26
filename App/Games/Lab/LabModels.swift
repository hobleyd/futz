import Foundation

/// A level (core/src/lab/mod.rs): how many reagents a rack has.
struct LabLevel: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let blurb: String
    let colours: Int
    let flasks: Int
}

/// Mad Lab's front page (`lab.catalog`): the levels and how you've done.
struct LabCatalog: Codable, Equatable, Sendable {
    struct Entry: Codable, Hashable, Identifiable, Sendable {
        let level: LabLevel
        let solved: Int
        /// Solved without a hint.
        let clean: Int
        /// The fewest pours it's been solved in.
        let bestMoves: Int?
        var id: String { level.id }
    }
    let levels: [Entry]
    let inProgress: Bool
}

/// A rack in play (core/src/lab/game.rs).
struct LabGame: Codable, Equatable, Sendable {
    let id: String
    let level: LabLevel
    /// Each flask's layers, bottom first, as reagent numbers.
    let flasks: [[Int]]
    let capacity: Int
    /// Flasks full of one reagent: sealed.
    let complete: [Bool]
    /// Pours, undos and hints.
    let moves: Int
    let hints: Int
    let canUndo: Bool
    let solved: Bool
    /// No pour left that could help.
    let stuck: Bool
}

struct LabPourResult: Codable, Equatable, Sendable {
    /// Layers that moved: 0 if they couldn't.
    let poured: Int
    let game: LabGame
}

/// What the hint button says.
struct LabHint: Codable, Equatable, Sendable {
    /// "pour", "undo" or "unknown".
    let kind: String
    let from: Int?
    let to: Int?
    /// Pours to take back, for "undo".
    let undo: Int?
}

struct LabHintResult: Codable, Equatable, Sendable {
    let hint: LabHint
    let game: LabGame
}
