import Foundation

/// A solving rule (core/src/sudoku/technique.rs).
struct RuleInfo: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let tier: String
    let tierName: String
    let rank: Int
    let summary: String
    let explanation: String
}

/// A small worked example of a rule (core/src/sudoku/example.rs): a board
/// with just the digits and notes that matter, and the step the rule takes.
struct RuleExample: Codable, Equatable, Sendable {
    struct Step: Codable, Equatable, Sendable {
        /// `[cell, digit]` pairs.
        let placements: [[Int]]
        let eliminations: [[Int]]
        /// The digits the pattern is about.
        let digits: [Int]
        /// Houses: rows 0–8, columns 9–17, boxes 18–26.
        let houses: [Int]
        /// The cells of the pattern.
        let cells: [Int]
    }
    let technique: RuleInfo
    let cells: [SudokuCell]
    let step: Step
    let caption: String
}

struct RuleUse: Codable, Hashable, Sendable {
    let technique: RuleInfo
    let count: Int
}

struct SudokuCell: Codable, Hashable, Sendable {
    let value: Int
    let given: Bool
    let notes: [Int]
    /// Shares its digit with a cell in the same row, column or box.
    let conflict: Bool

    static let empty = SudokuCell(value: 0, given: false, notes: [], conflict: false)
}

/// A puzzle in play, as the engine reports it after every move.
struct SudokuGame: Codable, Equatable, Sendable {
    let id: String
    let puzzle: String
    /// The hardest rule it needs; nil when it needs more than Futz's rules.
    let technique: RuleInfo?
    let uses: [RuleUse]
    /// "bank", "generated" or "entered".
    let source: String
    let cells: [SudokuCell]
    let elapsed: Double
    let hints: Int
    let solved: Bool
    let canUndo: Bool
    let canRedo: Bool
    /// How many of each digit 1–9 are still to place.
    let remaining: [Int]
}

/// What a hint says, from least to most revealing: `title` and `message`,
/// then `location` and `cells`, then `digitsText` (if any). Never an answer.
struct SudokuHint: Codable, Equatable, Sendable {
    /// "technique", "mistake", "wrong_note", "stuck" or "solved".
    let kind: String
    let technique: RuleInfo?
    let title: String
    let message: String
    let location: String
    let cells: [Int]
    let digits: [Int]
    let digitsText: String?

    /// How many levels this hint can reveal.
    var levels: Int {
        if kind != "technique" { return location.isEmpty ? 1 : 2 }
        return digitsText == nil ? 2 : 3
    }
}

struct SudokuHintResult: Codable, Sendable {
    let hint: SudokuHint
    let game: SudokuGame
}

struct SudokuCatalog: Codable, Equatable, Sendable {
    struct Rule: Codable, Equatable, Identifiable, Sendable {
        let technique: RuleInfo
        /// Puzzles in the bank needing this rule.
        let available: Int
        let solved: Int
        /// Solved without a hint.
        let clean: Int
        let bestSeconds: Double?
        var id: String { technique.id }
    }
    struct Tier: Codable, Equatable, Identifiable, Sendable {
        let tier: String
        let name: String
        let blurb: String
        let rules: [Rule]
        var id: String { tier }
    }
    let tiers: [Tier]
    let inProgress: Bool
}

struct SudokuGrade: Codable, Equatable, Sendable {
    /// The hardest rule needed; nil when the rules can't finish it.
    let technique: RuleInfo?
    let solvedByRules: Bool
    let uses: [RuleUse]
    let clues: Int
}

extension SudokuGame {
    /// Anything to clear: a digit or note the player has put in.
    var canRestart: Bool {
        !solved && cells.contains { !$0.given && ($0.value != 0 || !$0.notes.isEmpty) }
    }
}

/// A note that clashed with a digit in its row, column or box, so didn't go in.
struct NoteBlast: Equatable, Identifiable, Sendable {
    let cell: Int
    let digit: Int
    let id = UUID()
}

enum SudokuMove: Equatable, Sendable {
    case place(cell: Int, digit: Int)
    case note(cell: Int, digit: Int)
    case erase(cell: Int)
    case undo
    /// Back to the puzzle as dealt: every entry and note cleared (undoable).
    case restart
    case autoNotes
    /// Saves the time played, nothing else.
    case saveTime
}

/// "4:07", or "1:02:33" past an hour.
func formatDuration(_ seconds: Double) -> String {
    let s = max(0, Int(seconds))
    let (h, m, sec) = (s / 3600, (s % 3600) / 60, s % 60)
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
}
