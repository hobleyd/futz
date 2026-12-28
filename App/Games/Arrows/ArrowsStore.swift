import Foundation
import Observation

/// Arrows' screens' state: the front page, the cube in play, its clock, and
/// the arrows on the move. Several can be moving at once: a tap needn't wait for the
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
    /// Seconds played before `runningSince`.
    private var clockBase: Double = 0
    private var runningSince: Date?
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
            if game?.id != current?.id, game?.solved != true || current != nil { setGame(current, running: false) }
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
            setGame(try await service.newGame(level: level), running: true)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func restart() async {
        guard inProgress != nil else { return }
        do {
            setGame(try await service.restart(), running: true)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func setGame(_ new: ArrowsGame?, running: Bool) {
        game = new
        slides = []
        asking = []
        clockBase = new?.elapsed ?? 0
        runningSince = running && new?.solved == false ? Date() : nil
    }

    // MARK: Clock

    func elapsed(at now: Date = Date()) -> Double {
        clockBase + (runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    /// Starts the clock when the cube comes on screen.
    func resumeClock() {
        guard inProgress != nil, runningSince == nil else { return }
        runningSince = Date()
    }

    /// Stops the clock (the cube left the screen) and saves the time.
    func pauseClock() async {
        guard runningSince != nil else { return }
        clockBase = elapsed()
        runningSince = nil
        _ = try? await service.saveTime(elapsed: clockBase)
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
            let out = try await service.tap(arrow: id, elapsed: elapsed())
            guard let game, game.id == out.game.id else { return }
            // An answer can be overtaken by a later one, which includes it.
            if out.game.taps > game.taps { self.game = out.game }
            slide(Slide(arrow: arrow, clear: out.slide.clear, hit: out.slide.hit, start: Date()))
            if out.game.solved {
                clockBase = out.game.elapsed ?? 0
                runningSince = nil
                catalog = try? await service.catalog()
            }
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
