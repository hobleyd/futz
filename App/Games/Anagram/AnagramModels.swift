import Foundation

/// Anagrams' front page (`anagram.catalog`): the lengths you can pick and
/// how you've done at each.
struct AnagramCatalog: Codable, Equatable, Sendable {
    struct Length: Codable, Hashable, Identifiable, Sendable {
        let length: Int
        /// Puzzles finished, by finding every word or showing them.
        let played: Int
        /// Finished by finding every word.
        let completed: Int
        var id: Int { length }
    }
    let lengths: [Length]
    let inProgress: Bool
    let dictionarySize: Int
    /// Words shorter than this don't count.
    let minWord: Int
    let maxLetters: Int
}

/// A puzzle (core/src/anagram/game.rs): the letters and a slot for every
/// word they make, shortest first.
struct AnagramGame: Codable, Equatable, Sendable {
    struct Word: Codable, Hashable, Sendable {
        let length: Int
        /// Once found, or once the puzzle's over.
        let word: String?
        let found: Bool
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
    let finished: Bool
    let revealed: Bool
}

/// What the engine made of a guess.
enum AnagramGuess: String, Codable, Sendable {
    case found
    case alreadyFound = "already_found"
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
