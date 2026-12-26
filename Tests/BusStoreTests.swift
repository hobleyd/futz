import XCTest
@testable import Futz

@MainActor
final class BusStoreTests: XCTestCase {
    private func store(_ results: [BusSendResult] = [], pace: Double = 0) async -> (BusStore, FakeBusService) {
        let fake = FakeBusService(results)
        let store = BusStore(service: fake, pace: pace)
        await store.load()
        return (store, fake)
    }

    private let clears = BusSendResult(steps: FakeBusService.steps, cleared: true, game: FakeBusService.game(level: 2), best: 1)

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

    func testABusThatCantGoIsRefused() async {
        let (store, _) = await store()
        let before = store.scene
        await store.send(7)
        XCTAssertEqual(store.refused?.bus, 7)
        XCTAssertEqual(store.scene, before)
    }

    func testGameOverIsShownOnceTheSceneHasCaughtUp() async {
        let over = BusSendResult(steps: [FakeBusService.steps[0]], cleared: false, game: FakeBusService.game(level: 1, over: true), best: 1)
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
        await store.start()
        try? await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(store.scene, BusScene(FakeBusService.game(id: "bus2")))
    }

    func testAFailedStartReportsAnError() async {
        let (store, fake) = await store()
        fake.fail = true
        let ok = await store.start()
        XCTAssertFalse(ok)
        XCTAssertNotNil(store.error)
    }
}
