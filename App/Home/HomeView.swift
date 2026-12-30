import Observation
import SwiftUI

/// Where the app's navigation stack is. A path, so a screen can replace
/// what's under it (e.g. typing in a puzzle, then playing it).
@MainActor
@Observable
final class Navigator {
    var path: [Route] = []
}

enum Route: Hashable {
    case sudoku
    case sudokuGame
    case sudokuEnter
    case sudokuRule(RuleInfo)
    case anagram
    case anagramGame
    case lab
    case labGame
    case blocks
    case blocksGame
    case hexes
    case hexesGame
    case bus
    case busGame
    case arrows
    case arrowsGame
    /// How your past games of one went.
    case history(PastGame)
    /// Head to head: finding another phone, and picking a game.
    case match
    case matchGame
}

/// A game on the home screen.
private struct GameEntry: Identifiable {
    let id: Route
    let name: String
    let blurb: String
    let systemImage: String
    let tint: Color
}

/// The list of games, in the devil's workshop (idle hands, and all that).
/// Each new game adds an entry and its routes.
struct HomeView: View {
    @Bindable var navigator: Navigator
    let sudoku: SudokuStore
    let anagram: AnagramStore
    let lab: LabStore
    let blocks: BlocksStore
    let hexes: HexesStore
    let bus: BusStore
    let arrows: ArrowsStore
    let match: MatchCoordinator

    /// Alphabetical, so a new game can be added anywhere in the list.
    private let games = [
        GameEntry(id: .sudoku, name: "Sudoku",
                  blurb: "Puzzles sorted by the rules they need, and hints that name the rule, not the answer.",
                  systemImage: "x.squareroot", tint: Color(red: 0.16, green: 0.30, blue: 0.26)),
        GameEntry(id: .anagram, name: "Anagrams",
                  blurb: "A quiet hour in the reading room: trace words round a wheel of letters until every one is shelved.",
                  systemImage: "books.vertical.fill", tint: .brown),
        GameEntry(id: .lab, name: "Mad Lab",
                  blurb: "Pour bubbling reagents between flasks until each holds just one. Mwahaha.",
                  systemImage: "testtube.2", tint: .green),
        GameEntry(id: .blocks, name: "Toy Blocks",
                  blurb: "Drag wooden pieces onto the tray. Fill a row or column to clear it; clear several at once to multiply.",
                  systemImage: "square.grid.3x3.middle.filled", tint: Color(red: 0.93, green: 0.30, blue: 0.27)),
        GameEntry(id: .hexes, name: "Hexes",
                  blurb: "Move stacks of jewel-bright tiles round a honeycomb. Ten of a colour and they fly off into the night.",
                  systemImage: "hexagon.fill", tint: Color(red: 0.40, green: 0.22, blue: 0.68)),
        GameEntry(id: .bus, name: "Bus Stop",
                  blurb: "Two queues, three stops, and people who'll only board a bus that matches their outfit.",
                  systemImage: "bus.fill", tint: Color(red: 0.84, green: 0.14, blue: 0.16)),
        GameEntry(id: .arrows, name: "Arrows",
                  blurb: "A cube covered in arrows. Tap them off it one by one, but look where they're pointing first.",
                  systemImage: "cube.fill", tint: Color(red: 0.13, green: 0.33, blue: 0.63)),
    ].sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    /// MARKETING_VERSION, in project.yml.
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"

    private func inProgress(_ route: Route) -> Bool {
        switch route {
        case .sudoku: sudoku.inProgress != nil
        case .anagram: anagram.inProgress != nil
        case .lab: lab.inProgress != nil
        case .blocks: blocks.inProgress != nil
        case .hexes: hexes.inProgress != nil
        case .bus: bus.inProgress != nil
        case .arrows: arrows.inProgress != nil
        default: false
        }
    }

    var body: some View {
        NavigationStack(path: $navigator.path) {
            ScrollView {
                VStack(spacing: 14) {
                    WorkshopHeader()
                        .padding(.bottom, 10)
                    // One column on a phone, two or three on an iPad.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 14)], spacing: 14) {
                        ForEach(games) { game in
                            NavigationLink(value: game.id) {
                                GameCard(entry: game, badge: inProgress(game.id) ? "Unfinished business" : nil)
                            }
                            .buttonStyle(WorkshopPress())
                        }
                    }
                    NavigationLink(value: Route.match) {
                        GameCard(entry: GameEntry(id: .match, name: "Head to Head",
                                                  blurb: "Play someone nearby on the same game at once. First to finish wins; in Anagrams, each word goes to whoever finds it first.",
                                                  systemImage: "person.2.fill", tint: Workshop.oxblood),
                                 badge: match.connected ? "Playing \(match.opponentName)" : nil)
                    }
                    .buttonStyle(WorkshopPress())
                    .padding(.top, 10)
                    Label("More mischief to come.", systemImage: "flame")
                        .font(Workshop.didot(15, italic: true))
                        .foregroundStyle(Workshop.smoke)
                        .padding(.top, 10)
                    Text("Version \(Self.version)")
                        .font(.caption)
                        .foregroundStyle(Workshop.smoke.opacity(0.8))
                }
                .padding()
                .comfortableWidth(1120)
            }
            .scrollContentBackground(.hidden)
            .background { WorkshopBackground() }
            .environment(\.colorScheme, .dark)
            .navigationTitle("Futz")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .sudoku:
                    SudokuHomeView(store: sudoku, navigator: navigator)
                case .sudokuGame:
                    SudokuGameView(store: sudoku) { rule in
                        Task { await sudoku.start(rule: rule) }
                    }
                case .sudokuEnter:
                    EnterPuzzleView(store: sudoku, navigator: navigator)
                case let .sudokuRule(rule):
                    RuleView(rule: rule, service: sudoku.service)
                case .anagram:
                    AnagramHomeView(store: anagram, navigator: navigator)
                case .anagramGame:
                    AnagramGameView(store: anagram)
                case .lab:
                    LabHomeView(store: lab, navigator: navigator)
                case .labGame:
                    LabGameView(store: lab)
                case .blocks:
                    BlocksHomeView(store: blocks, navigator: navigator)
                case .blocksGame:
                    BlocksGameView(store: blocks)
                case .hexes:
                    HexesHomeView(store: hexes, navigator: navigator)
                case .hexesGame:
                    HexesGameView(store: hexes)
                case .bus:
                    BusHomeView(store: bus, navigator: navigator)
                case .busGame:
                    BusGameView(store: bus)
                case .arrows:
                    ArrowsHomeView(store: arrows, navigator: navigator)
                case .arrowsGame:
                    ArrowsGameView(store: arrows)
                case let .history(game):
                    HistoryView(game: game, service: EngineHistoryService.shared)
                case .match:
                    MatchLobbyView(match: match, navigator: navigator)
                case .matchGame:
                    MatchGameView(match: match, navigator: navigator)
                }
            }
            // Out of head to head: stop looking for phones, and drop the match.
            .onChange(of: navigator.path.contains(.match)) { _, inMatch in
                if !inMatch { match.leave() }
            }
            .task {
                match.onStart = {
                    if navigator.path.last != .matchGame { navigator.path.append(.matchGame) }
                }
                async let s: Void = sudoku.load()
                async let a: Void = anagram.load()
                async let l: Void = lab.load()
                async let b: Void = blocks.load()
                async let h: Void = hexes.load()
                async let u: Void = bus.load()
                async let r: Void = arrows.load()
                _ = await (s, a, l, b, h, u, r)
                #if DEBUG
                await debugLaunch()
                #endif
            }
        }
        // Left before the end was shown: celebrate wherever you've gone.
        .onChange(of: navigator.path) { Celebration.shared.leftGame() }
        .overlay { CelebrationOverlay() }
        .alert("Something went wrong", isPresented: Binding(get: { error != nil }, set: { if !$0 { clearErrors() } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error ?? "")
        }
    }

    private var error: String? {
        let own: [String?] = [sudoku.error, anagram.error, lab.error, blocks.error, hexes.error, bus.error, arrows.error]
        let matches: [String?] = [match.sudoku.error, match.anagram.error, match.lab.error, match.blocks.error, match.hexes.error]
        return (own + matches).compactMap { $0 }.first
    }

    private func clearErrors() {
        sudoku.error = nil; anagram.error = nil; lab.error = nil; blocks.error = nil; hexes.error = nil; bus.error = nil; arrows.error = nil
        match.sudoku.error = nil; match.anagram.error = nil; match.lab.error = nil; match.blocks.error = nil; match.hexes.error = nil
    }
}

#if DEBUG
extension HomeView {
    /// For screenshots and trying things in the simulator:
    /// FUTZ_DEBUG_SUDOKU=<rule id> starts a puzzle needing it (=list opens the
    /// rule list), FUTZ_DEBUG_HINT=<1–3> then asks for a hint to that level,
    /// and FUTZ_DEBUG_NOTES=1 fills in the notes first. FUTZ_DEBUG_RULE=<rule
    /// id> opens that rule's page. FUTZ_DEBUG_ANAGRAM=<length or letters>
    /// starts an anagram puzzle that long or of those letters (=list opens its
    /// front page), and FUTZ_DEBUG_GUESS=<word,word…> then guesses them.
    /// FUTZ_DEBUG_LAB=<level id> starts a Mad Lab rack (=list opens its front
    /// page), and FUTZ_DEBUG_LAB_HINTS=<n> then follows that many hints.
    /// FUTZ_DEBUG_BLOCKS=new starts a game of Toy Blocks (=list opens its
    /// front page), and FUTZ_DEBUG_BLOCKS_MOVES=<n> then plays that many
    /// pieces, each where it clears the most (FUTZ_DEBUG_BLOCKS_UNTIL_CLEAR=1
    /// stops after the first that clears a line). FUTZ_DEBUG_HEXES=<level id>
    /// starts a board of Hexes (=list opens its front page), and
    /// FUTZ_DEBUG_HEXES_MOVES=<n> then makes that many moves, each where the
    /// most piles on; FUTZ_DEBUG_HEXES_PICK=1 then picks up a stack.
    /// FUTZ_DEBUG_BUS=<start id> starts a game of Bus Stop (=resume carries on
    /// the saved one, =list opens its front page), and FUTZ_DEBUG_BUS_MOVES=<n> then sends that many buses, each
    /// one that suits the front of a queue if there is one (so, in the end,
    /// a game over). FUTZ_DEBUG_ARROWS=<level id> starts a cube of Arrows
    /// (=list opens its front page), and FUTZ_DEBUG_ARROWS_TAPS=<n> then taps
    /// that many arrows, whichever comes first (so with misses among them).
    /// FUTZ_DEBUG_RECORD=<size, 0–1> lets off the fireworks for a win that big.
    func debugLaunch() async {
        let env = ProcessInfo.processInfo.environment
        if let size = env["FUTZ_DEBUG_RECORD"].flatMap(Double.init) {
            Celebration.shared.beat(Record(title: "New high score", detail: "1240 points, up from 980 points. The old best stood for 3 weeks.", size: size))
            Celebration.shared.leftGame()
            return
        }
        if let arg = env["FUTZ_DEBUG_MATCH"] {
            await debugMatch(arg, env: env)
            return
        }
        if let level = env["FUTZ_DEBUG_ARROWS"] {
            let started = level != "list" ? await arrows.start(level: level) : false
            navigator.path = started ? [.arrows, .arrowsGame] : [.arrows]
            var last = -1
            for _ in 0..<(Int(env["FUTZ_DEBUG_ARROWS_TAPS"] ?? "") ?? 0) {
                // Detached: this task is cancelled once the game's on screen.
                await Task.detached { try? await Task.sleep(for: .milliseconds(700)) }.value
                guard let left = arrows.game?.arrows, let next = left.first(where: { $0.id > last }) ?? left.first else { break }
                last = next.id
                await arrows.tap(next.id)
            }
            return
        }
        if let arg = env["FUTZ_DEBUG_BUS"] {
            let started = arg == "resume" ? bus.inProgress != nil : arg == "list" ? false : await bus.start(arg)
            navigator.path = started ? [.bus, .busGame] : [.bus]
            for _ in 0..<(Int(env["FUTZ_DEBUG_BUS_MOVES"] ?? "") ?? 0) {
                guard let game = bus.game, !game.over else { break }
                let fronts = game.queues.compactMap(\.people.first)
                let heads = game.lanes.compactMap(\.first)
                guard let next = heads.first(where: { fronts.contains($0.colour) }) ?? heads.first else { break }
                await bus.send(next.id)
                await bus.settled()
            }
            return
        }
        if let level = env["FUTZ_DEBUG_HEXES"] {
            let started = level != "list" ? await hexes.start(level: level) : false
            navigator.path = started ? [.hexes, .hexesGame] : [.hexes]
            for _ in 0..<(Int(env["FUTZ_DEBUG_HEXES_MOVES"] ?? "") ?? 0) {
                // Detached: this task is cancelled once the game's on screen.
                await Task.detached { try? await Task.sleep(for: .milliseconds(1800)) }.value
                guard let game = hexes.game, !game.over else { break }
                let empty = game.stacks.indices.filter { game.stacks[$0].isEmpty }
                // Clearing first, then whatever piles on most.
                var moves: [(from: Int, to: Int, worth: Int)] = []
                for from in game.stacks.indices {
                    guard let top = game.top(from) else { continue }
                    for to in empty {
                        let gathered = game.neighbours(of: to).filter { $0 != from && game.top($0)?.colour == top.colour }
                            .reduce(0) { $0 + (game.top($1)?.run ?? 0) }
                        moves.append((from, to, gathered + (top.run + gathered >= game.clearAt ? 100 : 0)))
                    }
                }
                guard let (from, to, _) = moves.max(by: { $0.worth < $1.worth }) else { break }
                await hexes.tap(from)
                await hexes.tap(to)
            }
            if env["FUTZ_DEBUG_HEXES_PICK"] == "1", let game = hexes.game,
               let cell = game.stacks.indices.first(where: { !game.stacks[$0].isEmpty }) {
                await Task.detached { try? await Task.sleep(for: .milliseconds(1800)) }.value
                await hexes.tap(cell)
            }
            return
        }
        if let arg = env["FUTZ_DEBUG_BLOCKS"] {
            let started = arg == "new" ? await blocks.start() : false
            navigator.path = started ? [.blocks, .blocksGame] : [.blocks]
            for _ in 0..<(Int(env["FUTZ_DEBUG_BLOCKS_MOVES"] ?? "") ?? 0) {
                guard let game = blocks.game, !game.over else { break }
                // The move that clears the most lines; the first that fits if none do.
                let spots = (0..<game.size).flatMap { r in (0..<game.size).map { (r, $0) } }
                let moves = game.hand.indices.flatMap { slot -> [(Int, (Int, Int), Int)] in
                    guard let piece = game.hand[slot] else { return [] }
                    return spots.filter { game.fits(piece.shape, row: $0.0, col: $0.1) }.map { spot in
                        let lines = game.wouldClear(piece.shape, row: spot.0, col: spot.1)
                        return (slot, spot, lines.rows.count + lines.cols.count)
                    }
                }
                guard let (slot, spot, _) = moves.max(by: { $0.2 < $1.2 }) else { break }
                await blocks.place(slot: slot, row: spot.0, col: spot.1)
                if env["FUTZ_DEBUG_BLOCKS_UNTIL_CLEAR"] == "1", blocks.lastClear != nil { break }
                try? await Task.sleep(for: .milliseconds(150))
            }
            return
        }
        if let level = env["FUTZ_DEBUG_LAB"] {
            let started = level != "list" ? await lab.start(level: level) : false
            navigator.path = started ? [.lab, .labGame] : [.lab]
            for _ in 0..<(Int(env["FUTZ_DEBUG_LAB_HINTS"] ?? "") ?? 0) {
                try? await Task.sleep(for: .milliseconds(900))
                await lab.askHint()
                guard let hint = lab.hint, let from = hint.from, let to = hint.to else { break }
                await lab.tap(from)
                await lab.tap(to)
            }
            return
        }
        if let arg = env["FUTZ_DEBUG_ANAGRAM"] {
            let started = if let n = Int(arg) { await anagram.start(length: n) } else if arg != "list" { await anagram.enter(letters: arg) } else { false }
            navigator.path = started ? [.anagram, .anagramGame] : [.anagram]
            for word in (env["FUTZ_DEBUG_GUESS"] ?? "").split(separator: ",") {
                try? await Task.sleep(for: .milliseconds(600))
                await anagram.guess(String(word))
            }
            return
        }
        if let id = env["FUTZ_DEBUG_RULE"],
           let rule = sudoku.catalog?.tiers.flatMap(\.rules).first(where: { $0.id == id })?.technique {
            navigator.path = [.sudoku, .sudokuRule(rule)]
            return
        }
        guard let rule = env["FUTZ_DEBUG_SUDOKU"] else { return }
        if rule == "list" {
            navigator.path = [.sudoku]
            return
        }
        guard await sudoku.start(rule: rule) else { return }
        navigator.path = [.sudoku, .sudokuGame]
        if env["FUTZ_DEBUG_NOTES"] == "1" { await sudoku.autoNotes() }
        for _ in 0..<(Int(env["FUTZ_DEBUG_HINT"] ?? "") ?? 0) { await sudoku.askHint() }
    }
}
#endif

#if DEBUG
extension HomeView {
    /// FUTZ_DEBUG_MATCH=<game> opens Head to Head, invites the first phone
    /// found and, once it's joined, starts that game: anagram:<length>,
    /// sudoku:<rule id>, lab:<level id>, hexes:<level id> or blocks.
    /// FUTZ_DEBUG_MATCH=join accepts the first invitation instead.
    /// FUTZ_DEBUG_MATCH_SEED deals from that seed, FUTZ_DEBUG_MATCH_NAME names the phone, and FUTZ_DEBUG_MATCH_GUESS=<word,
    /// word…> then guesses those words in a match of Anagrams, a second apart,
    /// and FUTZ_DEBUG_MATCH_HINTS=<n> follows that many hints in a match of Mad Lab.
    func debugMatch(_ arg: String, env: [String: String]) async {
        // Detached: this task is cancelled once another screen's on top.
        func pause(_ ms: Int) async { await Task.detached { try? await Task.sleep(for: .milliseconds(ms)) }.value }
        if let name = env["FUTZ_DEBUG_MATCH_NAME"] { match.session.name = name }
        navigator.path = [.match]
        for _ in 0..<120 where match.opponent == nil {
            if arg == "join" {
                if match.session.invitation != nil { match.session.answer(true) }
            } else if match.session.link == .searching, let peer = match.session.nearby.first {
                match.session.invite(peer)
            }
            await pause(500)
        }
        if arg != "join" {
            let parts = arg.split(separator: ":").map(String.init)
            let level = parts.count > 1 ? parts[1] : ""
            let game: MatchGame? = switch parts.first {
            case "anagram": .anagram(length: Int(level) ?? 5)
            case "sudoku": .sudoku(rule: level, name: level)
            case "lab": .lab(level: level, name: level)
            case "hexes": .hexes(level: level, name: level)
            case "blocks": .blocks
            default: nil
            }
            await pause(1000)
            // Lose the connection just before the game's picked.
            if env["FUTZ_DEBUG_MATCH_SEVER"] != nil { match.session.debugSever() }
            if let game { await match.start(game, seed: env["FUTZ_DEBUG_MATCH_SEED"].flatMap { UInt64($0) }) }
        }
        for _ in 0..<60 where match.setup == nil { await pause(500) }
        for word in (env["FUTZ_DEBUG_MATCH_GUESS"] ?? "").split(separator: ",") {
            await pause(1000)
            await match.anagram.guess(String(word))
        }
        for _ in 0..<(Int(env["FUTZ_DEBUG_MATCH_HINTS"] ?? "") ?? 0) {
            await pause(1200)
            await match.lab.askHint()
            guard let hint = match.lab.hint, let from = hint.from, let to = hint.to else { break }
            await match.lab.tap(from)
            await match.lab.tap(to)
        }
    }
}
#endif

/// "Futz", the proverb, and an hourglass turning over: time, well wasted.
private struct WorkshopHeader: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "hourglass")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Workshop.brass)
                .symbolEffect(.rotate, options: .repeat(.periodic(delay: 4)))
                .accessibilityHidden(true)
            Text("Futz")
                .font(Workshop.didot(64, bold: true))
                .foregroundStyle(LinearGradient(colors: [Workshop.ash, Workshop.flame], startPoint: .top, endPoint: .bottom))
                .shadow(color: Workshop.ember.opacity(0.45), radius: 14)
                .accessibilityAddTraits(.isHeader)
            Text("Idle hands are the devil's workshop.")
                .font(Workshop.didot(17, italic: true))
                .foregroundStyle(Workshop.ash.opacity(0.85))
            Text("So keep them busy.")
                .font(.caption.smallCaps())
                .tracking(1.5)
                .foregroundStyle(Workshop.smoke)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }
}

/// A game, as a tag on the workbench: its own icon and colour (each game
/// has its own look inside), on charred wood with a brass edge.
private struct GameCard: View {
    let entry: GameEntry
    var badge: String?

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: entry.systemImage)
                .font(.system(size: 30))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(entry.tint.gradient, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Workshop.brass.opacity(0.35), lineWidth: 1))
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.name)
                    .font(Workshop.didot(24, bold: true))
                    .foregroundStyle(Workshop.ash)
                if let badge {
                    Label(badge, systemImage: "flame.fill")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Workshop.ember.opacity(0.18), in: Capsule())
                        .foregroundStyle(Workshop.flame)
                }
                Text(entry.blurb)
                    .font(.subheadline)
                    .foregroundStyle(Workshop.smoke)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(Workshop.brass.opacity(0.7))
        }
        .padding()
        .frame(maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 18)
                .fill(LinearGradient(colors: [Workshop.char.opacity(0.92), Workshop.soot.opacity(0.92)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Workshop.brass.opacity(0.3), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 8, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 18))
    }
}
