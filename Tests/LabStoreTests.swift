import XCTest
@testable import FutzKit

@MainActor
final class LabStoreTests: XCTestCase {
    private func store(_ fake: FakeLabService = FakeLabService()) async -> (LabStore, FakeLabService) {
        let store = LabStore(service: fake)
        await store.load()
        return (store, fake)
    }

    func testLoadPicksUpTheRackInProgress() async {
        let (store, _) = await store()
        XCTAssertEqual(store.inProgress?.id, "lab1")
        XCTAssertNil(store.selected)
    }

    func testTapPicksUpThenPours() async {
        let (store, fake) = await store()
        await store.tap(0)
        XCTAssertEqual(store.selected, 0)
        await store.tap(2)
        XCTAssertNil(store.selected)
        XCTAssertEqual(fake.pours.map(\.0), [0])
        XCTAssertEqual(store.game?.flasks[2], [1])
        XCTAssertEqual(store.lastPour?.from, 0)
        XCTAssertEqual(store.lastPour?.to, 2)
        XCTAssertEqual(store.lastPour?.reagent, 1, "the reagent that was on top")
        XCTAssertEqual(store.game?.moves, 1)
    }

    func testTappingTheSameFlaskPutsItDown() async {
        let (store, fake) = await store()
        await store.tap(1)
        await store.tap(1)
        XCTAssertNil(store.selected)
        XCTAssertTrue(fake.pours.isEmpty)
    }

    func testAnEmptyFlaskCantBePickedUp() async {
        let (store, _) = await store()
        await store.tap(3)
        XCTAssertNil(store.selected)
        XCTAssertEqual(store.refused?.flask, 3)
    }

    func testARefusedPourPicksUpTheOtherFlask() async {
        let (store, _) = await store()
        await store.tap(0)
        await store.tap(1)  // b onto a: no
        XCTAssertEqual(store.refused?.flask, 1)
        XCTAssertEqual(store.selected, 1, "the flask tapped is picked up instead")
        XCTAssertNil(store.lastPour)
    }

    func testUndoAndRestart() async {
        let (store, _) = await store()
        await store.tap(0)
        await store.tap(2)
        await store.undo()
        XCTAssertEqual(store.game?.flasks[2], [])
        XCTAssertNil(store.lastPour)
        await store.tap(0)
        await store.tap(2)
        await store.tap(1)
        await store.tap(3)
        await store.restart()
        XCTAssertEqual(store.game?.moves, 0)
    }

    func testAHintCountsAndGoesOnAPour() async {
        let (store, _) = await store()
        await store.askHint()
        XCTAssertEqual(store.hint?.kind, "pour")
        XCTAssertEqual(store.game?.hints, 1)
        await store.tap(0)
        await store.tap(2)
        XCTAssertNil(store.hint, "a pour clears the hint")
    }

    func testSolvingTheRack() async {
        // a b a b / b a b a / – / –: eight pours sort it.
        let (store, _) = await store()
        for (from, to) in [(0, 2), (1, 3), (0, 3), (1, 2), (0, 2), (1, 3), (0, 3), (1, 2)] {
            await store.tap(from)
            await store.tap(to)
            if store.game?.solved == true { break }
        }
        XCTAssertEqual(store.game?.solved, true)
        XCTAssertNil(store.inProgress)
        await store.tap(2)
        XCTAssertNil(store.selected, "nothing to pick up once it's solved")
    }

    func testABadLevelReportsAnError() async {
        let (store, _) = await store()
        let ok = await store.start(level: "nope")
        XCTAssertFalse(ok)
        XCTAssertNotNil(store.error)
    }
}
