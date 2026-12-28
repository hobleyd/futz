import Foundation

/// Everything Bus Stop asks of the engine, typed, so the store can be tested
/// against a fake.
protocol BusService: Sendable {
    func catalog() async throws -> BusCatalog
    func current() async throws -> BusGame?
    func newGame(start: String) async throws -> BusGame
    func send(bus: Int) async throws -> BusSendResult
    func undo() async throws -> BusGame
}

/// `BusService` over the Rust engine (`bus.*` in core/src/api/bus.rs).
struct EngineBusService: BusService {
    static let shared = EngineBusService(engine: Engine.shared)
    let engine: EngineCalling

    func catalog() async throws -> BusCatalog {
        try await engine.call("bus.catalog", [:], as: BusCatalog.self)
    }

    func current() async throws -> BusGame? {
        try await engine.call("bus.current", [:], as: BusGame?.self)
    }

    func newGame(start: String) async throws -> BusGame {
        try await engine.call("bus.new", ["start": start], as: BusGame.self)
    }

    func send(bus: Int) async throws -> BusSendResult {
        try await engine.call("bus.send", ["bus": bus], as: BusSendResult.self)
    }

    func undo() async throws -> BusGame {
        try await engine.call("bus.undo", [:], as: BusGame.self)
    }
}
