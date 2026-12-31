import SwiftUI

/// Playing a puzzle: the board, the hint card, the controls and the pad.
struct SudokuGameView: View {
    @Bindable var store: SudokuStore
    var onAnother: (String) -> Void = { _ in }
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inMatch) private var inMatch
    @State private var ruleShown: RuleInfo?
    @State private var confirmAbandon = false

    var body: some View {
        Group {
            if let game = store.game {
                content(game)
            } else {
                ContentUnavailableView("No puzzle", systemImage: "square.grid.3x3")
            }
        }
        .blackboardScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { header }
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
        .sheet(item: $ruleShown) { RuleSheet(rule: $0, service: store.service) }
        .confirmationDialog("Give up on this puzzle?", isPresented: $confirmAbandon, titleVisibility: .visible) {
            Button("Give Up", role: .destructive) {
                Task {
                    await store.abandon()
                    dismiss()
                }
            }
        }
        .onAppear { store.resumeClock() }
        .onDisappear {
            // Or it would go off again on the way back in.
            store.blast = nil
            Task { await store.pauseClock() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.resumeClock() } else { Task { await store.pauseClock() } }
        }
    }

    private func content(_ game: SudokuGame) -> some View {
        RoomReader { room in
            let layout = room.layout(spacing: 12)
            layout {
                board(game)
                    .layoutPriority(1)
                panel(game, room)
                    .frame(maxWidth: room.wide ? 400 : .infinity)
                    .padding(.vertical, room.wide ? 12 : 0)
            }
            .padding(.trailing, room.wide ? 12 : 0)
        }
        .animation(.snappy(duration: 0.2), value: store.hintLevel)
    }

    private func board(_ game: SudokuGame) -> some View {
        BoardView(cells: game.cells, selected: store.selected, focusDigit: store.focusDigit,
                  hintCells: store.hintCells, blast: store.blast) { store.select($0) }
            .sensoryFeedback(.error, trigger: store.blast) { _, new in new != nil }
            .onChange(of: store.blast) { _, new in
                if let new { AccessibilityNotification.Announcement("\(new.digit) clashes, so the note's gone").post() }
            }
            .padding(.horizontal, 8)
    }

    /// Everything but the board: under it, or beside it on a wide screen.
    private func panel(_ game: SudokuGame, _ room: Room) -> some View {
        VStack(spacing: 12) {
            if game.solved {
                SolvedCard(game: game, onAnother: inMatch ? nil : game.technique.map { rule in { onAnother(rule.id) } },
                           onDone: inMatch ? nil : { dismiss() })
                    .theEnd()
                    .padding(.horizontal)
                Spacer(minLength: 0)
            } else {
                hintArea
                    .padding(.horizontal)
                Spacer(minLength: 0)
                controls(game)
                    .padding(.horizontal)
                NumberPad(remaining: game.remaining, notesMode: store.notesMode, square: room.wide) { d in
                    Task { await store.digit(d) }
                }
                .padding(.horizontal, 8)
                ChalkTray()
                    .padding(.bottom, 4)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            Text(store.game?.technique?.name ?? "Beyond the rules")
                .font(Chalk.font(18, weight: .bold))
                .foregroundStyle(Chalk.white)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 6) {
                    Text(formatDuration(store.elapsed(at: context.date)))
                    if let hints = store.game?.hints, hints > 0 {
                        Text("· \(hints) hint\(hints == 1 ? "" : "s")")
                    }
                }
                .font(Chalk.font(13, weight: .light).monospacedDigit())
                .foregroundStyle(Chalk.white.opacity(0.7))
            }
        }
    }

    private var menu: some View {
        Menu {
            if let rule = store.game?.technique {
                Button("About \(rule.name)", systemImage: "book") { ruleShown = rule }
            }
            Button("Fill In All Notes", systemImage: "square.grid.3x3.topleft.filled") {
                Task { await store.autoNotes() }
            }
            .disabled(store.game?.solved != false)
            if !inMatch {
                Button("Give Up", systemImage: "flag", role: .destructive) { confirmAbandon = true }
                    .disabled(store.game?.solved != false)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    @ViewBuilder
    private var hintArea: some View {
        if let hint = store.hint {
            HintCard(hint: hint, level: store.hintLevel,
                     onMore: { store.revealMore() },
                     onRule: { ruleShown = hint.technique },
                     onClose: { store.clearHint() })
                .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }

    private func controls(_ game: SudokuGame) -> some View {
        HStack {
            ControlButton(title: "Undo", systemImage: "arrow.uturn.backward", enabled: game.canUndo) {
                Task { await store.undo() }
            }
            ControlButton(title: "Restart", systemImage: "arrow.counterclockwise", enabled: game.canRestart) {
                Task { await store.restart() }
            }
            ControlButton(title: "Erase", systemImage: "eraser", enabled: store.selected != nil) {
                Task { await store.erase() }
            }
            ControlButton(title: store.notesMode ? "Notes On" : "Notes", systemImage: store.notesMode ? "pencil.circle.fill" : "pencil.circle",
                          enabled: true, highlighted: store.notesMode) {
                store.notesMode.toggle()
            }
            ControlButton(title: "Hint", systemImage: store.hint == nil ? "lightbulb" : "lightbulb.fill", enabled: true) {
                Task { await store.askHint() }
            }
        }
    }
}

private struct ControlButton: View {
    let title: String
    let systemImage: String
    var enabled: Bool
    var highlighted = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.title2)
                Text(title).font(Chalk.font(12))
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(highlighted ? Chalk.yellow : Chalk.white)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}

/// A hint, revealed a level at a time: the rule, then where, then which digits.
struct HintCard: View {
    let hint: SudokuHint
    let level: Int
    var onMore: () -> Void
    var onRule: () -> Void
    var onClose: () -> Void

    var body: some View {
        StickyNote(color: isMistake ? Chalk.pinkNote : Chalk.note, tilt: isMistake ? 1 : -1.2) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: icon)
                    Text(hint.title).font(Chalk.pen(19, bold: true))
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(Chalk.ink.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close hint")
                }
                Text(hint.message).font(Chalk.pen(16))
                if level >= 2, !hint.location.isEmpty {
                    Label(hint.location, systemImage: "scope").font(Chalk.pen(16, bold: true))
                }
                if level >= 3, let digits = hint.digitsText {
                    Label(digits, systemImage: "number").font(Chalk.pen(16, bold: true))
                }
                HStack(spacing: 16) {
                    if level < hint.levels {
                        Button(level == 1 ? "Where?" : "Which digit?", action: onMore)
                            .font(Chalk.pen(16, bold: true))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3)
                            .overlay(Capsule().stroke(Chalk.ink.opacity(0.7), lineWidth: 1.2))
                    }
                    if hint.technique != nil {
                        Button("How it works", action: onRule)
                            .font(Chalk.pen(16))
                            .underline()
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var isMistake: Bool { hint.kind == "mistake" || hint.kind == "wrong_note" }

    private var icon: String {
        switch hint.kind {
        case "mistake", "wrong_note": "exclamationmark.triangle.fill"
        case "stuck": "questionmark.circle.fill"
        default: "lightbulb.fill"
        }
    }

}

private struct SolvedCard: View {
    let game: SudokuGame
    var onAnother: (() -> Void)?
    var onDone: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Q.E.D.")
                    .font(Chalk.font(40, weight: .bold))
                    .foregroundStyle(Chalk.yellow)
                    .overlay(alignment: .bottom) {
                        // Underlined twice, with feeling.
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: 2)); p.addQuadCurve(to: CGPoint(x: 120, y: 0), control: CGPoint(x: 60, y: 6))
                            p.move(to: CGPoint(x: 6, y: 8)); p.addQuadCurve(to: CGPoint(x: 112, y: 7), control: CGPoint(x: 60, y: 12))
                        }
                        .stroke(Chalk.yellow.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 120, height: 12)
                        .offset(y: 10)
                    }
                Text("∎").font(Chalk.font(30)).foregroundStyle(Chalk.white)
            }
            .accessibilityLabel("Solved")
            Text("\(formatDuration(game.elapsed)) · \(game.hints == 0 ? "no hints" : "\(game.hints) hint\(game.hints == 1 ? "" : "s")")")
                .font(Chalk.font(16).monospacedDigit())
                .foregroundStyle(Chalk.white.opacity(0.8))
                .padding(.top, 6)
            if !game.uses.isEmpty {
                Text("Rules this proof needed").font(Chalk.font(15, weight: .bold)).foregroundStyle(Chalk.blue)
                FlowUses(uses: game.uses)
            }
            HStack {
                if let onAnother, let rule = game.technique {
                    Button("Another \(rule.name)", action: onAnother).buttonStyle(ChalkButtonStyle())
                }
                if let onDone {
                    Button("Done", action: onDone).buttonStyle(ChalkButtonStyle(prominent: false))
                }
            }
            .padding(.top, 4)
            PastGamesLink(game: .sudoku)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Hidden Single ×24 · Pointing ×3 · X-Wing ×1", wrapped.
struct FlowUses: View {
    let uses: [RuleUse]

    var body: some View {
        Text(uses.map { "\($0.technique.name) ×\($0.count)" }.joined(separator: "  ·  "))
            .font(Chalk.font(14, weight: .light))
            .foregroundStyle(Chalk.white.opacity(0.75))
            .fixedSize(horizontal: false, vertical: true)
    }
}
