import XCTest
@testable import FutzKit

@MainActor
final class HexesStoreTests: XCTestCase {
    private func store(_ fake: FakeHexesService = FakeHexesService()) async -> (HexesStore, FakeHexesService) {
        let store = HexesStore(service: fake)
        await store.load()
        return (store, fake)
    }

    func testLoadPicksUpTheBoardInProgress() async {
        let (store, _) = await store()
        XCTAssertEqual(store.inProgress?.id, "hex1")
        XCTAssertNil(store.selected)
    }

    func testTapPicksUpThenMovesOntoAnEmptyCell() async {
        let (store, fake) = await store()
        await store.tap(3)
        XCTAssertEqual(store.selected, 3)
        await store.tap(4)
        XCTAssertNil(store.selected)
        XCTAssertEqual(fake.moves.map(\.0), [3])
        XCTAssertEqual(store.game?.stacks[4], [1], "and 3's neighbours have no b on top")
        XCTAssertEqual(store.lastMove?.move.from, 3)
        XCTAssertEqual(store.lastMove?.before[3], [1], "the board before, for the animation")
        XCTAssertEqual(store.game?.moves, 1)
    }

    func testTappingTheSameStackPutsItDown() async {
        let (store, fake) = await store()
        await store.tap(1)
        await store.tap(1)
        XCTAssertNil(store.selected)
        XCTAssertTrue(fake.moves.isEmpty)
    }

    func testTappingAnotherStackPicksThatUpInstead() async {
        let (store, fake) = await store()
        await store.tap(1)
        await store.tap(2)
        XCTAssertEqual(store.selected, 2)
        XCTAssertTrue(fake.moves.isEmpty, "a stack can't go onto a stack")
    }

    func testAnEmptyCellCantBePickedUp() async {
        let (store, _) = await store()
        await store.tap(0)
        XCTAssertNil(store.selected)
        XCTAssertEqual(store.refused?.cell, 0)
    }

    func testTenOfAColourFlyAwayAndEmptyTheBoard() async {
        let (store, _) = await store()
        await store.tap(1)
        await store.tap(0)  // 1's five a's to the centre; 2's five pile on: ten
        XCTAssertEqual(store.lastMove?.move.gathered, [HexesGather(from: 2, count: 5)])
        XCTAssertEqual(store.lastMove?.move.cleared, 10)
        XCTAssertEqual(store.game?.score, 10)
        XCTAssertEqual(store.game?.stacks[2], [1])
        await store.tap(2)
        await store.tap(0)  // the two b's: not ten
        XCTAssertEqual(store.game?.stacks[0], [1, 1])
        XCTAssertEqual(store.game?.cleared, false)
        XCTAssertNotNil(store.inProgress)
    }

    func testUndoRestartAndFinish() async {
        let (store, _) = await store()
        await store.tap(3)
        await store.tap(4)
        await store.undo()
        XCTAssertEqual(store.game?.stacks[3], [1])
        XCTAssertNil(store.lastMove)
        await store.tap(3)
        await store.tap(4)
        await store.restart()
        XCTAssertEqual(store.game?.moves, 0)
        await store.finish()
        XCTAssertEqual(store.game?.over, true)
        XCTAssertNil(store.inProgress)
        await store.tap(1)
        XCTAssertNil(store.selected, "nothing to pick up once it's over")
    }

    func testABadLevelReportsAnError() async {
        let (store, _) = await store()
        let ok = await store.start(level: "nope")
        XCTAssertFalse(ok)
        XCTAssertNotNil(store.error)
    }
}
