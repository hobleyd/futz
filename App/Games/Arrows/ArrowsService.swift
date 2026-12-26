import Foundation

/// Everything Arrows asks of the engine, typed, so the store can be tested
/// against a fake.
protocol ArrowsService: Sendable {
    func catalog() async throws -> ArrowsCatalog
    func current() async throws -> ArrowsGame?
    func newGame(level: String) async throws -> ArrowsGame
    func tap(arrow: Int) async throws -> ArrowsTapResult
    func restart() async throws -> ArrowsGame
}

/// `ArrowsService` over the Rust engine (`arrows.*` in core/src/api/arrows.rs).
struct EngineArrowsService: ArrowsService {
    static let shared = EngineArrowsService(engine: Engine.shared)
    let engine: EngineCalling

    func catalog() async throws -> ArrowsCatalog {
        try await engine.call("arrows.catalog", [:], as: ArrowsCatalog.self)
    }

    func current() async throws -> ArrowsGame? {
        try await engine.call("arrows.current", [:], as: ArrowsGame?.self)
    }

    func newGame(level: String) async throws -> ArrowsGame {
        try await engine.call("arrows.new", ["level": level], as: ArrowsGame.self)
    }

    func tap(arrow: Int) async throws -> ArrowsTapResult {
        try await engine.call("arrows.tap", ["arrow": arrow], as: ArrowsTapResult.self)
    }

    func restart() async throws -> ArrowsGame {
        try await engine.call("arrows.restart", [:], as: ArrowsGame.self)
    }
}
