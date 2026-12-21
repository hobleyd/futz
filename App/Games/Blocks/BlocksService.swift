import Foundation

/// Everything Toy Blocks asks of the engine, typed, so the store can be
/// tested against a fake.
protocol BlocksService: Sendable {
    func catalog() async throws -> BlocksCatalog
    func current() async throws -> BlocksGame?
    /// With a `seed` (a match), every hand is drawn from it, so two phones get
    /// the same hands while their boards take the same pieces.
    func newGame(seed: UInt64?) async throws -> BlocksGame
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

    func newGame(seed: UInt64?) async throws -> BlocksGame {
        try await engine.call("blocks.new", seeded([:], seed), as: BlocksGame.self)
    }

    func place(slot: Int, row: Int, col: Int) async throws -> BlocksPlaceResult {
        try await engine.call("blocks.place", ["slot": slot, "row": row, "col": col], as: BlocksPlaceResult.self)
    }

    func abandon() async throws {
        _ = try await engine.call("blocks.abandon", [:], as: Nothing.self)
    }
}

extension BlocksService {
    func newGame() async throws -> BlocksGame {
        try await newGame(seed: nil)
    }
}
