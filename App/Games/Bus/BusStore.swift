import Foundation
import Observation

/// Bus Stop's screens' state: the front page, the game as the engine has it,
/// and the scene on screen, which plays through what each bus sent did. You
/// can send another bus before the last has finished loading: it sets off at
/// once, and its boarding queues up behind.
@MainActor
@Observable
final class BusStore {
    let service: BusService

    private(set) var catalog: BusCatalog?
    /// The game as it stands, which the scene may still be catching up with.
    private(set) var game: BusGame?
    private(set) var scene: BusScene?
    /// The furthest level reached from where this game started, counting this
    /// one once it's over.
    var best: Int? { catalog?.starts.first { $0.start == game?.start }?.best }
    /// The level just finished, while the scene pauses on it.
    private(set) var cleared: Int?
    /// The game's over, and the scene's shown why.
    private(set) var ended = false
    private(set) var newBest = false
    /// The last bus tapped that couldn't go.
    private(set) var refused: Refusal?
    /// Counts the undos: after each, the street's drawn afresh.
    private(set) var undos = 0
    var error: String?
    private(set) var busy = false

    struct Refusal: Equatable {
        let bus: Int
        let id = UUID()
    }

    private enum Beat {
        /// Wait for a bus to reach its stop. (It set off when it was sent.)
        case arriving(Int)
        case step(BusStep)
        case cleared(next: BusGame)
        case ended
    }

    private var script: [Beat] = []
    /// When each bus on its way will be at its stop.
    private var arrivals: [Int: Date] = [:]
    /// When the last person to board each bus will be on it.
    private var boarded: [Int: Date] = [:]
    private var playing: Task<Void, Never>?
    /// Slows (or, at 0, skips) the pauses between steps.
    private let pace: Double

    init(service: BusService, pace: Double = 1) {
        self.service = service
        self.pace = pace
    }

    // MARK: Loading

    func load() async {
        do {
            catalog = try await service.catalog()
            let current = try await service.current()
            // A finished game's save is gone, but its last scene may be on screen.
            if game?.id != current?.id, game?.over != true || current != nil { setGame(current) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// The game in progress, if there's one that isn't over.
    var inProgress: BusGame? {
        guard let game, !game.over else { return nil }
        return game
    }

    /// Starts a game from `start` (a `BusStart`'s id).
    @discardableResult
    func start(_ start: String) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            setGame(try await service.newGame(start: start))
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    private func setGame(_ new: BusGame?) {
        playing?.cancel()
        playing = nil
        script = []
        arrivals = [:]
        boarded = [:]
        game = new
        scene = new.map(BusScene.init)
        cleared = nil
        ended = false
        newBest = false
        refused = nil
    }

    // MARK: Play

    /// Sends a bus to a stop, if it's at the front of its lane and there's a
    /// stop free.
    func send(_ bus: Int) async {
        // Still showing the end of the last level: these buses have all gone.
        guard let game, !game.over, scene?.level == game.level else { return }
        do {
            let out = try await service.send(bus: bus)
            guard self.game?.id == game.id else { return }
            guard !out.steps.isEmpty else {
                refused = Refusal(bus: bus)
                return
            }
            self.game = out.game
            // Off it goes, even if the last bus is still loading: a bus that
            // sat there till then would look as if the tap had been missed.
            show(out.steps[0])
            var beats = [.arriving(bus)] + out.steps.dropFirst().map(Beat.step)
            if out.cleared { beats.append(.cleared(next: out.game)) }
            if out.game.over {
                beats.append(.ended)
                newBest = out.game.level > max(best ?? 0, game.start.level)
                catalog = try? await service.catalog()
            }
            play(beats)
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Takes back the last bus sent this level. Anything it's still doing on
    /// screen is dropped.
    func undo() async {
        guard let game, game.canUndo else { return }
        do {
            let back = try await service.undo()
            guard self.game?.id == game.id else { return }
            setGame(back)
            undos += 1
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func play(_ beats: [Beat]) {
        script += beats
        guard playing == nil else { return }
        playing = Task {
            while !script.isEmpty {
                switch script.removeFirst() {
                case let .arriving(bus):
                    if let at = arrivals.removeValue(forKey: bus) { await pause(max(0, at.timeIntervalSinceNow * 1000)) }
                case let .step(step):
                    if step.kind == .left, let at = boarded.removeValue(forKey: step.bus) {
                        // Not until the last one's on.
                        await pause(max(0, at.timeIntervalSinceNow * 1000))
                        if Task.isCancelled { return }
                    }
                    show(step)
                    if step.kind == .boarded { boarded[step.bus] = Date().addingTimeInterval(WalkTiming.board) }
                    await pause(hurried(step.kind == .boarded ? 150 : 260))
                case let .cleared(next):
                    cleared = scene?.level
                    await pause(1500)
                    // Cancelled: another game's been started meanwhile.
                    if Task.isCancelled { return }
                    cleared = nil
                    arrivals = [:]
                    boarded = [:]
                    scene = BusScene(next)
                    await pause(300)
                case .ended:
                    await pause(500)
                    if Task.isCancelled { return }
                    ended = true
                }
                if Task.isCancelled { return }
            }
            playing = nil
        }
    }

    /// Applies a step, and works out when any bus it sets off to a stop gets there.
    private func show(_ step: BusStep) {
        guard let before = scene else { return }
        scene?.apply(step)
        for (old, new) in zip(before.buses, scene?.buses ?? []) where old.place != new.place {
            guard case .stop = new.place else { continue }
            let waited = if case .waiting = old.place { true } else { false }
            arrivals[new.id] = Date().addingTimeInterval(BusTiming.toStop + (waited ? BusTiming.gap : 0))
        }
    }

    /// Less of a wait if another bus has been sent since.
    private func hurried(_ ms: Double) -> Double {
        script.contains { if case .arriving = $0 { true } else { false } } ? ms * 0.4 : ms
    }

    private func pause(_ ms: Double) async {
        guard pace > 0 else { return }
        try? await Task.sleep(for: .milliseconds(ms * pace))
    }

    /// Waits for the scene to catch up with the game.
    func settled() async {
        await playing?.value
    }
}
