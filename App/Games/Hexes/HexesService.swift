import Foundation

/// Everything Hexes asks of the engine, typed, so the store can be tested
/// against a fake.
protocol HexesService: Sendable {
    func catalog() async throws -> HexesCatalog
    func current() async throws -> HexesGame?
    /// With a `seed` (a match), the same seed deals the same board on any phone.
    func newGame(level: String, seed: UInt64?) async throws -> HexesGame
    func move(from: Int, to: Int) async throws -> HexesMoveResult
    func undo() async throws -> HexesGame
    func restart() async throws -> HexesGame
    func finish() async throws -> HexesGame
    func abandon() async throws
}

/// `HexesService` over the Rust engine (`hexes.*` in core/src/api/hexes.rs).
struct EngineHexesService: HexesService {
    static let shared = EngineHexesService(engine: Engine.shared)
    let engine: EngineCalling

    func catalog() async throws -> HexesCatalog {
        try await engine.call("hexes.catalog", [:], as: HexesCatalog.self)
    }

    func current() async throws -> HexesGame? {
        try await engine.call("hexes.current", [:], as: HexesGame?.self)
    }

    func newGame(level: String, seed: UInt64?) async throws -> HexesGame {
        try await engine.call("hexes.new", seeded(["level": level], seed), as: HexesGame.self)
    }

    func move(from: Int, to: Int) async throws -> HexesMoveResult {
        try await engine.call("hexes.move", ["from": from, "to": to], as: HexesMoveResult.self)
    }

    func undo() async throws -> HexesGame {
        try await engine.call("hexes.undo", [:], as: HexesGame.self)
    }

    func restart() async throws -> HexesGame {
        try await engine.call("hexes.restart", [:], as: HexesGame.self)
    }

    func finish() async throws -> HexesGame {
        try await engine.call("hexes.finish", [:], as: HexesGame.self)
    }

    func abandon() async throws {
        _ = try await engine.call("hexes.abandon", [:], as: Nothing.self)
    }
}

extension HexesService {
    func newGame(level: String) async throws -> HexesGame {
        try await newGame(level: level, seed: nil)
    }
}
