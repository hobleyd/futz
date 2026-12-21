import Foundation
import Observation

/// Toy Blocks' screens' state: the front page, the game in play, and what
/// the last piece cleared (for the view to animate). Where a piece can go,
/// and what it scores, is the engine's call.
@MainActor
@Observable
final class BlocksStore {
    let service: BlocksService

    private(set) var catalog: BlocksCatalog?
    private(set) var game: BlocksGame?
    /// The best score so far, including the game in play once it's over.
    private(set) var best: Int?
    /// What the last piece cleared.
    private(set) var lastClear: Clear?
    /// The game just ended with a new best score.
    private(set) var newBest = false
    var error: String?
    private(set) var busy = false

    struct Clear: Equatable {
        /// Each cleared block: its board index and kind, as it was.
        let blocks: [(index: Int, kind: Int)]
        let lines: Int
        let multiplier: Int
        /// For emptying the board (0 if it didn't).
        let bonus: Int
        /// The how-manyth time the board's been emptied, if it was.
        let boardClears: Int
        let points: Int
        let id = UUID()

        static func == (a: Clear, b: Clear) -> Bool { a.id == b.id }
    }

    init(service: BlocksService) {
        self.service = service
    }

    // MARK: Loading

    func load() async {
        do {
            async let c = service.catalog()
            async let g = service.current()
            let catalog = try await c
            self.catalog = catalog
            best = catalog.best
            let current = try await g
            if game?.id != current?.id { setGame(current) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// The game in progress, if there's one that isn't over.
    var inProgress: BlocksGame? {
        guard let game, !game.over else { return nil }
        return game
    }

    @discardableResult
    func start(seed: UInt64? = nil) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            setGame(try await service.newGame(seed: seed))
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

    private func setGame(_ new: BlocksGame?) {
        game = new
        lastClear = nil
        newBest = false
    }

    // MARK: Play

    /// Drops the piece in hand `slot` with its top-left at `(row, col)`.
    /// False if it doesn't fit there.
    @discardableResult
    func place(slot: Int, row: Int, col: Int) async -> Bool {
        guard let game, !game.over, let piece = game.hand[slot], game.fits(piece.shape, row: row, col: col) else { return false }
        do {
            let out = try await service.place(slot: slot, row: row, col: col)
            guard out.placement.placed else { return false }
            let p = out.placement
            if !p.rows.isEmpty || !p.cols.isEmpty {
                // The board as it was with the piece in, before the lines went.
                var before = game.board
                for cell in piece.shape.cells { before[(row + cell[0]) * game.size + col + cell[1]] = piece.shape.kind }
                let size = game.size
                let cleared = Set(p.rows.flatMap { r in (0..<size).map { r * size + $0 } } + p.cols.flatMap { c in (0..<size).map { $0 * size + c } })
                lastClear = Clear(blocks: cleared.sorted().compactMap { i in before[i].map { (i, $0) } },
                                  lines: p.rows.count + p.cols.count, multiplier: p.multiplier, bonus: p.bonus,
                                  boardClears: out.game.boardClears, points: p.points)
            }
            self.game = out.game
            if out.game.over {
                newBest = (out.best ?? 0) == out.game.score && out.game.score > (best ?? 0)
                best = out.best
                catalog = try? await service.catalog()
            }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}
