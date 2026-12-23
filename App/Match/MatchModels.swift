import Foundation
import SwiftUI

/// A game two phones play at once: which game, and what it's dealt from.
enum MatchGame: Codable, Hashable, Sendable {
    case anagram(length: Int)
    case sudoku(rule: String, name: String)
    case lab(level: String, name: String)
    case blocks
    case hexes(level: String, name: String)

    var title: String {
        switch self {
        case let .anagram(length): "Anagrams · \(length) letters"
        case let .sudoku(_, name): "Sudoku · \(name)"
        case let .lab(_, name): "Mad Lab · \(name)"
        case .blocks: "Toy Blocks"
        case let .hexes(_, name): "Hexes · \(name)"
        }
    }

    /// How the match is won.
    var scoring: MatchScoring {
        switch self {
        case .anagram: .words
        case .blocks: .points
        case .sudoku, .lab, .hexes: .race
        }
    }

    /// One line on how it's won, for the game picker.
    var rule: String {
        switch scoring {
        case .race: "First to finish wins."
        case .points: "The same pieces to start. Highest score when you're both out of room wins."
        case .words: "The same letters. A word goes to whoever finds it first. Most points wins."
        }
    }
}

enum MatchScoring: Sendable {
    /// The same puzzle; first to finish it wins (Sudoku, Mad Lab, Hexes).
    case race
    /// No finish line: the higher score once both are out wins (Toy Blocks).
    case points
    /// One puzzle shared: each word goes to whoever finds it first; the
    /// higher score once the crossword's complete wins (Anagrams).
    case words
}

/// What the host sends to start a match. Both phones deal from `seed`.
struct MatchSetup: Codable, Equatable, Sendable {
    let id: UUID
    let game: MatchGame
    let seed: UInt64
    /// Anagrams: the crossword's size, so it's laid out the same on both
    /// (what fits on the smaller screen).
    let grid: GridLimits?
}

/// How a player's game ended.
struct MatchFinish: Codable, Equatable, Sendable {
    /// Seconds from the start of the match.
    let seconds: Double
    /// Finished the puzzle (false: gave up or out of moves).
    let solved: Bool
    /// The score, for a game scored by points.
    let score: Int?
}

/// What the two phones say to each other.
enum MatchMessage: Codable, Sendable {
    /// First thing on connecting. `invited`: this phone sent the invitation
    /// (and so hosts). `token` breaks the tie if both did.
    case hello(name: String, protocolVersion: Int, appVersion: String, grid: GridLimits, invited: Bool, token: UInt64)
    /// The host's chosen game: start it.
    case start(MatchSetup)
    /// Anagrams: a word found.
    case found(match: UUID, word: String)
    /// How far the player's got, after every move.
    case progress(match: UUID, progress: MatchProgress)
    /// The player's board, after every move, for the other's miniature.
    case board(match: UUID, board: MatchBoard)
    case finished(match: UUID, result: MatchFinish)
    /// Anagrams: the player ended the match.
    case endMatch(match: UUID)
    /// The host's back to picking a game.
    case lobby
}

/// The outcome of a match, once it's known.
enum MatchVerdict: Equatable, Sendable {
    case won(String)
    case lost(String)
    case draw(String)

    var headline: String {
        switch self {
        case .won: "You win!"
        case .lost: "You lose"
        case .draw: "A draw"
        }
    }

    var detail: String {
        switch self {
        case let .won(d), let .lost(d), let .draw(d): d
        }
    }

    /// Who's won a race or a game for points, from how each player
    /// finished (nil: still playing). Nil while it's still open.
    static func decide(_ scoring: MatchScoring, mine: MatchFinish?, theirs: MatchFinish?, opponent: String) -> MatchVerdict? {
        switch scoring {
        case .race:
            switch (mine, theirs) {
            case let (m?, t?):
                switch (m.solved, t.solved) {
                case (true, true):
                    if m.seconds < t.seconds { return .won("\(formatDuration(m.seconds)) to \(formatDuration(t.seconds))") }
                    if m.seconds > t.seconds { return .lost("\(opponent) took \(formatDuration(t.seconds)), you \(formatDuration(m.seconds))") }
                    return .draw("Both in \(formatDuration(m.seconds))")
                case (true, false): return .won("Finished in \(formatDuration(m.seconds)); \(opponent) gave up")
                case (false, true): return .lost("\(opponent) finished in \(formatDuration(t.seconds))")
                case (false, false): return .draw("Neither of you finished")
                }
            case let (m?, nil):
                return m.solved ? .won("Finished first, in \(formatDuration(m.seconds))") : nil
            case let (nil, t?):
                return t.solved ? .lost("\(opponent) finished first, in \(formatDuration(t.seconds))") : nil
            case (nil, nil):
                return nil
            }
        case .points:
            guard let m = mine?.score, let t = theirs?.score else { return nil }
            return compare(m, t, opponent: opponent)
        case .words:
            return nil
        }
    }

    /// The higher score wins.
    static func compare(_ mine: Int, _ theirs: Int, opponent: String) -> MatchVerdict {
        if mine > theirs { return .won("\(mine) points to \(theirs)") }
        if mine < theirs { return .lost("\(opponent) scored \(theirs), you \(mine)") }
        return .draw("\(mine) points each")
    }
}

extension EnvironmentValues {
    /// Playing a match against another phone: a game's screen leaves out
    /// starting another game, giving up and leaving (the match bar has those).
    @Entry var inMatch = false
}
