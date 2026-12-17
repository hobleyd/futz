import Foundation
import Observation

/// Anagrams' screens' state: the front page, the puzzle in play, the order
/// the letters sit round the wheel, and what the last guess came to. Whether
/// a word counts is the engine's call.
@MainActor
@Observable
final class AnagramStore {
    let service: AnagramService

    private(set) var catalog: AnagramCatalog?
    private(set) var game: AnagramGame?
    /// The letters' places round the wheel: `order[i]` is the index into
    /// `game.letters` of the letter in place `i`.
    private(set) var order: [Int] = []
    /// What the last guess came to, for the line above the wheel.
    private(set) var feedback: Feedback?
    /// The word just found, which the list scrolls to and lights up.
    private(set) var lastFound: String?
    /// The last word found that isn't in the crossword.
    private(set) var lastExtra: String?
    var error: String?
    private(set) var busy = false
    /// How big a new puzzle's crossword can be, from the size of the screen.
    var gridLimits = GridLimits.phone
    /// How long a completed crossword shows before the next puzzle's dealt.
    var nextPuzzleDelay: Duration = .seconds(2)

    struct Feedback: Equatable {
        let word: String
        let result: AnagramGuess
        /// Tells one guess from the next, even of the same word.
        let id = UUID()
    }

    init(service: AnagramService) {
        self.service = service
    }

    // MARK: Loading

    func load() async {
        do {
            async let c = service.catalog()
            async let g = service.current()
            catalog = try await c
            let current = try await g
            if game?.id != current?.id { setGame(current) }
        } catch {
            self.error = error.localizedDescription
        }
        // Left on a completed puzzle: deal the next.
        if game?.completed == true { await nextPuzzle() }
    }

    /// The game in progress, if there's one that isn't over: a puzzle being
    /// played, or one just completed with the next to come.
    var inProgress: AnagramGame? {
        guard let game, !game.revealed else { return nil }
        return game
    }

    /// The puzzle's letters, in capitals.
    var letters: [Character] { Array(game?.letters.uppercased() ?? "") }

    /// Deals the letters of a random word `length` long.
    @discardableResult
    func start(length: Int) async -> Bool {
        await replaceGame { try await self.service.newGame(length: length, grid: self.gridLimits) }
    }

    /// A puzzle from your own letters.
    @discardableResult
    func enter(letters: String) async -> Bool {
        await replaceGame { try await self.service.enter(letters: letters, grid: self.gridLimits) }
    }

    private func replaceGame(_ make: @escaping () async throws -> AnagramGame) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            setGame(try await make())
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func abandon() async {
        do {
            try await service.abandon()
            setGame(nil)
            catalog = try await service.catalog()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func setGame(_ new: AnagramGame?) {
        game = new
        order = Array(0..<(new?.letters.count ?? 0))
        feedback = nil
        lastFound = nil
        lastExtra = nil
    }

    // MARK: Play

    func shuffle() {
        guard order.count > 1 else { return }
        let before = order
        repeat { order.shuffle() } while order == before
    }

    /// A word traced on the wheel. A single letter (a tap, or a trace
    /// abandoned) is nothing.
    func guess(_ word: String) async {
        guard let game, !game.finished, word.count > 1 else { return }
        let lower = word.lowercased()
        if lower.count < (catalog?.minWord ?? 3) {
            feedback = Feedback(word: word, result: .tooShort)
            return
        }
        if game.words.contains(where: { $0.word == lower }) {
            feedback = Feedback(word: word, result: .alreadyFound)
            lastFound = lower
            return
        }
        do {
            let out = try await service.guess(lower)
            self.game = out.game
            feedback = Feedback(word: word, result: out.result)
            if out.result == .found {
                lastFound = lower
                if out.game.words.contains(where: { $0.word == lower && !$0.inGrid }) { lastExtra = lower }
            }
            if out.game.completed {
                catalog = try? await service.catalog()
                try? await Task.sleep(for: nextPuzzleDelay)
                await nextPuzzle()
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Once the crossword's complete, deals another puzzle of as many
    /// letters, with the score carried over.
    func nextPuzzle() async {
        guard let done = game, done.completed, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let next = try await service.next(grid: gridLimits)
            // Unless something else took the completed puzzle's place meanwhile.
            if game?.id == done.id { setGame(next) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Shows the crossword's letter at (row, col), for a point a letter of
    /// the words through it.
    func showLetter(row: Int, col: Int) async {
        guard game?.finished == false else { return }
        do {
            game = try await service.showLetter(row: row, col: col)
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Shows every word and ends the game, for a point a blank square.
    func giveUp() async {
        guard game?.finished == false else { return }
        do {
            game = try await service.giveUp()
            feedback = nil
            catalog = try? await service.catalog()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
