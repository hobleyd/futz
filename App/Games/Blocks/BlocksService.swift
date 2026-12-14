import Foundation

/// Everything Toy Blocks asks of the engine, typed, so the store can be
/// tested against a fake.
protocol BlocksService: Sendable {
    func catalog() async throws -> BlocksCatalog
    func current() async throws -> BlocksGame?
    func newGame() async throws -> BlocksGame
    func place(slot: Int, row: Int, col: Int) async throws -> BlocksPlaceResult
    func abandon() async throws
}

/// `BlocksService` over the Rust engine (`blocks.*` in core/src/api/blocks.rs).
struct EngineBlocksService: BlocksService {
    static let shared = EngineBlocksService(engine: Engine.shared)
    let engine: EngineCalling

    func catalog() async throws -> BlocksCatalog {
        try await engine.call("blocks.catalog", [:], as: BlocksCatalog.self)
    }

    func current() async throws -> BlocksGame? {
        try await engine.call("blocks.current", [:], as: BlocksGame?.self)
    }

    func newGame() async throws -> BlocksGame {
        try await engine.call("blocks.new", [:], as: BlocksGame.self)
    }

    func place(slot: Int, row: Int, col: Int) async throws -> BlocksPlaceResult {
        try await engine.call("blocks.place", ["slot": slot, "row": row, "col": col], as: BlocksPlaceResult.self)
    }

    func abandon() async throws {
        _ = try await engine.call("blocks.abandon", [:], as: Nothing.self)
    }
}
