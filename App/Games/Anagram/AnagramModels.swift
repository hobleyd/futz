import Foundation

/// Anagrams' front page (`anagram.catalog`): the lengths you can pick and
/// how you've done at each.
struct AnagramCatalog: Codable, Equatable, Sendable {
    struct Length: Codable, Hashable, Identifiable, Sendable {
        let length: Int
        /// Puzzles finished, by finding every word or showing them.
        let played: Int
        /// Finished by finding every word in the crossword.
        let completed: Int
        /// The highest score, if there's been one.
        let bestScore: Int?
        var id: Int { length }
    }
    let lengths: [Length]
    let inProgress: Bool
    let dictionarySize: Int
    /// Words shorter than this don't count.
    let minWord: Int
    let maxLetters: Int
}

/// A puzzle (core/src/anagram/game.rs): the letters, a slot for every word
/// they make (shortest first), and as many of them as fit laid out as a
/// crossword. Finding every word in the crossword completes it, and the game
/// goes on to another with the score carried over; giving up ends the game.
struct AnagramGame: Codable, Equatable, Sendable {
    struct Word: Codable, Hashable, Sendable {
        let length: Int
        /// Once found, or once the puzzle's over.
        let word: String?
        let found: Bool
        let inGrid: Bool
        /// A point a letter, two if it isn't in the crossword.
        let points: Int
        /// In a match, found by the other player.
        var taken = false
    }
    /// A word in the crossword.
    struct Entry: Codable, Hashable, Sendable {
        let row: Int
        let col: Int
        let across: Bool
        let length: Int
        /// Once found, or once the puzzle's over.
        let word: String?
        let found: Bool
        /// In a match, found by the other player.
        var taken = false

        /// Each letter's (row, col).
        var cells: [(row: Int, col: Int)] {
            (0..<length).map { across ? (row, col + $0) : (row + $0, col) }
        }
    }
    /// A letter the player paid to see.
    struct Shown: Codable, Hashable, Sendable {
        let row: Int
        let col: Int
        let letter: String
    }
    struct Grid: Codable, Equatable, Sendable {
        let rows: Int
        let cols: Int
        let entries: [Entry]
        let shown: [Shown]

        /// What showing the letter at (row, col) costs: the squares still
        /// blank in each word through it, added up (as core/src/anagram/game.rs
        /// works it out).
        func cost(row: Int, col: Int) -> Int {
            let known = knownSquares
            return entries.filter { $0.cells.contains { $0 == (row, col) } }
                .map { blanks(in: $0, known: known) }.reduce(0, +)
        }

        /// The squares with a letter showing, each as row * cols + col.
        var knownSquares: Set<Int> {
            Set(entries.filter { $0.word != nil }.flatMap(\.cells).map { $0.row * cols + $0.col }
                + shown.map { $0.row * cols + $0.col })
        }

        /// How many of `entry`'s squares aren't in `known`.
        func blanks(in entry: Entry, known: Set<Int>) -> Int {
            entry.cells.filter { !known.contains($0.row * cols + $0.col) }.count
        }
    }
    let id: String
    let letters: String
    /// "dealt" or "entered".
    let source: String
    /// The word the letters came from, once the puzzle's over.
    let sourceWord: String?
    let words: [Word]
    let found: Int
    let total: Int
    let grid: Grid
    /// Words in the crossword found, and how many there are.
    let gridFound: Int
    let gridTotal: Int
    /// The game's: what's carried over plus this puzzle's. Can go below
    /// nothing: each letter shown costs a point a blank square of the
    /// words through it, and giving up a point a blank square.
    let score: Int
    /// The score from the puzzles completed before this one.
    let carried: Int
    /// Which puzzle of the game this is, from 1.
    let puzzle: Int
    /// Squares in the crossword still blank: giving up costs a point each.
    let blanks: Int
    /// The puzzle's over: completed (the game goes on) or given up.
    let finished: Bool
    /// Every word in the crossword found: on to the next puzzle.
    let completed: Bool
    /// Given up: the game's over.
    let revealed: Bool
    /// A match against another phone: the other player's words are `taken`,
    /// and letters can't be shown.
    var versus = false
    /// In a match, what the other player's words score.
    var opponentScore = 0
}

/// What the engine made of a guess.
enum AnagramGuess: String, Codable, Sendable {
    case found
    case alreadyFound = "already_found"
    /// In a match, the other player found it first.
    case taken
    case tooShort = "too_short"
    case notTheLetters = "not_the_letters"
    case notAWord = "not_a_word"
}

struct AnagramGuessResult: Codable, Equatable, Sendable {
    let result: AnagramGuess
    let game: AnagramGame
}

/// What a word means (core/src/anagram/definitions.rs): its own meanings,
/// and the words it's a form of ("Plural of ROUND") with theirs.
struct WordDefinition: Codable, Equatable, Sendable {
    struct Sense: Codable, Hashable, Sendable {
        let text: String
        let examples: [String]
    }
    struct Link: Codable, Equatable, Sendable {
        let relation: String
        let note: String?
        let definition: WordDefinition
    }
    let word: String
    let senses: [Sense]
    let links: [Link]

    var isEmpty: Bool { senses.isEmpty && links.isEmpty }
}
