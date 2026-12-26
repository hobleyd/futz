import Foundation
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
    static let protocolVersion = 3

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
    /// How far each player's got.
    private(set) var myProgress: MatchProgress?
    private(set) var theirProgress: MatchProgress?
    /// The other player's board, as last sent (nil in Anagrams: it's the same crossword).
    private(set) var theirBoard: MatchBoard?
    private var myBoard: MatchBoard?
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
        // In the lobby: look for someone else.
        if setup == nil {
            opponent = nil
            session.startSearching()
        }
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
            // At once, so what the host sends next finds it.
            reset()
            self.setup = setup
            Task { await deal(setup) }
        case let .found(match, word):
            guard match == setup?.id else { return }
            Task { await anagram.opponentFound(word, winsTies: isHost) }
        case let .progress(match, progress):
            guard match == setup?.id else { return }
            theirProgress = progress
        case let .board(match, board):
            guard match == setup?.id else { return }
            theirBoard = board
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
        reset()
        self.setup = setup
        session.send(.start(setup))
        await deal(setup)
    }

    private func deal(_ setup: MatchSetup) async {
        starting = true
        defer { starting = false }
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
        myProgress = nil
        theirProgress = nil
        myBoard = nil
        theirBoard = nil
        startedAt = nil
    }

    /// The host's back to picking: tell the other phone.
    func backToLobby() {
        reset()
        setup = nil
        if connected {
            if isHost { session.send(.lobby) }
        } else {
            // They left during the game: look for someone else.
            opponent = nil
            session.startSearching()
        }
    }

    /// This player's game ended: finished, given up or out of moves.
    func finished(solved: Bool, score: Int? = nil) {
        guard let setup, mine == nil else { return }
        let result = MatchFinish(seconds: Date().timeIntervalSince(startedAt ?? Date()), solved: solved, score: score)
        mine = result
        session.send(.finished(match: setup.id, result: result))
    }

    /// How far this player's got, now: from their game.
    var liveProgress: MatchProgress? {
        switch setup?.game {
        case .sudoku: sudoku.game.map(MatchProgress.sudoku)
        case .lab: lab.game.map(MatchProgress.lab)
        case .hexes: hexes.game.map(MatchProgress.hexes)
        case .blocks: blocks.game.map(MatchProgress.blocks)
        // Both phones know both scores already.
        case .anagram, nil: nil
        }
    }

    /// Tells the other phone how far this player's got, if it's changed.
    func report(_ progress: MatchProgress) {
        guard let setup, progress != myProgress else { return }
        myProgress = progress
        session.send(.progress(match: setup.id, progress: progress))
    }

    /// This player's board, now, as the other's miniature shows it.
    var liveBoard: MatchBoard? {
        switch setup?.game {
        case .sudoku: sudoku.game.map(MatchBoard.sudoku)
        case .lab: lab.game.map(MatchBoard.lab)
        case .hexes: hexes.game.map(MatchBoard.hexes)
        case .blocks: blocks.game.map(MatchBoard.blocks)
        case .anagram, nil: nil
        }
    }

    /// Sends this player's board to the other phone, if it's changed.
    func show(_ board: MatchBoard) {
        guard let setup, board != myBoard else { return }
        myBoard = board
        session.send(.board(match: setup.id, board: board))
    }

    /// The race lanes in the match bar.
    var lanes: MatchLanes {
        if setup?.game.scoring == .words, let game = anagram.game {
            return .make(mine: MatchProgress(score: game.score, text: "\(game.score) points"),
                         theirs: MatchProgress(score: game.opponentScore, text: session.reconnecting ? "Reconnecting…" : "\(game.opponentScore) points"))
        }
        var theirs = theirProgress
        // Finished first: their lane's full, whatever last came through.
        if let done = self.theirs, done.solved, setup?.game.scoring == .race {
            theirs = MatchProgress(fraction: 1, text: "Finished in \(formatDuration(done.seconds))")
        } else if let done = self.theirs, !done.solved, setup?.game.scoring == .race {
            theirs?.text = "Gave up"
        } else if opponentLeft {
            theirs?.text = "Left the match"
        } else if session.reconnecting {
            theirs?.text = "Reconnecting…"
        }
        return .make(mine: myProgress, theirs: theirs)
    }

    /// Who won, once it's known.
    var verdict: MatchVerdict? {
        guard let setup else { return nil }
        if setup.game.scoring == .words {
            guard let game = anagram.game, game.versus else { return nil }
            guard game.finished else { return opponentLeft ? .won("\(opponentName) left the match") : nil }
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
