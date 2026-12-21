import Foundation
import Observation

/// Mad Lab's screens' state: the front page, the rack in play, which flask
/// is picked up, the last pour (for the view to animate) and the hint.
/// Whether a pour can happen is the engine's call.
@MainActor
@Observable
final class LabStore {
    let service: LabService

    private(set) var catalog: LabCatalog?
    private(set) var game: LabGame?
    /// The flask picked up, to pour from.
    private(set) var selected: Int?
    private(set) var hint: LabHint?
    /// The last pour made, for the view to animate.
    private(set) var lastPour: Pour?
    /// The last tap that couldn't do anything, for a shake and a buzz.
    private(set) var refused: Refusal?
    var error: String?
    private(set) var busy = false

    struct Pour: Equatable {
        let from: Int
        let to: Int
        let count: Int
        let reagent: Int
        let id = UUID()
    }

    struct Refusal: Equatable {
        let flask: Int
        let id = UUID()
    }

    init(service: LabService) {
        self.service = service
    }

    // MARK: Loading

    func load() async {
        do {
            async let c = service.catalog()
            async let g = service.current()
            catalog = try await c
            let current = try await g
            if game?.id != current?.id { setGame(current) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// The rack in progress, if there's one that isn't solved.
    var inProgress: LabGame? {
        guard let game, !game.solved else { return nil }
        return game
    }

    @discardableResult
    func start(level: String, seed: UInt64? = nil) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            setGame(try await service.newGame(level: level, seed: seed))
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func abandon() async {
        do {
            try await service.abandon()
            setGame(nil)
            catalog = try await service.catalog()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func setGame(_ new: LabGame?) {
        game = new
        selected = nil
        hint = nil
        lastPour = nil
        refused = nil
    }

    // MARK: Play

    /// Whether a flask has anything to pour: not empty, not sealed.
    func canPick(_ flask: Int) -> Bool {
        guard let game, game.flasks.indices.contains(flask) else { return false }
        return !game.flasks[flask].isEmpty && !game.complete[flask]
    }

    /// A tap on a flask: pick it up, put it down, or pour into it.
    func tap(_ flask: Int) async {
        guard let game, !game.solved else { return }
        guard let from = selected else {
            if canPick(flask) { selected = flask } else { refused = Refusal(flask: flask) }
            return
        }
        if from == flask {
            selected = nil
            return
        }
        selected = nil
        guard let reagent = game.flasks[from].last else { return }
        do {
            let out = try await service.pour(from: from, to: flask)
            if out.poured > 0 {
                self.game = out.game
                lastPour = Pour(from: from, to: flask, count: out.poured, reagent: reagent)
                hint = nil
                if out.game.solved { catalog = try? await service.catalog() }
            } else {
                refused = Refusal(flask: flask)
                if canPick(flask) { selected = flask }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func undo() async {
        await replace { try await self.service.undo() }
    }

    func restart() async {
        await replace { try await self.service.restart() }
    }

    private func replace(_ call: @escaping () async throws -> LabGame) async {
        guard game?.solved == false else { return }
        do {
            game = try await call()
            selected = nil
            hint = nil
            lastPour = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: Hints

    func askHint() async {
        guard game?.solved == false else { return }
        do {
            let out = try await service.hint()
            game = out.game
            hint = out.hint
            selected = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    func clearHint() {
        hint = nil
    }
}
