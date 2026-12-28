import simd
import XCTest
@testable import FutzKit

@MainActor
final class ArrowsStoreTests: XCTestCase {
    private func store(pace: Double = 0) async -> (ArrowsStore, FakeArrowsService) {
        let fake = FakeArrowsService()
        let store = ArrowsStore(service: fake, pace: pace)
        await store.load()
        return (store, fake)
    }

    func testABlockedArrowStaysAndCountsAMiss() async {
        let (store, _) = await store(pace: 1)
        await store.tap(0)
        XCTAssertEqual(store.game?.misses, 1)
        XCTAssertEqual(store.game?.arrows.count, 2)
        XCTAssertEqual(store.slides.first?.hit, 1, "shown hitting the other")
    }

    func testADoubleTapIsOneMiss() async {
        let (store, fake) = await store(pace: 1)
        await store.tap(0)
        await store.tap(0)
        XCTAssertEqual(fake.taps, [0])
    }

    func testClearingTheCube() async {
        let (store, _) = await store()
        await store.tap(1)
        XCTAssertEqual(store.game?.arrows.map(\.id), [0])
        XCTAssertFalse(store.finished)
        await store.tap(1)  // already gone
        await store.tap(0)
        XCTAssertTrue(store.finished)
        XCTAssertNil(store.inProgress)
        XCTAssertNil(store.error)
        XCTAssertEqual(store.catalog?.levels[0].cleared, 1)
        await store.load()
        XCTAssertTrue(store.finished, "still on screen")
    }

    func testItIsntFinishedTillTheLastArrowsGone() async throws {
        let (store, _) = await store(pace: 0.2)
        await store.tap(1)
        await store.tap(0)
        XCTAssertEqual(store.game?.solved, true)
        XCTAssertFalse(store.finished)
        for _ in 0..<100 where !store.finished { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(store.finished)
    }

    func testTheClockRunsOnlyOnScreenAndStopsWhenItsCleared() async throws {
        let (store, fake) = await store()
        XCTAssertEqual(store.elapsed(at: Date() + 60), 0, "not on screen yet")
        store.resumeClock()
        XCTAssertEqual(store.elapsed(at: Date() + 60), 60, accuracy: 1)
        try await Task.sleep(for: .milliseconds(20))
        await store.pauseClock()
        XCTAssertGreaterThan(fake.elapsed, 0)
        XCTAssertEqual(store.elapsed(at: Date() + 60), fake.elapsed, "saved, and stopped")

        store.resumeClock()
        await store.tap(1)
        await store.tap(0)
        XCTAssertEqual(store.elapsed(at: Date() + 60), fake.elapsed)
        store.resumeClock()
        XCTAssertEqual(store.elapsed(at: Date() + 60), fake.elapsed, "it's over")
    }

    func testRestartAndErrors() async {
        let (store, _) = await store()
        await store.tap(0)
        await store.tap(1)
        await store.restart()
        XCTAssertEqual(store.game?.taps, 0)
        let started = await store.start(level: "nope")
        XCTAssertFalse(started)
        XCTAssertNotNil(store.error)
    }
}

final class CubeGeometryTests: XCTestCase {
    private func view(_ turn: simd_quatd) -> CubeView3D {
        CubeView3D(turn: turn, size: CGSize(width: 390, height: 500), squares: 8)
    }

    func testFacingAFaceTurnsItToYouTheRightWayUp() {
        for face in CubeFace.all.indices {
            let v = view(CubeFace.all[face].facing)
            XCTAssertEqual(CubeFace.all.indices.max { v.facing($0) < v.facing($1) }, face)
            let middle = v.project(CGPoint(x: 4, y: 4), on: face)
            XCTAssertGreaterThan(v.project(CGPoint(x: 5, y: 4), on: face).x, middle.x)
            XCTAssertGreaterThan(v.project(CGPoint(x: 4, y: 5), on: face).y, middle.y)
        }
    }

    /// Wherever the cube's turned, a tap lands on the square drawn there.
    func testATapFindsTheSquareDrawnThere() throws {
        for i in 0..<40 {
            let v = view(simd_quatd(angle: Double(i) * 0.7, axis: normalize([sin(Double(i)), cos(Double(i) * 2), 0.5])))
            for face in CubeFace.all.indices where v.facing(face) > 0 {
                for p in [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 7.5, y: 2.5), CGPoint(x: 3.5, y: 6.5)] {
                    let found = try XCTUnwrap(v.place(at: v.project(p, on: face)))
                    XCTAssertEqual(found.face, face)
                    XCTAssertEqual(found.at.x, p.x, accuracy: 1e-6)
                    XCTAssertEqual(found.at.y, p.y, accuracy: 1e-6)
                }
            }
        }
        XCTAssertNil(view(CubeFace.all[0].facing).place(at: .zero))
    }

    func testATapFindsTheSquareDrawnThereZoomedIn() throws {
        let size = CGSize(width: 390, height: 500), turn = CubeFace.all[0].facing
        let whole = CubeView3D(turn: turn, size: size, squares: 16)
        let near = CubeView3D(turn: turn, size: size, squares: 16, zoom: 3)
        let p = CGPoint(x: 9.5, y: 6.5), next = CGPoint(x: 10.5, y: 6.5)
        let found = try XCTUnwrap(near.place(at: near.project(p, on: 0)))
        XCTAssertEqual(found.face, 0)
        XCTAssertEqual(found.at.x, p.x, accuracy: 1e-6)
        XCTAssertEqual(found.at.y, p.y, accuracy: 1e-6)
        XCTAssertEqual(near.project(next, on: 0).x - near.project(p, on: 0).x,
                       3 * (whole.project(next, on: 0).x - whole.project(p, on: 0).x), accuracy: 1e-6)
        XCTAssertEqual(CubeView3D.clamped(zoom: 0.4), 1)
        XCTAssertEqual(CubeView3D.clamped(zoom: 9), 4)
    }

    func testATapFindsTheNearestArrow() {
        let v = view(CubeFace.all[0].facing)
        let arrows = FakeArrowsService.arrows
        XCTAssertEqual(v.arrow(at: v.project(CGPoint(x: 0.5, y: 1.5), on: 0), among: arrows), 0)
        XCTAssertEqual(v.arrow(at: v.project(CGPoint(x: 4.2, y: 2.5), on: 0), among: arrows), 1, "just beside it")
        XCTAssertNil(v.arrow(at: v.project(CGPoint(x: 7, y: 7), on: 0), among: arrows))
    }

    func testDraggingFollowsTheFinger() {
        // Dragged right, the front's middle goes right; down, it goes down.
        let start = simd_quatd(angle: 0, axis: [0, 1, 0])
        let right = CubeMotion.dragged(start, by: CGSize(width: 0.3, height: 0)).act([0, 0, 1])
        let down = CubeMotion.dragged(start, by: CGSize(width: 0, height: 0.3)).act([0, 0, 1])
        XCTAssertGreaterThan(right.x, 0.2)
        XCTAssertLessThan(down.y, -0.2)
    }

    /// Where an arrow goes over an edge, both faces draw it to the same place.
    func testAnArrowMeetsItselfAtTheEdge() throws {
        let v = CubeView3D(turn: CubeFace.all[0].facing, size: CGSize(width: 390, height: 500), squares: 4)
        let arrow = FakeArrowsService.arrows[1]
        let front = try XCTUnwrap(ArrowShape.parts(arrow, along: 0, on: 0).first).boundingRect
        let right = try XCTUnwrap(ArrowShape.parts(arrow, along: 0, on: 1).first).boundingRect
        XCTAssertGreaterThan(front.maxX, 4, "past the front's right edge")
        XCTAssertLessThan(right.minX, 0, "and in from the right face's left")
        let a = v.project(CGPoint(x: 4, y: 2.5), on: 0), b = v.project(CGPoint(x: 0, y: 2.5), on: 1)
        XCTAssertEqual(a.x, b.x, accuracy: 1e-6)
        XCTAssertEqual(a.y, b.y, accuracy: 1e-6)
        XCTAssertTrue(ArrowShape.parts(arrow, along: 0, on: 2).allSatisfy(\.isEmpty))
        // Tapped on its tail, round the corner.
        let four = v.arrow(at: v.project(CGPoint(x: 0.5, y: 2.5), on: 1), among: FakeArrowsService.arrows)
        XCTAssertEqual(four, 1)
    }

    func testAMissComesBackToWhereItWas() {
        XCTAssertEqual(ArrowShape.bump(0), 0)
        XCTAssertEqual(ArrowShape.bump(ArrowShape.contact), 1, accuracy: 1e-9)
        XCTAssertEqual(ArrowShape.bump(1), 0, accuracy: 1e-9)
        let arrow = FakeArrowsService.arrows[0]
        for (moved, dealt) in zip(ArrowShape.parts(arrow, along: 2, on: 0), ArrowShape.parts(arrow, along: 0, on: 0)) {
            XCTAssertEqual(moved.boundingRect.minX - dealt.boundingRect.minX, 2, accuracy: 1e-6)
        }
    }
}
