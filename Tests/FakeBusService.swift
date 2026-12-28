import Foundation
@testable import FutzKit

/// A `BusService` that answers each send with the next of the results it was
/// given, and refuses once they run out.
final class FakeBusService: BusService, @unchecked Sendable {
    private let lock = NSLock()
    private var results: [BusSendResult]
    private(set) var sent: [Int] = []
    private(set) var started: [String] = []
    private(set) var undone = 0
    var fail = false

    private let lanes: Int

    init(_ results: [BusSendResult] = [], lanes: Int = 1) {
        self.results = results
        self.lanes = lanes
    }

    static let learner = BusStart(id: "learner", name: "Learner Driver", blurb: "", level: 1, colours: 1, buses: 1)

    /// One red bus in the depot, and four people in red, two in each queue.
    static func game(id: String = "bus1", level: Int = 1, canUndo: Bool = false, over: Bool = false,
                     lanes: [[BusVehicle]] = [[BusVehicle(id: 0, colour: 0, aboard: 0)]]) -> BusGame {
        BusGame(id: id, start: learner, level: level, seats: 4, queues: [BusQueue(people: [0, 0], gone: 0), BusQueue(people: [0, 0], gone: 0)],
                lanes: lanes, stops: [nil, nil, nil], carried: (level - 1) * 4, canUndo: canUndo, over: over)
    }

    /// That bus sent, filled and gone.
    static let steps = [BusStep(kind: .sent, bus: 0, stop: 0)]
        + [0, 1, 0, 1].map { BusStep(kind: .boarded, bus: 0, stop: 0, queue: $0) }
        + [BusStep(kind: .left, bus: 0, stop: 0)]

    func catalog() async throws -> BusCatalog { BusCatalog(starts: [.init(start: Self.learner, played: 1, best: 1)], inProgress: true) }
    func current() async throws -> BusGame? {
        Self.game(lanes: (0..<lanes).map { [BusVehicle(id: $0, colour: 0, aboard: 0)] })
    }

    func newGame(start: String) async throws -> BusGame {
        if fail { throw EngineError(code: nil, message: "no buses today") }
        lock.withLock { started.append(start) }
        return Self.game(id: "bus2")
    }

    func send(bus: Int) async throws -> BusSendResult {
        lock.withLock {
            sent.append(bus)
            return results.isEmpty ? BusSendResult(steps: [], cleared: false, game: Self.game()) : results.removeFirst()
        }
    }

    /// Back to the game in progress, as it was loaded.
    func undo() async throws -> BusGame {
        lock.withLock { undone += 1 }
        return Self.game(lanes: (0..<lanes).map { [BusVehicle(id: $0, colour: 0, aboard: 0)] })
    }
}
