import Foundation
import Observation

/// Arrows' screens' state: the front page, the cube in play, and the arrows
/// on the move. Several can be moving at once: a tap needn't wait for the
/// last arrow to finish.
@MainActor
@Observable
final class ArrowsStore {
    let service: ArrowsService

    private(set) var catalog: ArrowsCatalog?
    private(set) var game: ArrowsGame?
    /// Arrows sliding, till they've gone or come back.
    private(set) var slides: [Slide] = []
    var error: String?
    private(set) var busy = false

    /// An arrow on the move, for the view to draw.
    struct Slide: Identifiable, Equatable {
        let id = UUID()
        let arrow: CubeArrow
        /// Empty squares its head crosses.
        let clear: Int
        /// The arrow it hits, if it's a miss.
        let hit: Int?
        let start: Date

        /// Longer the further it has to go, but never long to wait for.
        var duration: Double {
            if hit != nil { return 0.5 + 0.03 * Double(clear) }
            return 0.24 + 0.035 * Double(clear + arrow.cells.count)
        }
    }

    /// Taps the engine hasn't answered yet.
    private var asking: Set<Int> = []
    /// Slows (or, at 0, skips) the slides.
    private let pace: Double

    init(service: ArrowsService, pace: Double = 1) {
        self.service = service
        self.pace = pace
    }

    // MARK: Loading

    func load() async {
        do {
            catalog = try await service.catalog()
            let current = try await service.current()
            // A cleared cube's save is gone, but it may still be on screen.
            if game?.id != current?.id, game?.solved != true || current != nil { setGame(current) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// The cube in progress, if there's one that isn't cleared.
    var inProgress: ArrowsGame? {
        guard let game, !game.solved else { return nil }
        return game
    }

    /// The cube's clear, and the last arrow's been seen to go.
    var finished: Bool { game?.solved == true && slides.isEmpty }

    @discardableResult
    func start(level: String) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            setGame(try await service.newGame(level: level))
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func restart() async {
        guard inProgress != nil else { return }
        do {
            setGame(try await service.restart())
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func setGame(_ new: ArrowsGame?) {
        game = new
        slides = []
        asking = []
    }

    // MARK: Play

    /// Sends an arrow the way it points. One still coming back from a miss
    /// has to get there first, so a double tap isn't two misses.
    func tap(_ id: Int) async {
        guard let before = game, let arrow = before.arrows.first(where: { $0.id == id }),
              !asking.contains(id), !slides.contains(where: { $0.arrow.id == id }) else { return }
        asking.insert(id)
        defer { asking.remove(id) }
        do {
            let out = try await service.tap(arrow: id)
            guard let game, game.id == out.game.id else { return }
            // An answer can be overtaken by a later one, which includes it.
            if out.game.taps > game.taps { self.game = out.game }
            slide(Slide(arrow: arrow, clear: out.slide.clear, hit: out.slide.hit, start: Date()))
            if out.game.solved { catalog = try? await service.catalog() }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func slide(_ slide: Slide) {
        guard pace > 0 else { return }
        slides.append(slide)
        Task {
            try? await Task.sleep(for: .seconds(slide.duration * pace))
            slides.removeAll { $0.id == slide.id }
        }
    }
}
