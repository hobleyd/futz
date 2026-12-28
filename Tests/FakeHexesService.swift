import Foundation
@testable import FutzKit

/// A `HexesService` over a tiny board (a centre and its six neighbours)
/// that moves by the real rule (but makes no chain of merges afterwards),
/// so the store can be driven through a game.
final class FakeHexesService: HexesService, @unchecked Sendable {
    private let lock = NSLock()
    private var stacks: [[Int]]
    private var history: [[[Int]]] = []
    /// Undos and the moves undone.
    private var extraMoves = 0
    private var finished = false
    private let start: [[Int]]
    private(set) var moves: [(Int, Int)] = []

    /// Cell 0 is the centre; 1–6 go round it, each touching the centre and
    /// the cells either side.
    static let cells = [[0, 0], [1, 0], [1, -1], [0, -1], [-1, 0], [-1, 1], [0, 1]]

    /// Empty centre; five a's on 1, b then five a's on 2 (ten a's touch the
    /// centre once a run moves there), a lone b on 3.
    init(stacks: [[Int]] = [[], [0, 0, 0, 0, 0], [1, 0, 0, 0, 0, 0], [1], [], [], []]) {
        self.stacks = stacks
        start = stacks
    }

    private func neighbours(_ cell: Int) -> [Int] {
        cell == 0 ? Array(1...6) : [0, cell % 6 + 1, (cell + 4) % 6 + 1]
    }

    private func view() -> HexesGame {
        let left = stacks.joined().count
        let total = start.joined().count
        let cleared = left == 0
        return HexesGame(id: "hex1", level: HexesLevel(id: "novice", name: "Novice", blurb: "", colours: 2, radius: 1, stacks: 3),
                         cells: Self.cells, stacks: stacks, clearAt: 10, score: total - left, total: total,
                         moves: history.count + extraMoves, canUndo: !cleared && !finished && !history.isEmpty, cleared: cleared,
                         over: cleared || finished, stuck: !cleared && !finished && stacks.allSatisfy { !$0.isEmpty })
    }

    private func top(_ cell: Int) -> (Int, Int)? {
        guard let c = stacks[cell].last else { return nil }
        return (c, stacks[cell].reversed().prefix { $0 == c }.count)
    }

    func catalog() async throws -> HexesCatalog {
        HexesCatalog(levels: [.init(level: view().level, played: 0, best: nil, cleared: 0, bestMoves: nil)], inProgress: true)
    }

    func current() async throws -> HexesGame? { lock.withLock { view() } }

    func newGame(level: String, seed: UInt64?) async throws -> HexesGame {
        if level == "nope" { throw EngineError(code: nil, message: "no level called nope") }
        return lock.withLock { view() }
    }

    func move(from: Int, to: Int) async throws -> HexesMoveResult {
        lock.withLock {
            moves.append((from, to))
            guard from != to, stacks[to].isEmpty, let (colour, run) = top(from) else {
                return HexesMoveResult(move: nil, game: view())
            }
            history.append(stacks)
            stacks[to] += stacks[from].suffix(run)
            stacks[from].removeLast(run)
            var gathered: [HexesGather] = []
            for n in neighbours(to) {
                if let (c, r) = top(n), c == colour {
                    stacks[to] += stacks[n].suffix(r)
                    stacks[n].removeLast(r)
                    gathered.append(HexesGather(from: n, count: r))
                }
            }
            var cleared = 0
            if stacks[to].count >= 10 {
                cleared = stacks[to].count
                stacks[to] = []
            }
            return HexesMoveResult(move: HexesMove(from: from, to: to, colour: colour, moved: run, gathered: gathered, cleared: cleared, chain: []),
                                   game: view())
        }
    }

    func undo() async throws -> HexesGame {
        lock.withLock {
            if let last = history.popLast() {
                stacks = last
                extraMoves += 2
            }
            return view()
        }
    }

    func restart() async throws -> HexesGame {
        lock.withLock {
            stacks = start
            history = []
            extraMoves = 0
            return view()
        }
    }

    func finish() async throws -> HexesGame {
        lock.withLock {
            finished = true
            return view()
        }
    }

    func abandon() async throws {}
}
