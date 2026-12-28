import Foundation
@testable import FutzKit

/// An `ArrowsService` over two arrows: 0 points right into 1, whose
/// tail's round the edge on the next side, and which is free to go.
final class FakeArrowsService: ArrowsService, @unchecked Sendable {
    static let level = ArrowsLevel(id: "doodler", name: "Doodler", blurb: "", size: 4)
    static let arrows = [CubeArrow(id: 0, cells: [[0, 1, 1], [0, 1, 0]], heading: [0, 1], ink: 0),
                         CubeArrow(id: 1, cells: [[0, 1, 3], [0, 2, 3], [1, 2, 0]], heading: [-1, 0], ink: 1)]

    private let lock = NSLock()
    private var left = FakeArrowsService.arrows
    private var misses = 0
    private(set) var taps: [Int] = []
    private(set) var elapsed = 0.0

    private func view() -> ArrowsGame {
        ArrowsGame(id: "cube1", level: Self.level, arrows: left, total: 2, misses: misses, elapsed: elapsed, solved: left.isEmpty)
    }

    func catalog() async throws -> ArrowsCatalog {
        lock.withLock {
            ArrowsCatalog(levels: [.init(level: Self.level, cleared: left.isEmpty ? 1 : 0, clean: 0, fewestMisses: nil, bestSeconds: nil)], inProgress: !left.isEmpty)
        }
    }

    func current() async throws -> ArrowsGame? { lock.withLock { left.isEmpty ? nil : view() } }

    func newGame(level: String) async throws -> ArrowsGame {
        if level == "nope" { throw EngineError(code: nil, message: "no level called nope") }
        return try await restart()
    }

    func saveTime(elapsed: Double) async throws -> ArrowsGame {
        lock.withLock {
            self.elapsed = elapsed
            return view()
        }
    }

    func tap(arrow: Int, elapsed: Double) async throws -> ArrowsTapResult {
        lock.withLock {
            self.elapsed = elapsed
            taps.append(arrow)
            let hit = arrow == 0 && left.contains { $0.id == 1 } ? 1 : nil
            if hit == nil { left.removeAll { $0.id == arrow } } else { misses += 1 }
            return ArrowsTapResult(slide: ArrowSlide(arrow: arrow, clear: hit == nil ? 2 : 1, hit: hit), game: view())
        }
    }

    func restart() async throws -> ArrowsGame {
        lock.withLock {
            left = Self.arrows
            misses = 0
            elapsed = 0
            return view()
        }
    }
}
