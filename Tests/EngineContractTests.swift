import XCTest
@testable import FutzKit

/// The typed service against the real Rust engine: every call decodes, so the
/// Swift models and the engine's JSON agree.
final class EngineContractTests: XCTestCase {
    private var dir: URL!
    private var service: EngineSudokuService!
    private let dictionary = Bundle(for: EngineContractTests.self).url(forResource: "dict", withExtension: "db")

    override func setUp() {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("futz-contract-\(UUID().uuidString)")
        service = EngineSudokuService(engine: Engine(dataDir: dir))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    func testCatalogListsEveryRule() async throws {
        let catalog = try await service.catalog()
        XCTAssertFalse(catalog.inProgress)
        XCTAssertEqual(catalog.tiers.flatMap(\.rules).count, 19)
        XCTAssertEqual(catalog.tiers.first?.rules.first?.technique.name, "Full House")
        XCTAssertTrue(catalog.tiers.flatMap(\.rules).allSatisfy { $0.available > 0 }, "every rule has puzzles")
        let current = try await service.current()
        XCTAssertNil(current)
    }

    func testEveryRuleHasAnExample() async throws {
        let catalog = try await service.catalog()
        for rule in catalog.tiers.flatMap(\.rules) {
            let example = try await service.example(rule: rule.id)
            XCTAssertEqual(example.technique.id, rule.id)
            XCTAssertEqual(example.cells.count, 81)
            XCTAssertFalse(example.step.placements.isEmpty && example.step.eliminations.isEmpty, rule.id)
            XCTAssertFalse(example.caption.isEmpty)
        }
    }

    func testPlayingAndHinting() async throws {
        let game = try await service.newGame(rule: "pointing")
        XCTAssertEqual(game.technique?.id, "pointing")
        XCTAssertEqual(game.cells.count, 81)
        let cell = try XCTUnwrap(game.cells.firstIndex { $0.value == 0 })

        let free = try await service.move(.autoNotes, elapsed: 4).cells[cell].notes
        _ = try await service.move(.undo, elapsed: 4)
        let digit = try XCTUnwrap(free.first)
        let clash = try XCTUnwrap((1...9).first { !free.contains($0) })

        var after = try await service.move(.note(cell: cell, digit: clash), elapsed: 5)
        XCTAssertEqual(after.cells[cell].notes, [], "a note that clashes doesn't go in")
        XCTAssertFalse(after.canUndo)
        after = try await service.move(.note(cell: cell, digit: digit), elapsed: 5)
        XCTAssertEqual(after.cells[cell].notes, [digit])
        XCTAssertTrue(after.canUndo)
        after = try await service.move(.undo, elapsed: 6)
        XCTAssertEqual(after.cells[cell].notes, [])
        after = try await service.move(.autoNotes, elapsed: 7)
        XCTAssertFalse(after.cells[cell].notes.isEmpty)

        let result = try await service.hint(elapsed: 8)
        XCTAssertEqual(result.hint.kind, "technique")
        XCTAssertNotNil(result.hint.technique)
        XCTAssertEqual(result.game.hints, 1)
        XCTAssertEqual(result.game.elapsed, 8)

        let current = try await service.current()
        XCTAssertEqual(current?.id, game.id)
        try await service.abandon()
        let none = try await service.current()
        XCTAssertNil(none)
    }

    func testGradingATypedInPuzzle() async throws {
        let easy = "003020600900305001001806400008102900700000008006708200002609500800203009005010300"
        let grade = try await service.grade(puzzle: easy)
        XCTAssertTrue(grade.solvedByRules)
        XCTAssertEqual(grade.clues, 32)
        XCTAssertFalse(grade.uses.isEmpty)
        do {
            _ = try await service.grade(puzzle: "123")
            XCTFail("a short puzzle should be refused")
        } catch let error as EngineError {
            XCTAssertTrue(error.message.contains("81"))
        }
        let game = try await service.enter(puzzle: easy)
        XCTAssertEqual(game.source, "entered")
    }

    /// Two phones in a match, each its own engine: the same seed deals the
    /// same puzzle, and a word one finds is the other's no longer.
    func testAnAnagramMatchBetweenTwoEngines() async throws {
        func phone(_ name: String) -> EngineAnagramService {
            EngineAnagramService(engine: Engine(dataDir: dir.appendingPathComponent(name)), dictionary: dictionary)
        }
        let (host, guest, peek) = (phone("host"), phone("guest"), phone("peek"))
        let grid = GridLimits(cols: 11, rows: 8)
        let mine = try await host.newGame(length: 6, grid: grid, seed: 1234)
        let theirs = try await guest.newGame(length: 6, grid: grid, seed: 1234)
        XCTAssertEqual(mine.letters, theirs.letters)
        XCTAssertEqual(mine.grid, theirs.grid)
        XCTAssertTrue(mine.versus)

        // A third phone with the same seed gives up, to see the words.
        _ = try await peek.newGame(length: 6, grid: grid, seed: 1234)
        let revealed = try await peek.giveUp()
        let word = try XCTUnwrap(revealed.grid.entries.first?.word)

        let found = try await host.guess(word)
        XCTAssertEqual(found.result, .found)
        XCTAssertEqual(found.game.score, word.count)
        let heard = try await guest.opponentFound(word, winsTies: false)
        XCTAssertEqual(heard.opponentScore, word.count)
        XCTAssertEqual(heard.score, 0)
        XCTAssertEqual(heard.grid.entries.first { $0.word == word }?.taken, true)
        let late = try await guest.guess(word)
        XCTAssertEqual(late.result, .taken)
        let ended = try await guest.giveUp()
        XCTAssertEqual(ended.score, 0, "ending a match costs nothing")
    }

    func testAnAnagramPuzzle() async throws {
        let anagrams = EngineAnagramService(engine: Engine(dataDir: dir), dictionary: dictionary)
        let catalog = try await anagrams.catalog()
        XCTAssertEqual(catalog.lengths.map(\.length), Array(4...10))
        XCTAssertGreaterThan(catalog.dictionarySize, 280_000)

        let game = try await anagrams.newGame(length: 6, grid: GridLimits(cols: 10, rows: 6))
        XCTAssertEqual(game.letters.count, 6)
        XCTAssertEqual(game.words.count, game.total)
        XCTAssertLessThanOrEqual(game.grid.cols, 10)
        XCTAssertLessThanOrEqual(game.grid.rows, 6)
        XCTAssertEqual(game.grid.entries.count, game.gridTotal)
        XCTAssertEqual(game.grid.entries.first?.length, 6, "the longest word first")
        XCTAssertEqual(game.words.filter(\.inGrid).count, game.gridTotal)
        XCTAssertTrue(game.words.allSatisfy { $0.word == nil })
        let current = try await anagrams.current()
        XCTAssertEqual(current?.id, game.id)

        let first = try XCTUnwrap(game.grid.entries.first)
        let shown = try await anagrams.showLetter(row: first.row, col: first.col)
        XCTAssertEqual(shown.score, -game.grid.cost(row: first.row, col: first.col))
        XCTAssertGreaterThanOrEqual(game.grid.cost(row: first.row, col: first.col), 6, "at least the longest word")
        XCTAssertEqual(shown.grid.shown.map(\.letter).count, 1)
        let next = try await anagrams.showLetter(row: first.row, col: first.col + 1)
        XCTAssertEqual(next.score, shown.score - shown.grid.cost(row: first.row, col: first.col + 1), "only blank squares are charged")

        let miss = try await anagrams.guess("qqq")
        XCTAssertEqual(miss.result, .notTheLetters)
        let none = try? await anagrams.next(grid: .phone)
        XCTAssertNil(none, "not till the crossword's complete")
        let over = try await anagrams.giveUp()
        XCTAssertTrue(over.finished)
        XCTAssertFalse(over.completed)
        XCTAssertEqual(over.score, next.score - over.blanks)
        XCTAssertNotNil(over.sourceWord)
        XCTAssertTrue(over.words.allSatisfy { $0.word != nil })

        let own = try await anagrams.enter(letters: "cat", grid: .phone)
        XCTAssertEqual(own.source, "entered")
        let hit = try await anagrams.guess("act")
        XCTAssertEqual(hit.result, .found)
        XCTAssertEqual(hit.game.words.first { $0.found }?.word, "act")
        XCTAssertEqual(hit.game.score, 3, "act and cat cross, so act's in the grid")
    }

    func testAMadLabRack() async throws {
        let lab = EngineLabService(engine: Engine(dataDir: dir))
        let catalog = try await lab.catalog()
        XCTAssertEqual(catalog.levels.map(\.level.colours), [4, 6, 8, 10, 12, 14])
        XCTAssertFalse(catalog.inProgress)

        let game = try await lab.newGame(level: "apprentice")
        XCTAssertEqual(game.flasks.count, 6)
        XCTAssertEqual(game.capacity, 4)
        let current = try await lab.current()
        XCTAssertEqual(current?.id, game.id)

        var last = game
        for _ in 0..<200 where !last.solved {
            let hint = try await lab.hint()
            XCTAssertEqual(hint.hint.kind, "pour")
            let out = try await lab.pour(from: try XCTUnwrap(hint.hint.from), to: try XCTUnwrap(hint.hint.to))
            XCTAssertGreaterThan(out.poured, 0)
            last = out.game
        }
        XCTAssertTrue(last.solved)
        XCTAssertTrue(last.complete.enumerated().allSatisfy { $1 || last.flasks[$0].isEmpty })
        let after = try await lab.catalog()
        XCTAssertEqual(after.levels.first?.solved, 1)
        XCTAssertEqual(after.levels.first?.bestMoves, last.moves)

        _ = try await lab.newGame(level: "chemist")
        let undone = try await lab.undo()
        XCTAssertEqual(undone.moves, 0)
        try await lab.abandon()
        let none = try await lab.current()
        XCTAssertNil(none)
    }

    func testAGameOfBlocks() async throws {
        let blocks = EngineBlocksService(engine: Engine(dataDir: dir))
        let catalog = try await blocks.catalog()
        XCTAssertEqual(catalog.played, 0)
        XCTAssertNil(catalog.best)

        var game = try await blocks.newGame()
        XCTAssertEqual(game.size, 8)
        XCTAssertEqual(game.hand.compactMap { $0 }.count, 3)
        XCTAssertTrue(game.board.allSatisfy { $0 == nil })

        let piece = try XCTUnwrap(game.hand[0])
        let miss = try await blocks.place(slot: 0, row: 7, col: 7)
        XCTAssertFalse(miss.placement.placed, "every piece is wider or taller than the corner cell")
        let hit = try await blocks.place(slot: 0, row: 0, col: 0)
        XCTAssertTrue(hit.placement.placed)
        XCTAssertEqual(hit.placement.bonus, 0, "the board isn't empty")
        XCTAssertEqual(hit.game.boardClears, 0)
        game = hit.game
        XCTAssertEqual(game.score, piece.shape.cells.count, "a point a block")
        XCTAssertNil(game.hand[0])
        for cell in piece.shape.cells {
            XCTAssertEqual(game.block(cell[0], cell[1]), piece.shape.kind)
        }
        let current = try await blocks.current()
        XCTAssertEqual(current?.id, game.id)
    }

    func testAGameOfBusStop() async throws {
        let bus = EngineBusService(engine: Engine(dataDir: dir))
        let none = try await bus.current()
        XCTAssertNil(none)
        var game = try await bus.newGame(start: "village")
        XCTAssertEqual(game.level, 5)
        XCTAssertEqual(game.start.name, "Village Run")
        XCTAssertEqual(game.queues.count, 2)
        XCTAssertEqual(game.stops.count, 3)
        XCTAssertEqual(game.queues.map(\.people.count).reduce(0, +), game.lanes.joined().count * game.seats)

        let front = try XCTUnwrap(game.lanes.compactMap(\.first).first)
        let sent = try await bus.send(bus: front.id)
        XCTAssertTrue(sent.game.canUndo)
        let undone = try await bus.undo()
        XCTAssertEqual(undone, game)

        // Played to the end, the scene the steps make is always the engine's.
        while !game.over {
            var scene = BusScene(game)
            let head = try XCTUnwrap(game.lanes.compactMap(\.first).first)
            let out = try await bus.send(bus: head.id)
            XCTAssertEqual(out.steps.first?.kind, .sent)
            out.steps.forEach { scene.apply($0) }
            if out.cleared {
                XCTAssertEqual(scene.busesLeft, 0)
                XCTAssertEqual(out.game.level, game.level + 1)
            } else {
                let after = BusScene(out.game)
                XCTAssertEqual(scene.buses.filter { $0.place != .gone }, after.buses)
                XCTAssertEqual((0..<2).map(scene.waiting), (0..<2).map(after.waiting))
            }
            XCTAssertEqual(scene.carried, out.game.carried)
            game = out.game
        }
        let catalog = try await bus.catalog()
        XCTAssertEqual(catalog.starts.map(\.start.level), [1, 5, 9, 13, 17])
        XCTAssertEqual(catalog.starts.map(\.played), [0, 1, 0, 0, 0])
        XCTAssertEqual(catalog.starts[1].best, game.level)
        XCTAssertFalse(catalog.inProgress)
    }

    func testACubeOfArrows() async throws {
        let arrows = EngineArrowsService(engine: Engine(dataDir: dir))
        let none = try await arrows.current()
        XCTAssertNil(none)
        let dealt = try await arrows.newGame(level: "doodler")
        XCTAssertEqual(dealt.arrows.count, dealt.total)
        XCTAssertTrue((0..<6).allSatisfy { dealt.left(on: $0) > 0 })
        // The app joins the faces where the engine does.
        let view = CubeView3D(turn: CubeFace.all[0].facing, size: CGSize(width: 390, height: 500), squares: dealt.level.size)
        var bends = 0
        for arrow in dealt.arrows {
            for (a, b) in zip(arrow.cells, arrow.cells.dropFirst()) where a[0] != b[0] {
                let (from, to) = (CubeFace.all[a[0]], CubeFace.all[b[0]])
                let out = from.way(to: to), back = to.way(to: from)
                let edge = view.project(CGPoint(x: Double(a[2]) + 0.5 + out.width / 2, y: Double(a[1]) + 0.5 + out.height / 2), on: a[0])
                let same = view.project(CGPoint(x: Double(b[2]) + 0.5 + back.width / 2, y: Double(b[1]) + 0.5 + back.height / 2), on: b[0])
                XCTAssertEqual(edge.x, same.x, accuracy: 1e-6)
                XCTAssertEqual(edge.y, same.y, accuracy: 1e-6)
                bends += 1
            }
        }
        XCTAssertGreaterThan(bends, 0)

        var game = dealt
        while !game.solved {
            for arrow in game.arrows {
                let out = try await arrows.tap(arrow: arrow.id, elapsed: 9)
                XCTAssertEqual(out.slide.arrow, arrow.id)
                XCTAssertEqual(out.game.arrows.contains(arrow), out.slide.hit != nil)
                XCTAssertEqual(out.game.taps, game.taps + 1)
                game = out.game
            }
        }
        let catalog = try await arrows.catalog()
        XCTAssertEqual(catalog.levels.count, 5)
        XCTAssertEqual(catalog.levels[0].cleared, 1)
        XCTAssertEqual(catalog.levels[0].fewestMisses, game.misses)
        XCTAssertEqual(game.elapsed, 9)
        XCTAssertEqual(catalog.levels[0].bestSeconds, 9)

        let next = try await arrows.newGame(level: "architect")
        let saved = try await arrows.saveTime(elapsed: 2)
        XCTAssertEqual(saved.elapsed, 2)
        _ = try await arrows.tap(arrow: next.arrows[0].id, elapsed: 3)
        let again = try await arrows.restart()
        XCTAssertEqual(again, next)
    }

    func testABoardOfHexes() async throws {
        let hexes = EngineHexesService(engine: Engine(dataDir: dir))
        let catalog = try await hexes.catalog()
        XCTAssertEqual(catalog.levels.map(\.level.colours), [4, 6, 8, 10, 10])
        XCTAssertFalse(catalog.inProgress)

        let game = try await hexes.newGame(level: "novice")
        XCTAssertEqual(game.cells.count, 19)
        // 40 are dealt, but now and then ten match and fly off as the board settles.
        XCTAssertTrue([20, 30, 40].contains(game.total), "\(game.total)")
        XCTAssertEqual(game.clearAt, 10)
        XCTAssertEqual(game.neighbours(of: 9).count, 6, "the centre")
        let current = try await hexes.current()
        XCTAssertEqual(current?.id, game.id)

        let from = try XCTUnwrap(game.stacks.indices.first { !game.stacks[$0].isEmpty })
        let to = try XCTUnwrap(game.stacks.indices.first { game.stacks[$0].isEmpty })
        let out = try await hexes.move(from: from, to: to)
        let move = try XCTUnwrap(out.move)
        XCTAssertEqual(move.moved, game.top(from)?.run)
        XCTAssertEqual(move.points, out.game.score)
        XCTAssertEqual(out.game.moves, 1)
        let undone = try await hexes.undo()
        XCTAssertEqual(undone.stacks, game.stacks)
        XCTAssertEqual(undone.moves, 2, "the undo counts too")
        let refused = try await hexes.move(from: to, to: from)
        XCTAssertNil(refused.move)

        let over = try await hexes.finish()
        XCTAssertTrue(over.over)
        let after = try await hexes.catalog()
        XCTAssertEqual(after.levels.first?.played, 1)
        XCTAssertEqual(after.levels.first?.best, 0)
        let none = try await hexes.current()
        XCTAssertNil(none)
    }
}
