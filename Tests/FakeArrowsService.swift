import Foundation
@testable import Futz

/// An `ArrowsService` over two arrows on one side: 0 points right into 1,
/// which points up and is free to go.
final class FakeArrowsService: ArrowsService, @unchecked Sendable {
    static let level = ArrowsLevel(id: "doodler", name: "Doodler", blurb: "", size: 4)
    static let arrows = [CubeArrow(id: 0, face: 0, cells: [[1, 1], [1, 0]]), CubeArrow(id: 1, face: 0, cells: [[1, 3], [2, 3]])]

    private let lock = NSLock()
    private var left = FakeArrowsService.arrows
    private var misses = 0
    private(set) var taps: [Int] = []

    private func view() -> ArrowsGame {
        ArrowsGame(id: "cube1", level: Self.level, arrows: left, total: 2, misses: misses, solved: left.isEmpty)
    }

    func catalog() async throws -> ArrowsCatalog {
        lock.withLock {
            ArrowsCatalog(levels: [.init(level: Self.level, cleared: left.isEmpty ? 1 : 0, clean: 0, fewestMisses: nil)], inProgress: !left.isEmpty)
        }
    }

    func current() async throws -> ArrowsGame? { lock.withLock { left.isEmpty ? nil : view() } }

    func newGame(level: String) async throws -> ArrowsGame {
        if level == "nope" { throw EngineError(code: nil, message: "no level called nope") }
        return try await restart()
    }

    func tap(arrow: Int) async throws -> ArrowsTapResult {
        lock.withLock {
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
            return view()
        }
    }
}
