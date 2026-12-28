import Foundation
@testable import FutzKit

/// A `LabService` over a tiny rack that pours by the real rule, so the store
/// can be driven through a whole game.
final class FakeLabService: LabService, @unchecked Sendable {
    private let lock = NSLock()
    private var flasks: [[Int]]
    private var history: [(from: Int, to: Int, count: Int)] = []
    private var hints = 0
    /// Hints, undos and the pours undone.
    private var extraMoves = 0
    private let start: [[Int]]
    private(set) var pours: [(Int, Int)] = []

    /// Two reagents: flask 0 is a b a b (bottom first), flask 1 b a b a, two spares.
    init(flasks: [[Int]] = [[0, 1, 0, 1], [1, 0, 1, 0], [], []]) {
        self.flasks = flasks
        start = flasks
    }

    private func view() -> LabGame {
        let complete = flasks.map { $0.count == 4 && Set($0).count == 1 }
        let solved = flasks.allSatisfy { $0.isEmpty || $0.count == 4 && Set($0).count == 1 }
        return LabGame(id: "lab1", level: LabLevel(id: "apprentice", name: "Apprentice", blurb: "", colours: 2, flasks: 4),
                       flasks: flasks, capacity: 4, complete: complete, moves: history.count + extraMoves, hints: hints,
                       canUndo: !solved && !history.isEmpty, solved: solved, stuck: false)
    }

    func catalog() async throws -> LabCatalog {
        LabCatalog(levels: [.init(level: view().level, solved: 0, clean: 0, bestMoves: nil)], inProgress: true)
    }

    func current() async throws -> LabGame? { lock.withLock { view() } }
    func newGame(level: String, seed: UInt64?) async throws -> LabGame {
        if level == "nope" { throw EngineError(code: nil, message: "no level called nope") }
        return lock.withLock { view() }
    }

    func pour(from: Int, to: Int) async throws -> LabPourResult {
        lock.withLock {
            pours.append((from, to))
            guard let top = flasks[from].last, flasks[to].count < 4, flasks[to].last ?? top == top,
                  !(flasks[from].count == 4 && Set(flasks[from]).count == 1) else {
                return LabPourResult(poured: 0, game: view())
            }
            let run = flasks[from].reversed().prefix { $0 == top }.count
            let n = min(run, 4 - flasks[to].count)
            flasks[to] += flasks[from].suffix(n)
            flasks[from].removeLast(n)
            history.append((from, to, n))
            return LabPourResult(poured: n, game: view())
        }
    }

    func undo() async throws -> LabGame {
        lock.withLock {
            if let p = history.popLast() {
                flasks[p.from] += flasks[p.to].suffix(p.count)
                flasks[p.to].removeLast(p.count)
                extraMoves += 2
            }
            return view()
        }
    }

    func restart() async throws -> LabGame {
        lock.withLock {
            flasks = start
            history = []
            extraMoves = 0
            return view()
        }
    }

    func hint() async throws -> LabHintResult {
        lock.withLock {
            hints += 1
            extraMoves += 1
            return LabHintResult(hint: LabHint(kind: "pour", from: 0, to: 2, undo: nil), game: view())
        }
    }

    func abandon() async throws {}
}
