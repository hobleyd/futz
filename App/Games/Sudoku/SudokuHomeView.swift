import SwiftUI

/// Sudoku's front page: carry on, type in a puzzle, or pick a rule and get a
/// puzzle that needs it. Rules are grouped by tier, easiest first.
struct SudokuHomeView: View {
    @Bindable var store: SudokuStore
    @Bindable var navigator: Navigator
    @State private var ruleShown: RuleInfo?
    @State private var pendingRule: SudokuCatalog.Rule?

    var body: some View {
        List {
            if let game = store.inProgress {
                Section {
                    Button {
                        navigator.path.append(.sudokuGame)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Continue").font(.headline)
                                Text("\(game.technique?.name ?? "Your puzzle") · \(formatDuration(store.elapsed()))")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill").font(.title).foregroundStyle(.tint)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            Section {
                NavigationLink(value: Route.sudokuEnter) {
                    Label("Enter, paste or scan a puzzle", systemImage: "square.and.pencil")
                }
            } footer: {
                Text("From a newspaper or a book: Futz works out which rules it needs, and hints the same way.")
            }

            if let catalog = store.catalog {
                ForEach(catalog.tiers) { tier in
                    Section {
                        ForEach(tier.rules) { rule in
                            RuleRow(rule: rule, onInfo: { ruleShown = rule.technique }) {
                                if store.inProgress != nil {
                                    pendingRule = rule
                                } else {
                                    start(rule)
                                }
                            }
                        }
                    } header: {
                        Text(tier.name)
                    } footer: {
                        Text(tier.blurb)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Sudoku")
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().controlSize(.large) } }
        .task { await store.load() }
        .sheet(item: $ruleShown) { RuleView(rule: $0) }
        .confirmationDialog("Start a new puzzle?", isPresented: Binding(get: { pendingRule != nil }, set: { if !$0 { pendingRule = nil } }),
                            titleVisibility: .visible, presenting: pendingRule) { rule in
            Button("Start \(rule.technique.name)", role: .destructive) { start(rule) }
        } message: { _ in
            Text("The puzzle you're part-way through will be lost.")
        }
    }

    private func start(_ rule: SudokuCatalog.Rule) {
        Task {
            if await store.start(rule: rule.id) {
                navigator.path.append(.sudokuGame)
            }
        }
    }
}

private struct RuleRow: View {
    let rule: SudokuCatalog.Rule
    var onInfo: () -> Void
    var onPlay: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onPlay) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(rule.technique.name).font(.body.weight(.medium))
                    Text(rule.technique.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if rule.solved > 0 {
                        Text(stats)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.tint)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Starts a puzzle that needs \(rule.technique.name)")

            Button(action: onInfo) {
                Image(systemName: "info.circle")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("About \(rule.technique.name)")
        }
    }

    private var stats: String {
        var parts = ["\(rule.solved) solved"]
        if rule.clean > 0 { parts.append("\(rule.clean) without hints") }
        if let best = rule.bestSeconds { parts.append("best \(formatDuration(best))") }
        return parts.joined(separator: " · ")
    }
}
