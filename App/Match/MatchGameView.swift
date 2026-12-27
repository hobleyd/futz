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

/// Watches this player's game: says how far they've got after every move,
/// and when it's finished.
private struct Watch: ViewModifier {
    let match: MatchCoordinator
    let game: MatchGame

    func body(content: Content) -> some View {
        content
            .onChange(of: match.liveProgress, initial: true) { _, progress in
                if let progress { match.report(progress) }
            }
            .onChange(of: match.liveBoard, initial: true) { _, board in
                if let board { match.show(board) }
            }
            .modifier(Finish(match: match, game: game))
    }
}

/// Says when this player's game is finished: solved, or out of moves.
private struct Finish: ViewModifier {
    let match: MatchCoordinator
    let game: MatchGame

    func body(content: Content) -> some View {
        switch game {
        case .anagram:
            content
        case .sudoku:
            content.onChange(of: match.sudoku.game?.solved) { _, solved in if solved == true { match.finished(solved: true) } }
        case .lab:
            content.onChange(of: match.lab.game?.solved) { _, solved in if solved == true { match.finished(solved: true) } }
        case .hexes:
            content.onChange(of: match.hexes.game?.over) { _, over in
                if over == true, let game = match.hexes.game { match.finished(solved: game.cleared, score: game.score) }
            }
        case .blocks:
            content.onChange(of: match.blocks.game?.over) { _, over in
                if over == true, let game = match.blocks.game { match.finished(solved: true, score: game.score) }
            }
        }
    }
}

/// Above the game: who you're playing and how they're doing, the clock, and
/// a way to give up. Once it's decided, who won and what next.
struct MatchBar: View {
    /// What the bar takes from the game's screen, before it's decided.
    static let height: CGFloat = 92

    let match: MatchCoordinator
    let setup: MatchSetup
    var onLobby: () -> Void
    var onLeave: () -> Void
    @State private var confirmGiveUp = false
    /// Who's just taken the lead, shown for a moment.
    @State private var lead: MatchLanes.Leader?
    /// Showing the other player's board big.
    @State private var peeking = false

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
        .animation(.snappy, value: lead)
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
        let lanes = match.lanes
        return HStack(spacing: 10) {
            if let board = match.theirBoard {
                Button { peeking = true } label: {
                    MiniBoard(board: board)
                        .padding(4)
                        .frame(width: 72, height: Self.height - 16)
                        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Workshop.brass.opacity(0.4), lineWidth: 0.75))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(match.opponentName)'s board")
                .accessibilityHint("Shows it bigger")
            }
            lanesColumn(lanes)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(height: Self.height)
        .sheet(isPresented: $peeking) {
            PeekSheet(match: match)
                .presentationDetents([.medium])
                .presentationBackground(Workshop.soot)
        }
    }

    private func lanesColumn(_ lanes: MatchLanes) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                headline
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                        .controlSize(.small)
                        .tint(Workshop.brass)
                }
            }
            RaceLane(name: "You", lane: lanes.mine, tint: Workshop.flame, leading: lanes.leader == .me)
            RaceLane(name: match.opponentName, lane: lanes.theirs, tint: Library.rival.mix(with: .white, by: 0.35),
                     leading: lanes.leader == .them)
        }
        .onChange(of: lanes.leader) { _, now in
            guard now != .level else { return }
            lead = now
        }
        .task(id: lead) {
            guard lead != nil else { return }
            // Cancelled by the next change of lead, which this mustn't hide.
            do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
            lead = nil
        }
        .sensoryFeedback(trigger: lead) { _, now in
            switch now {
            case .me: .impact(weight: .medium)
            case .them: .warning
            default: nil
            }
        }
    }

    /// Who's playing, or for a moment, who's just taken the lead.
    @ViewBuilder
    private var headline: some View {
        if let lead {
            Label(lead == .me ? "You're ahead!" : "\(match.opponentName) takes the lead!",
                  systemImage: lead == .me ? "flame.fill" : "exclamationmark.circle.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(lead == .me ? Workshop.flame : Workshop.ash)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .transition(.push(from: .bottom))
        } else {
            Text("You v \(match.opponentName)")
                .font(Workshop.didot(17, bold: true))
                .foregroundStyle(Workshop.ash)
                .lineLimit(1)
                .transition(.push(from: .bottom))
        }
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

/// One player's lane: their name, a bar as full as they are far, and a few
/// words on it.
private struct RaceLane: View {
    let name: String
    let lane: MatchLanes.Lane
    let tint: Color
    let leading: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.caption.weight(leading ? .bold : .medium))
                .foregroundStyle(Workshop.ash)
                .lineLimit(1)
                .frame(width: 52, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule()
                        .fill(tint.gradient)
                        .frame(width: max(lane.fill > 0 ? 8 : 0, geo.size.width * lane.fill))
                        .shadow(color: leading ? tint.opacity(0.7) : .clear, radius: 4)
                }
            }
            .frame(height: 8)
            .animation(.spring(duration: 0.5, bounce: 0.2), value: lane.fill)
            Text(lane.text)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Workshop.smoke)
                .lineLimit(1)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.8)
                .frame(width: 88, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(name): \(lane.text)\(leading ? ", ahead" : "")")
    }
}

/// The other player's board, big, as it changes.
private struct PeekSheet: View {
    let match: MatchCoordinator

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("\(match.opponentName)'s board")
                    .font(Workshop.didot(22, bold: true))
                Spacer()
                Text(match.lanes.theirs.text)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Workshop.smoke)
                    .contentTransition(.numericText())
            }
            if let board = match.theirBoard {
                MiniBoard(board: board)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .animation(.snappy, value: board)
            }
        }
        .foregroundStyle(Workshop.ash)
        .padding(20)
        .environment(\.colorScheme, .dark)
    }
}
