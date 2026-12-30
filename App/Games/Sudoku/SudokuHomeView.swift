import SwiftUI

/// Sudoku's front page: carry on, type in a puzzle, or pick a rule and get a
/// puzzle that needs it. Rules are grouped by tier, easiest first.
struct SudokuHomeView: View {
    @Bindable var store: SudokuStore
    @Bindable var navigator: Navigator
    @State private var pendingRule: SudokuCatalog.Rule?

    var body: some View {
        RoomReader { room in list(room) }
    }

    private func list(_ room: Room) -> some View {
        List {
            Section {
                VStack(spacing: 4) {
                    Text("x² − 45x + ∑ = ?")
                        .font(Chalk.font(28, weight: .bold))
                        .foregroundStyle(Chalk.white)
                        .accessibilityHidden(true)
                    Text("Think it through. Wild hair optional.")
                        .font(Chalk.font(16, weight: .light))
                        .foregroundStyle(Chalk.yellow)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }

            if let game = store.inProgress {
                Section {
                    Button {
                        navigator.path.append(.sudokuGame)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Back to the blackboard").font(Chalk.font(18, weight: .bold)).foregroundStyle(Chalk.yellow)
                                Text("\(game.technique?.name ?? "Your puzzle") · \(formatDuration(store.elapsed()))")
                                    .font(Chalk.font(14, weight: .light))
                                    .foregroundStyle(Chalk.white.opacity(0.75))
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill").font(.title).foregroundStyle(.tint)
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Chalk.yellow.opacity(0.1))
                }
            }

            Section {
                NavigationLink(value: Route.sudokuEnter) {
                    Label("Bring your own problem", systemImage: "square.and.pencil")
                        .font(Chalk.font(17))
                }
                .listRowBackground(Chalk.white.opacity(0.06))
            } footer: {
                Text("Type, paste or scan one from a newspaper or a book. Futz works out which rules it needs, and hints the same way.")
                    .font(Chalk.font(13, weight: .light))
            }

            Section {
                NavigationLink(value: Route.history(.sudoku)) {
                    Label("Past games", systemImage: "chart.xyaxis.line")
                        .font(Chalk.font(17))
                }
                .listRowBackground(Chalk.white.opacity(0.06))
            }

            if let catalog = store.catalog {
                ForEach(catalog.tiers) { tier in
                    Section {
                        ForEach(tier.rules) { rule in
                            RuleRow(rule: rule, onInfo: { navigator.path.append(.sudokuRule(rule.technique)) }) {
                                if store.inProgress != nil {
                                    pendingRule = rule
                                } else {
                                    start(rule)
                                }
                            }
                        }
                    } header: {
                        Text("§\(tierNumber(tier, in: catalog))  \(tier.name)")
                            .font(Chalk.font(17, weight: .bold))
                            .foregroundStyle(Chalk.yellow)
                            .textCase(nil)
                    } footer: {
                        Text(tier.blurb).font(Chalk.font(13, weight: .light))
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        // The same column as the other games' front pages.
        .contentMargins(.horizontal, room.size.width > 720 ? (room.size.width - 680) / 2 : nil, for: .scrollContent)
        .navigationTitle("Sudoku")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Sudoku").font(Chalk.font(20, weight: .bold)).foregroundStyle(Chalk.white)
            }
        }
        .scrollContentBackground(.hidden)
        .blackboardScreen()
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().controlSize(.large) } }
        .task { await store.load() }
        .confirmationDialog("Start a new puzzle?", isPresented: Binding(get: { pendingRule != nil }, set: { if !$0 { pendingRule = nil } }),
                            titleVisibility: .visible, presenting: pendingRule) { rule in
            Button("Start \(rule.technique.name)", role: .destructive) { start(rule) }
        } message: { _ in
            Text("The puzzle you're part-way through will be lost.")
        }
    }

    private func tierNumber(_ tier: SudokuCatalog.Tier, in catalog: SudokuCatalog) -> Int {
        (catalog.tiers.firstIndex { $0.id == tier.id } ?? 0) + 1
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
                    Text(rule.technique.name).font(Chalk.font(17, weight: .bold)).foregroundStyle(Chalk.white)
                    Text(rule.technique.summary)
                        .font(Chalk.font(13, weight: .light))
                        .foregroundStyle(Chalk.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                    if rule.solved > 0 {
                        Text(stats)
                            .font(Chalk.font(12).monospacedDigit())
                            .foregroundStyle(Chalk.blue)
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
        .listRowBackground(Chalk.white.opacity(0.06))
    }

    private var stats: String {
        var parts = ["\(rule.solved) solved"]
        if rule.clean > 0 { parts.append("\(rule.clean) without hints") }
        if let best = rule.bestSeconds { parts.append("best \(formatDuration(best))") }
        return parts.joined(separator: " · ")
    }
}
