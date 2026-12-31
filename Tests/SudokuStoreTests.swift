import XCTest
@testable import FutzKit

@MainActor
final class SudokuStoreTests: XCTestCase {
    private func store(_ fake: FakeSudokuService = FakeSudokuService()) async -> (SudokuStore, FakeSudokuService) {
        let store = SudokuStore(service: fake)
        await store.load()
        return (store, fake)
    }

    func testLoadPicksUpTheGameInProgress() async {
        let (store, _) = await store()
        XCTAssertEqual(store.game?.id, "g1")
        XCTAssertNotNil(store.inProgress)
        XCTAssertNotNil(store.catalog)
    }

    func testDigitsGoInAsAnswersOrNotes() async {
        let (store, fake) = await store()
        await store.digit(3)
        XCTAssertTrue(fake.moves.isEmpty, "nothing selected")
        store.select(10)
        await store.digit(3)
        store.notesMode = true
        await store.digit(4)
        XCTAssertEqual(fake.moves.map(\.0), [.place(cell: 10, digit: 3), .note(cell: 10, digit: 4)])
    }

    func testANoteTheEngineRefusesBlowsUp() async {
        let (store, fake) = await store()
        store.select(10)
        store.notesMode = true
        fake.afterMove = { _ in .sample(note: 3) }
        await store.digit(3)
        XCTAssertNil(store.blast, "it went in")
        fake.afterMove = { _ in .sample() }
        await store.digit(3)
        XCTAssertNil(store.blast, "it was taken out")
        await store.digit(5)
        XCTAssertEqual(store.blast?.cell, 10)
        XCTAssertEqual(store.blast?.digit, 5)
        let first = store.blast
        await store.digit(5)
        XCTAssertNotEqual(store.blast, first, "again, another explosion")
    }

    func testGivenCellsAreLeftAlone() async {
        let (store, fake) = await store()
        store.select(0)
        await store.digit(1)
        await store.erase()
        XCTAssertTrue(fake.moves.isEmpty)
    }

    func testRestartIsOfferedOnceThereIsSomethingToClear() async {
        XCTAssertFalse(SudokuGame.sample().canRestart, "only givens")
        let game = SudokuGame.sample(note: 3)
        XCTAssertTrue(game.canRestart)
        let (store, fake) = await store(FakeSudokuService(game: game))
        await store.restart()
        XCTAssertEqual(fake.moves.map(\.0), [.restart])
    }

    func testSelectingTheSameCellAgainDeselects() async {
        let (store, _) = await store()
        store.select(4)
        store.select(4)
        XCTAssertNil(store.selected)
    }

    func testHintRevealsALevelAtATime() async {
        let (store, fake) = await store()
        await store.askHint()
        XCTAssertEqual(store.hintLevel, 1)
        XCTAssertTrue(store.hintCells.isEmpty, "where isn't shown until asked")
        await store.askHint()
        XCTAssertEqual(store.hintLevel, 2)
        XCTAssertEqual(store.hintCells, [9, 36])
        await store.askHint()
        XCTAssertEqual(store.hintLevel, 3)
        XCTAssertEqual(fake.hintCalls, 1, "revealing more doesn't ask the engine")
        await store.askHint()
        XCTAssertEqual(fake.hintCalls, 1, "past the last level, nothing more (it would be the same hint)")
        XCTAssertEqual(store.hintLevel, 3)
        store.clearHint()
        await store.askHint()
        XCTAssertEqual(fake.hintCalls, 2, "closed, the next is fresh")
        XCTAssertEqual(store.hintLevel, 1)
    }

    func testAHintWithoutDigitsStopsAtWhere() async {
        let (store, _) = await store(FakeSudokuService(hint: .sample(digits: nil)))
        await store.askHint()
        store.revealMore()
        store.revealMore()
        XCTAssertEqual(store.hintLevel, 2)
    }

    func testAMoveClearsTheHint() async {
        let (store, _) = await store()
        await store.askHint()
        store.select(10)
        await store.digit(2)
        XCTAssertNil(store.hint)
        XCTAssertTrue(store.hintCells.isEmpty)
    }

    func testSolvingStopsTheClock() async {
        let fake = FakeSudokuService()
        fake.afterMove = { _ in .sample(solved: true, elapsed: 95) }
        let (store, _) = await store(fake)
        store.resumeClock()
        store.select(10)
        await store.digit(2)
        XCTAssertTrue(store.game?.solved == true)
        XCTAssertNil(store.inProgress)
        let later = Date().addingTimeInterval(60)
        XCTAssertEqual(store.elapsed(at: later), 95)
    }

    func testClockCountsOnlyWhileRunning() async {
        let (store, fake) = await store(FakeSudokuService(game: .sample(elapsed: 30)))
        XCTAssertEqual(store.elapsed(at: Date().addingTimeInterval(100)), 30, "not running until on screen")
        store.resumeClock()
        XCTAssertGreaterThan(store.elapsed(at: Date().addingTimeInterval(10)), 39)
        await store.pauseClock()
        XCTAssertEqual(fake.moves.last?.0, .saveTime)
    }

    func testFailuresSurfaceAsAnError() async {
        let fake = FakeSudokuService()
        let (store, _) = await store(fake)
        fake.failNext = "No puzzles needing Jellyfish yet."
        let started = await store.start(rule: "jellyfish")
        XCTAssertFalse(started)
        XCTAssertEqual(store.error, "No puzzles needing Jellyfish yet.")
    }
}
