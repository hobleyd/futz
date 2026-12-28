import XCTest
@testable import FutzKit

@MainActor
final class BusStoreTests: XCTestCase {
    private func store(_ results: [BusSendResult] = [], pace: Double = 0, lanes: Int = 1) async -> (BusStore, FakeBusService) {
        let fake = FakeBusService(results, lanes: lanes)
        let store = BusStore(service: fake, pace: pace)
        await store.load()
        return (store, fake)
    }

    private let clears = BusSendResult(steps: FakeBusService.steps, cleared: true, game: FakeBusService.game(level: 2))

    func testLoadPicksUpTheGameInProgress() async {
        let (store, _) = await store()
        XCTAssertEqual(store.inProgress?.id, "bus1")
        XCTAssertEqual(store.scene?.busesLeft, 1)
        XCTAssertEqual(store.best, 1)
    }

    func testTheSceneFollowsTheSteps() {
        var scene = BusScene(FakeBusService.game())
        scene.apply(FakeBusService.steps[0])
        XCTAssertEqual(scene.buses[0].place, .stop(0))
        scene.apply(FakeBusService.steps[1])
        XCTAssertEqual(scene.waiting(0), [0])
        XCTAssertEqual(scene.waiting(1), [0, 0])
        XCTAssertEqual(scene.buses[0].aboard, 1)
        FakeBusService.steps[2...].forEach { scene.apply($0) }
        XCTAssertEqual(scene.busesLeft, 0)
        XCTAssertTrue(scene.people.isEmpty)
        XCTAssertEqual(scene.carried, 4)
    }

    func testClearingALevelGoesOnToTheNext() async {
        let (store, fake) = await store([clears])
        await store.send(0)
        await store.settled()
        XCTAssertEqual(fake.sent, [0])
        XCTAssertEqual(store.scene, BusScene(FakeBusService.game(level: 2)))
        XCTAssertNil(store.cleared)
        XCTAssertFalse(store.ended)
    }

    func testATapWhileTheLastLevelIsStillOnScreenDoesNothing() async {
        let (store, fake) = await store([clears], pace: 1)
        await store.send(0)
        XCTAssertEqual(store.scene?.level, 1, "still playing out")
        await store.send(0)
        XCTAssertEqual(fake.sent, [0])
    }

    /// Two buses in the depot, both red; the second's sent while the first loads.
    private func twoBuses(secondTo stop: Int) -> [BusSendResult] {
        let game = FakeBusService.game(lanes: [[BusVehicle(id: 0, colour: 0, aboard: 0)], [BusVehicle(id: 1, colour: 0, aboard: 0)]])
        return [BusSendResult(steps: FakeBusService.steps, cleared: false, game: game),
                BusSendResult(steps: [BusStep(kind: .sent, bus: 1, stop: stop)], cleared: false, game: game)]
    }

    func testASecondBusSetsOffWhileTheFirstIsStillLoading() async {
        let (store, _) = await store(twoBuses(secondTo: 1), pace: 1, lanes: 2)
        await store.send(0)
        await store.send(1)
        XCTAssertEqual(store.scene?.buses.map(\.place), [.stop(0), .stop(1)])
        XCTAssertEqual(store.scene?.carried, 0, "nobody's boarded yet")
        await store.settled()
        XCTAssertEqual(store.scene?.buses.map(\.place), [.gone, .stop(1)])
    }

    func testABusSentToAStopStillBusyOnScreenWaitsForIt() async {
        let (store, _) = await store(twoBuses(secondTo: 0), pace: 1, lanes: 2)
        await store.send(0)
        await store.send(1)
        XCTAssertEqual(store.scene?.buses.map(\.place), [.stop(0), .waiting(stop: 0, lane: 1)])
        await store.settled()
        XCTAssertEqual(store.scene?.buses.map(\.place), [.gone, .stop(0)])
    }

    func testABusThatCantGoIsRefused() async {
        let (store, _) = await store()
        let before = store.scene
        await store.send(7)
        XCTAssertEqual(store.refused?.bus, 7)
        XCTAssertEqual(store.scene, before)
    }

    func testGameOverIsShownOnceTheSceneHasCaughtUp() async {
        let over = BusSendResult(steps: [FakeBusService.steps[0]], cleared: false, game: FakeBusService.game(level: 1, over: true))
        let (store, fake) = await store([over])
        await store.send(0)
        await store.settled()
        XCTAssertTrue(store.ended)
        XCTAssertFalse(store.newBest, "level 1 was reached before")
        XCTAssertNil(store.inProgress)
        await store.send(0)
        XCTAssertEqual(fake.sent, [0], "nothing more can be sent")
    }

    func testStartingAgainDropsWhatWasPlaying() async {
        let (store, _) = await store([clears], pace: 1)
        await store.send(0)
        await store.start("learner")
        try? await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(store.scene, BusScene(FakeBusService.game(id: "bus2")))
    }

    func testUndoDropsWhatTheBusWasDoing() async {
        let sent = BusSendResult(steps: FakeBusService.steps, cleared: false, game: FakeBusService.game(canUndo: true, lanes: [[]]))
        let (store, fake) = await store([sent], pace: 1)
        let before = store.scene
        await store.undo()
        XCTAssertEqual(fake.undone, 0, "nothing to take back")
        await store.send(0)
        XCTAssertNotEqual(store.scene, before)
        await store.undo()
        XCTAssertEqual(fake.undone, 1)
        XCTAssertEqual(store.undos, 1)
        XCTAssertEqual(store.scene, before)
        try? await Task.sleep(for: .milliseconds(1400))
        XCTAssertEqual(store.scene, before, "nobody boards a bus that's been taken back")
    }

    func testAGameStartsWhereAsked() async {
        let (store, fake) = await store()
        let ok = await store.start("rush_hour")
        XCTAssertTrue(ok)
        XCTAssertEqual(fake.started, ["rush_hour"])
    }

    func testAFailedStartReportsAnError() async {
        let (store, fake) = await store()
        fake.fail = true
        let ok = await store.start("learner")
        XCTAssertFalse(ok)
        XCTAssertNotNil(store.error)
    }
}
