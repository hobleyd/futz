import Foundation

/// A game with past results to look back on, by the engine's name for it.
enum PastGame: String, CaseIterable, Hashable {
    case sudoku, anagram, lab, blocks, hexes, bus, arrows
}

/// A game's past results (core/src/api/history.rs).
struct History: Decodable, Equatable, Sendable {
    /// The id of the level finished last; nil if nothing has been.
    let latest: String?
    let levels: [Level]

    struct Level: Decodable, Equatable, Identifiable, Sendable {
        let id: String
        let name: String
        let graphs: [Graph]
    }

    struct Graph: Decodable, Equatable, Sendable {
        let name: String
        let lowerIsBetter: Bool
        /// How many there have been. `results` may only be the last of them.
        let count: Int
        let best: Mark
        /// What to mark up the side, lowest first.
        let marks: [Mark]
        /// Oldest first, and never empty.
        let results: [Attempt]

        /// The attempt nearest to `number`, which may be between two or off either end.
        func nearest(_ number: Double) -> Attempt? {
            results.min { abs(Double($0.number) - number) < abs(Double($1.number) - number) }
        }
    }

    struct Mark: Decodable, Equatable, Sendable {
        let value: Double
        let text: String
    }

    struct Attempt: Decodable, Equatable, Identifiable, Sendable {
        /// Which attempt at the level it was, from 1.
        let number: Int
        let value: Double
        let text: String
        /// Seconds since 1970.
        let at: Double

        var id: Int { number }
        var date: String { Date(timeIntervalSince1970: at).formatted(date: .abbreviated, time: .shortened) }
    }
}

protocol HistoryService: Sendable {
    func results(_ game: PastGame) async throws -> History
}

/// `HistoryService` over the Rust engine (`history.*` in core/src/api/history.rs).
struct EngineHistoryService: HistoryService {
    static let shared = EngineHistoryService(engine: Engine.shared)
    let engine: EngineCalling

    func results(_ game: PastGame) async throws -> History {
        try await engine.call("history.results", ["game": game.rawValue], as: History.self)
    }
}
