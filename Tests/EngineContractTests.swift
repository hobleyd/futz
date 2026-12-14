import XCTest
@testable import Futz

/// The typed service against the real Rust engine: every call decodes, so the
/// Swift models and the engine's JSON agree.
final class EngineContractTests: XCTestCase {
    private var dir: URL!
    private var service: EngineSudokuService!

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

        var after = try await service.move(.note(cell: cell, digit: 9), elapsed: 5)
        XCTAssertEqual(after.cells[cell].notes, [9])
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
}
