import SwiftUI

/// Playing a puzzle: the board, the hint card, the controls and the pad.
struct SudokuGameView: View {
    @Bindable var store: SudokuStore
    var onAnother: (String) -> Void = { _ in }
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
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
        .onDisappear { Task { await store.pauseClock() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.resumeClock() } else { Task { await store.pauseClock() } }
        }
    }

    private func content(_ game: SudokuGame) -> some View {
        VStack(spacing: 12) {
            BoardView(cells: game.cells, selected: store.selected, focusDigit: store.focusDigit,
                      hintCells: store.hintCells) { store.select($0) }
                .padding(.horizontal, 8)

            if game.solved {
                SolvedCard(game: game, onAnother: game.technique.map { rule in { onAnother(rule.id) } },
                           onDone: { dismiss() })
                    .padding(.horizontal)
                Spacer(minLength: 0)
            } else {
                hintArea
                    .padding(.horizontal)
                Spacer(minLength: 0)
                controls(game)
                    .padding(.horizontal)
                NumberPad(remaining: game.remaining, notesMode: store.notesMode) { d in
                    Task { await store.digit(d) }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        }
        .animation(.snappy(duration: 0.2), value: store.hintLevel)
    }

    private var header: some View {
        VStack(spacing: 0) {
            Text(store.game?.technique?.name ?? "Beyond the rules")
                .font(.headline)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 6) {
                    Text(formatDuration(store.elapsed(at: context.date)))
                    if let hints = store.game?.hints, hints > 0 {
                        Text("· \(hints) hint\(hints == 1 ? "" : "s")")
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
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
            Button("Give Up", systemImage: "flag", role: .destructive) { confirmAbandon = true }
                .disabled(store.game?.solved != false)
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
                Text(title).font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(highlighted ? Color.accentColor : Color.primary)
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: icon).foregroundStyle(tint)
                Text(hint.title).font(.headline)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close hint")
            }
            Text(hint.message).font(.subheadline)
            if level >= 2, !hint.location.isEmpty {
                Label(hint.location, systemImage: "scope").font(.subheadline.weight(.medium))
            }
            if level >= 3, let digits = hint.digitsText {
                Label(digits, systemImage: "number").font(.subheadline.weight(.medium))
            }
            HStack {
                if level < hint.levels {
                    Button(level == 1 ? "Where?" : "Which digit?", action: onMore)
                        .buttonStyle(.bordered)
                }
                if hint.technique != nil {
                    Button("How it works", action: onRule)
                        .buttonStyle(.borderless)
                }
            }
            .font(.subheadline)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
    }

    private var icon: String {
        switch hint.kind {
        case "mistake", "wrong_note": "exclamationmark.triangle.fill"
        case "stuck": "questionmark.circle.fill"
        default: "lightbulb.fill"
        }
    }

    private var tint: Color {
        hint.kind == "mistake" || hint.kind == "wrong_note" ? .red : .orange
    }
}

private struct SolvedCard: View {
    let game: SudokuGame
    var onAnother: (() -> Void)?
    var onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Solved", systemImage: "checkmark.seal.fill")
                .font(.title2.bold())
                .foregroundStyle(.green)
            Text("\(formatDuration(game.elapsed)) · \(game.hints == 0 ? "no hints" : "\(game.hints) hint\(game.hints == 1 ? "" : "s")")")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            if !game.uses.isEmpty {
                Text("Rules this puzzle needed").font(.subheadline.weight(.semibold))
                FlowUses(uses: game.uses)
            }
            HStack {
                if let onAnother, let rule = game.technique {
                    Button("Another \(rule.name)", action: onAnother).buttonStyle(.borderedProminent)
                }
                Button("Done", action: onDone).buttonStyle(.bordered)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// "Hidden Single ×24 · Pointing ×3 · X-Wing ×1", wrapped.
struct FlowUses: View {
    let uses: [RuleUse]

    var body: some View {
        Text(uses.map { "\($0.technique.name) ×\($0.count)" }.joined(separator: "  ·  "))
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
