import Foundation
import MultipeerConnectivity
import Observation

/// A match against another phone: who it's against, the game the host
/// picked, how each player's game ended, and who won.
///
/// Matches run on their own engine, in their own folder, so a match never
/// touches the game you're part-way through on your own (or its stats).
/// Each game has its own store on that engine, which the game's own screen
/// shows.
///
/// Both phones deal the game from the host's seed. Anagrams share one
/// puzzle: each word found is sent across, and if both find a word before
/// hearing of the other's, the host keeps it (both phones apply that rule,
/// so they agree). The other games race: each says when it's finished, and
/// the times (from each phone's own start) decide it.
@MainActor
@Observable
final class MatchCoordinator {
    /// Bumped when the messages change in a way older builds can't follow.
    static let protocolVersion = 1

    let session = MatchSession()
    let sudoku: SudokuStore
    let anagram: AnagramStore
    let lab: LabStore
    let blocks: BlocksStore
    let hexes: HexesStore

    struct Opponent: Equatable {
        let name: String
        let appVersion: String
        let grid: GridLimits
    }

    private(set) var opponent: Opponent?
    /// This phone picks the games.
    private(set) var isHost = false
    /// The match being played, or last played.
    private(set) var setup: MatchSetup?
    private(set) var startedAt: Date?
    private(set) var mine: MatchFinish?
    private(set) var theirs: MatchFinish?
    /// How the other player's game is going.
    private(set) var theirStatus: String?
    /// The other player left (or the connection dropped).
    private(set) var opponentLeft = false
    var error: String?
    private(set) var starting = false

    /// How big a crossword fits on this phone's match screen.
    var gridLimits = GridLimits.phone
    /// A match has started: show it.
    var onStart: (() -> Void)?

    private var token = UInt64.random(in: 0...UInt64.max)

    init(engine: Engine) {
        sudoku = SudokuStore(service: EngineSudokuService(engine: engine))
        anagram = AnagramStore(service: EngineAnagramService(engine: engine))
        lab = LabStore(service: EngineLabService(engine: engine))
        blocks = BlocksStore(service: EngineBlocksService(engine: engine))
        hexes = HexesStore(service: EngineHexesService(engine: engine))

        session.onConnect = { [weak self] _ in self?.sayHello() }
        session.onDisconnect = { [weak self] _ in self?.disconnected() }
        session.onMessage = { [weak self] in self?.received($0) }
        anagram.onFound = { [weak self] word in
            guard let self, let id = setup?.id else { return }
            session.send(.found(match: id, word: word))
        }
        anagram.onEndMatch = { [weak self] in
            guard let self, let id = setup?.id else { return }
            session.send(.endMatch(match: id))
        }
    }

    /// The engine matches run on: its own saves and stats, apart from your own games'.
    static func matchEngine() -> Engine {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Engine(dataDir: support.appendingPathComponent("Futz/Match", isDirectory: true))
    }

    var connected: Bool { session.opponent != nil }

    var opponentName: String { opponent?.name ?? session.opponent?.displayName ?? "Your opponent" }

    // MARK: Connecting

    /// The lobby's open: look for phones nearby, and load what the game
    /// picker lists.
    func enterLobby() async {
        if !connected { session.startSearching() }
        async let s: Void = sudoku.load()
        async let l: Void = lab.load()
        async let h: Void = hexes.load()
        _ = await (s, l, h)
    }

    /// Left the lobby (back to the games): no more looking, and no match.
    func leave() {
        session.stop()
        reset()
        opponent = nil
        setup = nil
    }

    private func sayHello() {
        opponent = nil
        opponentLeft = false
        token = UInt64.random(in: 0...UInt64.max)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        session.send(.hello(name: session.name, protocolVersion: Self.protocolVersion, appVersion: version,
                            grid: gridLimits, invited: session.invited, token: token))
    }

    private func disconnected() {
        opponentLeft = true
        theirStatus = nil
    }

    // MARK: Messages

    private func received(_ message: MatchMessage) {
        switch message {
        case let .hello(name, protocolVersion, appVersion, grid, invited, token):
            guard protocolVersion == Self.protocolVersion else {
                error = "\(name) has a different version of Futz (\(appVersion)). Update both phones to play."
                session.stop()
                session.startSearching()
                return
            }
            opponent = Opponent(name: name, appVersion: appVersion, grid: grid)
            anagram.opponentName = name
            // Whoever sent the invitation hosts; if both did, the higher token.
            isHost = session.invited != invited ? session.invited : self.token > token
        case let .start(setup):
            guard !isHost else { return }
            Task { await begin(setup) }
        case let .found(match, word):
            guard match == setup?.id else { return }
            Task { await anagram.opponentFound(word, winsTies: isHost) }
        case let .status(match, text):
            guard match == setup?.id else { return }
            theirStatus = text
        case let .finished(match, result):
            guard match == setup?.id else { return }
            theirs = result
        case let .endMatch(match):
            guard match == setup?.id else { return }
            Task { await anagram.giveUp(fromOpponent: true) }
        case .lobby:
            reset()
            setup = nil
        }
    }

    // MARK: Playing

    /// The host's pick: both phones start it. `seed` is for trying things
    /// out; a match deals at random.
    func start(_ game: MatchGame, seed: UInt64? = nil) async {
        guard isHost, let opponent, !starting else { return }
        let setup = MatchSetup(id: UUID(), game: game, seed: seed ?? UInt64.random(in: 0..<(1 << 53)),
                               grid: game.scoring == .words ? gridLimits.shared(with: opponent.grid) : nil)
        session.send(.start(setup))
        await begin(setup)
    }

    private func begin(_ setup: MatchSetup) async {
        starting = true
        defer { starting = false }
        reset()
        self.setup = setup
        let seed = setup.seed
        let ok: Bool = switch setup.game {
        case let .anagram(length): await anagram.start(length: length, seed: seed, grid: setup.grid ?? gridLimits)
        case let .sudoku(rule, _): await sudoku.start(rule: rule, seed: seed)
        case let .lab(level, _): await lab.start(level: level, seed: seed)
        case .blocks: await blocks.start(seed: seed)
        case let .hexes(level, _): await hexes.start(level: level, seed: seed)
        }
        guard ok else {
            // Shown by the lobby, not as well by the app's alert.
            error = sudoku.error ?? anagram.error ?? lab.error ?? blocks.error ?? hexes.error ?? "The game couldn't be dealt."
            sudoku.error = nil; anagram.error = nil; lab.error = nil; blocks.error = nil; hexes.error = nil
            return
        }
        startedAt = Date()
        onStart?()
    }

    private func reset() {
        mine = nil
        theirs = nil
        theirStatus = nil
        startedAt = nil
    }

    /// The host's back to picking: tell the other phone.
    func backToLobby() {
        reset()
        setup = nil
        if isHost { session.send(.lobby) }
    }

    /// This player's game ended: finished, given up or out of moves.
    func finished(solved: Bool, score: Int? = nil) {
        guard let setup, mine == nil else { return }
        let result = MatchFinish(seconds: Date().timeIntervalSince(startedAt ?? Date()), solved: solved, score: score)
        mine = result
        session.send(.finished(match: setup.id, result: result))
    }

    /// How the game's going, for the other player's match bar.
    func report(_ status: String) {
        guard let setup, mine == nil else { return }
        session.send(.status(match: setup.id, text: status))
    }

    /// Who won, once it's known.
    var verdict: MatchVerdict? {
        guard let setup else { return nil }
        if setup.game.scoring == .words {
            guard let game = anagram.game, game.versus, game.finished else { return nil }
            return MatchVerdict.compare(game.score, game.opponentScore, opponent: opponentName)
        }
        if let verdict = MatchVerdict.decide(setup.game.scoring, mine: mine, theirs: theirs, opponent: opponentName) {
            return verdict
        }
        if opponentLeft { return .won("\(opponentName) left the match") }
        return nil
    }

    /// Whether this player's game is over (they can't play on).
    var myGameOver: Bool {
        guard let setup else { return false }
        return setup.game.scoring == .words ? anagram.game?.finished == true : mine != nil
    }
}
