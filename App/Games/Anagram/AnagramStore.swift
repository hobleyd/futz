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

    // In a match (`game.versus`):
    /// The other player's name, for what they find.
    var opponentName = "Your opponent"
    /// A word found here, to tell the other phone.
    var onFound: ((String) -> Void)?
    /// The player ended the match, to tell the other phone.
    var onEndMatch: (() -> Void)?
    /// The engine calls a match makes, one after another: a word the other
    /// player found mustn't be overtaken by the answer to an earlier guess.
    private var queue: Task<Void, Never>?

    struct Feedback: Equatable {
        let word: String
        let result: AnagramGuess
        /// In a match, the other player found it (`result` is `.taken`).
        var byOpponent = false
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
    }

    /// The game in progress, if there's one that isn't over: a puzzle being
    /// played, or one just completed, waiting to be looked over before the
    /// next is dealt.
    var inProgress: AnagramGame? {
        guard let game, !game.revealed else { return nil }
        return game
    }

    /// The puzzle's letters, in capitals.
    var letters: [Character] { Array(game?.letters.uppercased() ?? "") }

    /// Deals the letters of a random word `length` long. With a `seed`, it's
    /// a match: the same seed and `grid` deal the same puzzle on the other
    /// phone.
    @discardableResult
    func start(length: Int, seed: UInt64? = nil, grid: GridLimits? = nil) async -> Bool {
        await replaceGame { try await self.service.newGame(length: length, grid: grid ?? self.gridLimits, seed: seed) }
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
        if let known = game.words.first(where: { $0.word == lower }) {
            feedback = Feedback(word: word, result: known.taken ? .taken : .alreadyFound)
            return
        }
        await serially {
            do {
                let out = try await self.service.guess(lower)
                guard out.game.id == self.game?.id else { return }
                self.game = out.game
                self.feedback = Feedback(word: word, result: out.result)
                // Found and kept: the puzzle wasn't over.
                if out.result == .found, let found = out.game.words.first(where: { $0.word == lower }) {
                    self.lastFound = lower
                    if !found.inGrid { self.lastExtra = lower }
                    if out.game.versus && found.found { self.onFound?(lower) }
                }
                // Completed: it stays to look over (and tap for definitions)
                // till the player asks for the next.
                if out.game.completed && !out.game.versus { self.catalog = try? await self.service.catalog() }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// In a match, the other player found `word`. If it was found here too,
    /// the host (`winsTies`) keeps it.
    func opponentFound(_ word: String, winsTies: Bool) async {
        await serially {
            guard let before = self.game, before.versus else { return }
            do {
                let after = try await self.service.opponentFound(word, winsTies: winsTies)
                guard after.id == before.id else { return }
                self.game = after
                let lower = word.lowercased()
                let wasTaken = before.words.contains { $0.word == lower && $0.taken }
                if !wasTaken, after.words.contains(where: { $0.word == lower && $0.taken }) {
                    self.feedback = Feedback(word: word.uppercased(), result: .taken, byOpponent: true)
                    if self.lastFound == lower { self.lastFound = nil }
                    if self.lastExtra == lower { self.lastExtra = nil }
                }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// Runs `op` once the engine calls before it are done.
    private func serially(_ op: @escaping @MainActor () async -> Void) async {
        let before = queue
        let task = Task { @MainActor in
            await before?.value
            await op()
        }
        queue = task
        await task.value
    }

    /// Once the crossword's complete and the player's ready, deals another puzzle of as many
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

    /// Shows the crossword's letter at (row, col), for a point a blank
    /// square of the words through it.
    func showLetter(row: Int, col: Int) async {
        guard game?.finished == false else { return }
        do {
            game = try await service.showLetter(row: row, col: col)
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Shows every word and ends the game, for a point a blank square. In a
    /// match, it ends the match for both (at no cost): `fromOpponent` if the
    /// other player ended it.
    func giveUp(fromOpponent: Bool = false) async {
        await serially {
            guard let game = self.game, !game.finished else { return }
            do {
                self.game = try await self.service.giveUp()
                self.feedback = nil
                if game.versus {
                    if !fromOpponent { self.onEndMatch?() }
                } else {
                    self.catalog = try? await self.service.catalog()
                }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
