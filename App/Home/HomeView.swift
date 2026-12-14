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
}

/// A game on the home screen.
private struct GameEntry: Identifiable {
    let id: Route
    let name: String
    let blurb: String
    let systemImage: String
    let tint: Color
}

/// The list of games. Each new game adds an entry and its routes.
struct HomeView: View {
    @Bindable var navigator: Navigator
    let sudoku: SudokuStore
    let anagram: AnagramStore
    let lab: LabStore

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
    ].sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    private func inProgress(_ route: Route) -> Bool {
        switch route {
        case .sudoku: sudoku.inProgress != nil
        case .anagram: anagram.inProgress != nil
        case .lab: lab.inProgress != nil
        default: false
        }
    }

    var body: some View {
        NavigationStack(path: $navigator.path) {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(games) { game in
                        NavigationLink(value: game.id) {
                            GameCard(entry: game, badge: inProgress(game.id) ? "In progress" : nil)
                        }
                        .buttonStyle(.plain)
                    }
                    Text("More games to come.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                }
                .padding()
            }
            .navigationTitle("Futz")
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
                }
            }
            .task {
                async let s: Void = sudoku.load()
                async let a: Void = anagram.load()
                async let l: Void = lab.load()
                _ = await (s, a, l)
                #if DEBUG
                await debugLaunch()
                #endif
            }
        }
        .alert("Something went wrong", isPresented: Binding(get: { error != nil }, set: { if !$0 { sudoku.error = nil; anagram.error = nil; lab.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error ?? "")
        }
    }

    private var error: String? {
        sudoku.error ?? anagram.error ?? lab.error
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
    func debugLaunch() async {
        let env = ProcessInfo.processInfo.environment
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
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(entry.name).font(.title3.bold())
                    if let badge {
                        Text(badge)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(entry.tint.opacity(0.15), in: Capsule())
                            .foregroundStyle(entry.tint)
                    }
                }
                Text(entry.blurb)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}
