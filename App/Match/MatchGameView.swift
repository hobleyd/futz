import SwiftUI

/// A match in play: the game's own screen, under a bar with the other
/// player, the clock and, once it's decided, who won.
struct MatchGameView: View {
    let match: MatchCoordinator
    @Bindable var navigator: Navigator

    var body: some View {
        Group {
            if let setup = match.setup {
                game(setup.game)
                    .environment(\.inMatch, true)
                    .id(setup.id)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        MatchBar(match: match, setup: setup, onLobby: toLobby, onLeave: leave)
                    }
                    .modifier(Watch(match: match, game: setup.game))
            } else {
                ContentUnavailableView("No match", systemImage: "person.2")
            }
        }
        .navigationBarBackButtonHidden(true)
        // The host went back to pick another: so does this phone.
        .onChange(of: match.setup == nil) { _, none in
            if none, navigator.path.last == .matchGame { navigator.path.removeLast() }
        }
    }

    @ViewBuilder
    private func game(_ game: MatchGame) -> some View {
        switch game {
        case .anagram: AnagramGameView(store: match.anagram)
        case .sudoku: SudokuGameView(store: match.sudoku)
        case .lab: LabGameView(store: match.lab)
        case .blocks: BlocksGameView(store: match.blocks)
        case .hexes: HexesGameView(store: match.hexes)
        }
    }

    private func toLobby() {
        match.backToLobby()
        if navigator.path.last == .matchGame { navigator.path.removeLast() }
    }

    private func leave() {
        navigator.path = []
    }
}

/// Watches this player's game: says when it's finished, and how it's going.
private struct Watch: ViewModifier {
    let match: MatchCoordinator
    let game: MatchGame

    func body(content: Content) -> some View {
        switch game {
        case .anagram:
            content
        case .sudoku:
            content
                .onChange(of: match.sudoku.game?.solved) { _, solved in if solved == true { match.finished(solved: true) } }
                .onChange(of: match.sudoku.game?.cells.filter { $0.value != 0 }.count) { _, filled in
                    if let filled { match.report("\(filled) of 81 filled") }
                }
        case .lab:
            content
                .onChange(of: match.lab.game?.solved) { _, solved in if solved == true { match.finished(solved: true) } }
                .onChange(of: match.lab.game?.complete.filter { $0 }.count) { _, sealed in
                    if let sealed, let game = match.lab.game { match.report("\(sealed) of \(game.level.colours) sorted") }
                }
        case .hexes:
            content
                .onChange(of: match.hexes.game?.over) { _, over in
                    if over == true, let game = match.hexes.game { match.finished(solved: game.cleared, score: game.score) }
                }
                .onChange(of: match.hexes.game?.score) { _, score in
                    if let score, let game = match.hexes.game { match.report("\(score) of \(game.total) flown") }
                }
        case .blocks:
            content
                .onChange(of: match.blocks.game?.over) { _, over in
                    if over == true, let game = match.blocks.game { match.finished(solved: true, score: game.score) }
                }
                .onChange(of: match.blocks.game?.score) { _, score in
                    if let score { match.report("Score \(score)") }
                }
        }
    }
}

/// Above the game: who you're playing and how they're doing, the clock, and
/// a way to give up. Once it's decided, who won and what next.
struct MatchBar: View {
    /// What the bar takes from the game's screen, before it's decided.
    static let height: CGFloat = 58

    let match: MatchCoordinator
    let setup: MatchSetup
    var onLobby: () -> Void
    var onLeave: () -> Void
    @State private var confirmGiveUp = false

    var body: some View {
        VStack(spacing: 0) {
            if let verdict = match.verdict {
                result(verdict)
            } else {
                playing
            }
        }
        // Not up under the navigation bar: the game's title shows there.
        .background(.ultraThinMaterial, ignoresSafeAreaEdges: [])
        .overlay(alignment: .bottom) { Rectangle().fill(.separator).frame(height: 0.5) }
        .environment(\.colorScheme, .dark)
        .background(Workshop.soot.opacity(0.85), ignoresSafeAreaEdges: [])
        .animation(.snappy, value: match.verdict)
        .sensoryFeedback(trigger: match.verdict) { _, new in
            switch new {
            case .won: .success
            case .lost: .error
            case .draw: .warning
            case nil: nil
            }
        }
        .confirmationDialog(giveUpTitle, isPresented: $confirmGiveUp, titleVisibility: .visible) {
            Button(giveUpTitle, role: .destructive) { giveUp() }
        } message: {
            Text(giveUpMessage)
        }
    }

    private var playing: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 28))
                .foregroundStyle(Workshop.flame)
            VStack(alignment: .leading, spacing: 1) {
                Text(match.opponentName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Workshop.ash)
                    .lineLimit(1)
                Text(theirLine)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Workshop.smoke)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 4)
            if setup.game.scoring == .race, let start = match.startedAt {
                // The match clock: from the start, on each phone.
                TimelineView(.periodic(from: start, by: 1)) { context in
                    Text(formatDuration(context.date.timeIntervalSince(start)))
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Workshop.ash)
                }
            }
            if !match.myGameOver {
                Button(giveUpTitle) { confirmGiveUp = true }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(Workshop.brass)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: Self.height)
    }

    private func result(_ verdict: MatchVerdict) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon(verdict))
                    .font(.title2)
                    .foregroundStyle(tint(verdict))
                VStack(alignment: .leading, spacing: 1) {
                    Text(verdict.headline)
                        .font(Workshop.didot(22, bold: true))
                        .foregroundStyle(Workshop.ash)
                    Text(verdict.detail)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Workshop.smoke)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            HStack {
                if match.opponentLeft {
                    Text("\(match.opponentName) has gone.")
                        .font(.footnote)
                        .foregroundStyle(Workshop.smoke)
                } else if match.isHost {
                    Button("Next Game", systemImage: "arrow.trianglehead.2.clockwise", action: onLobby)
                        .buttonStyle(.borderedProminent)
                        .tint(Workshop.ember)
                } else {
                    Text("\(match.opponentName) picks the next game.")
                        .font(.footnote)
                        .foregroundStyle(Workshop.smoke)
                }
                Spacer()
                Button("Leave", action: onLeave)
                    .buttonStyle(.bordered)
                    .tint(Workshop.brass)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    /// The other player's side of things.
    private var theirLine: String {
        if match.opponentLeft { return "Left the match" }
        if let theirs = match.theirs {
            if setup.game.scoring == .points, let score = theirs.score { return "Out of room · \(score)" }
            return theirs.solved ? "Finished in \(formatDuration(theirs.seconds))" : "Gave up"
        }
        if setup.game.scoring == .words, let game = match.anagram.game {
            return "\(game.opponentScore) points · you \(game.score)"
        }
        if match.mine?.solved == false { return "Still going · you gave up" }
        return match.theirStatus ?? "Playing"
    }

    private var giveUpTitle: String {
        switch setup.game.scoring {
        case .race: "Give Up"
        case .points: "End Game"
        case .words: "End the Match"
        }
    }

    private var giveUpMessage: String {
        switch setup.game.scoring {
        case .race: "\(match.opponentName) wins if they finish."
        case .points: "Your score so far stands against \(match.opponentName)'s."
        case .words: "That shows every word and ends the match for you both. The higher score wins."
        }
    }

    private func giveUp() {
        switch setup.game {
        case .anagram: Task { await match.anagram.giveUp() }
        case .blocks: match.finished(solved: true, score: match.blocks.game?.score ?? 0)
        case .hexes: match.finished(solved: false, score: match.hexes.game?.score)
        case .sudoku, .lab: match.finished(solved: false)
        }
    }

    private func icon(_ verdict: MatchVerdict) -> String {
        switch verdict {
        case .won: "trophy.fill"
        case .lost: "flag.fill"
        case .draw: "equal.circle.fill"
        }
    }

    private func tint(_ verdict: MatchVerdict) -> Color {
        switch verdict {
        case .won: Workshop.flame
        case .lost: Workshop.smoke
        case .draw: Workshop.brass
        }
    }
}
