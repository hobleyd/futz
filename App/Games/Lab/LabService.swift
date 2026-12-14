import Foundation

/// Everything Mad Lab asks of the engine, typed, so the store can be tested
/// against a fake.
protocol LabService: Sendable {
    func catalog() async throws -> LabCatalog
    func current() async throws -> LabGame?
    func newGame(level: String) async throws -> LabGame
    func pour(from: Int, to: Int) async throws -> LabPourResult
    func undo() async throws -> LabGame
    func restart() async throws -> LabGame
    func hint() async throws -> LabHintResult
    func abandon() async throws
}

/// `LabService` over the Rust engine (`lab.*` in core/src/api/lab.rs).
struct EngineLabService: LabService {
    static let shared = EngineLabService(engine: Engine.shared)
    let engine: EngineCalling

    func catalog() async throws -> LabCatalog {
        try await engine.call("lab.catalog", [:], as: LabCatalog.self)
    }

    func current() async throws -> LabGame? {
        try await engine.call("lab.current", [:], as: LabGame?.self)
    }

    func newGame(level: String) async throws -> LabGame {
        try await engine.call("lab.new", ["level": level], as: LabGame.self)
    }

    func pour(from: Int, to: Int) async throws -> LabPourResult {
        try await engine.call("lab.pour", ["from": from, "to": to], as: LabPourResult.self)
    }

    func undo() async throws -> LabGame {
        try await engine.call("lab.undo", [:], as: LabGame.self)
    }

    func restart() async throws -> LabGame {
        try await engine.call("lab.restart", [:], as: LabGame.self)
    }

    func hint() async throws -> LabHintResult {
        try await engine.call("lab.hint", [:], as: LabHintResult.self)
    }

    func abandon() async throws {
        _ = try await engine.call("lab.abandon", [:], as: Nothing.self)
    }
}
