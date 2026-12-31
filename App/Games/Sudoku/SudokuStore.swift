import Foundation
import Observation

/// Sudoku's screens' state and logic: the catalog of rules, the game in
/// play, what's selected, notes mode, the clock and the current hint. The
/// rules of the game live in the engine; this only asks it and shows what it
/// says.
@MainActor
@Observable
final class SudokuStore {
    let service: SudokuService

    private(set) var catalog: SudokuCatalog?
    private(set) var game: SudokuGame?
    var selected: Int?
    /// Digits go in as pencil marks rather than answers.
    var notesMode = false
    /// The last note that clashed with a digit its cell sees, to blow up.
    var blast: NoteBlast?
    private(set) var hint: SudokuHint?
    /// How much of `hint` is showing: 1 the rule, 2 where, 3 which digits.
    private(set) var hintLevel = 0
    var error: String?
    private(set) var busy = false

    /// Seconds played before `runningSince`.
    private var clockBase: Double = 0
    private var runningSince: Date?

    init(service: SudokuService) {
        self.service = service
    }

    // MARK: Loading

    func load() async {
        do {
            async let c = service.catalog()
            async let g = service.current()
            catalog = try await c
            let current = try await g
            if game?.id != current?.id { setGame(current, running: false) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// The puzzle in progress, if there is one that isn't solved.
    var inProgress: SudokuGame? {
        guard let game, !game.solved else { return nil }
        return game
    }

    /// Deals a puzzle needing `rule` (from `seed`, in a match). False (with
    /// `error` set) if it couldn't.
    @discardableResult
    func start(rule: String, seed: UInt64? = nil) async -> Bool {
        await replaceGame { try await self.service.newGame(rule: rule, seed: seed) }
    }

    /// Starts playing a typed-in puzzle.
    @discardableResult
    func enter(puzzle: String) async -> Bool {
        await replaceGame { try await self.service.enter(puzzle: puzzle) }
    }

    private func replaceGame(_ make: @escaping () async throws -> SudokuGame) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            let new = try await make()
            setGame(new, running: true)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func abandon() async {
        do {
            try await service.abandon()
            setGame(nil, running: false)
            catalog = try await service.catalog()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func setGame(_ new: SudokuGame?, running: Bool) {
        game = new
        selected = nil
        notesMode = false
        blast = nil
        clearHint()
        clockBase = new?.elapsed ?? 0
        runningSince = running && new?.solved == false ? Date() : nil
    }

    // MARK: Clock

    func elapsed(at now: Date = Date()) -> Double {
        clockBase + (runningSince.map { now.timeIntervalSince($0) } ?? 0)
    }

    /// Starts the clock when the game comes on screen.
    func resumeClock() {
        guard let game, !game.solved, runningSince == nil else { return }
        runningSince = Date()
    }

    /// Stops the clock (the game left the screen) and saves the time.
    func pauseClock() async {
        guard runningSince != nil else { return }
        clockBase = elapsed()
        runningSince = nil
        _ = try? await service.move(.saveTime, elapsed: clockBase)
    }

    // MARK: Play

    func select(_ cell: Int) {
        selected = selected == cell ? nil : cell
    }

    /// A digit from the pad: into the selected cell, as an answer or a note.
    func digit(_ d: Int) async {
        guard let cell = selected, let game, !game.cells[cell].given else { return }
        await apply(notesMode ? .note(cell: cell, digit: d) : .place(cell: cell, digit: d))
    }

    func erase() async {
        guard let cell = selected, let game, !game.cells[cell].given else { return }
        await apply(.erase(cell: cell))
    }

    func undo() async { await apply(.undo) }
    func restart() async { await apply(.restart) }
    func autoNotes() async { await apply(.autoNotes) }

    func apply(_ move: SudokuMove) async {
        guard let game, !game.solved else { return }
        do {
            let next = try await service.move(move, elapsed: elapsed())
            self.game = next
            clearHint()
            // The engine won't take a note that clashes.
            if case let .note(cell, digit) = move, game.cells[cell].value == 0,
               !game.cells[cell].notes.contains(digit), !next.cells[cell].notes.contains(digit) {
                blast = NoteBlast(cell: cell, digit: digit)
            }
            if next.solved {
                clockBase = next.elapsed
                runningSince = nil
                selected = nil
                catalog = try? await service.catalog()
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: Hints

    /// The hint button: a new hint, or if one is showing, a little more of it.
    /// Once it's all showing, nothing: until a move, a new one would say the
    /// same and count as another hint.
    func askHint() async {
        if let hint {
            if hintLevel < hint.levels { hintLevel += 1 }
            return
        }
        guard game?.solved == false else { return }
        do {
            let result = try await service.hint(elapsed: elapsed())
            game = result.game
            hint = result.hint
            hintLevel = 1
        } catch {
            self.error = error.localizedDescription
        }
    }

    func revealMore() {
        guard let hint, hintLevel < hint.levels else { return }
        hintLevel += 1
    }

    func clearHint() {
        hint = nil
        hintLevel = 0
    }

    /// Cells the hint points at, once it's been asked where.
    var hintCells: Set<Int> {
        guard let hint, hintLevel >= 2 else { return [] }
        return Set(hint.cells)
    }

    /// The digit in the selected cell, which the board highlights everywhere.
    var focusDigit: Int? {
        guard let cell = selected, let value = game?.cells[cell].value, value != 0 else { return nil }
        return value
    }
}
