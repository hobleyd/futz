import Foundation
import Observation

/// Hexes' screens' state: the front page, the board in play, which stack is
/// picked up, and the last move (for the view to animate). Where a stack can
/// go, and what piles on, is the engine's call.
@MainActor
@Observable
final class HexesStore {
    let service: HexesService

    private(set) var catalog: HexesCatalog?
    private(set) var game: HexesGame?
    /// The stack picked up, to move.
    private(set) var selected: Int?
    /// The last move, for the view to animate.
    private(set) var lastMove: Played?
    /// The last tap that couldn't do anything, for a shake and a buzz.
    private(set) var refused: Refusal?
    var error: String?
    private(set) var busy = false

    struct Played: Equatable {
        let move: HexesMove
        /// The stacks before it.
        let before: [[Int]]
        let id = UUID()
    }

    struct Refusal: Equatable {
        let cell: Int
        let id = UUID()
    }

    init(service: HexesService) {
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

    /// The board in progress, if there's one that isn't over.
    var inProgress: HexesGame? {
        guard let game, !game.over else { return nil }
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

    private func setGame(_ new: HexesGame?) {
        game = new
        selected = nil
        lastMove = nil
        refused = nil
    }

    // MARK: Play

    /// A tap on a cell: pick up its stack, put it down, pick up another
    /// instead, or move the one picked up onto it if it's empty.
    func tap(_ cell: Int) async {
        guard let game, !game.over, game.stacks.indices.contains(cell) else { return }
        let empty = game.stacks[cell].isEmpty
        guard let from = selected else {
            if empty { refused = Refusal(cell: cell) } else { selected = cell }
            return
        }
        if from == cell {
            selected = nil
            return
        }
        if !empty {
            selected = cell
            return
        }
        selected = nil
        do {
            let out = try await service.move(from: from, to: cell)
            if let move = out.move {
                lastMove = Played(move: move, before: game.stacks)
                self.game = out.game
                if out.game.over { catalog = try? await service.catalog() }
            } else {
                refused = Refusal(cell: cell)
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

    /// Ends the game for the score so far.
    func finish() async {
        await replace { try await self.service.finish() }
        catalog = try? await service.catalog()
    }

    private func replace(_ call: @escaping () async throws -> HexesGame) async {
        guard game?.over == false else { return }
        do {
            game = try await call()
            selected = nil
            lastMove = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
