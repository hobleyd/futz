import SwiftUI

/// Mad Lab's front page: carry on, or pick a level.
struct LabHomeView: View {
    @Bindable var store: LabStore
    @Bindable var navigator: Navigator
    @State private var pending: LabLevel?

    var body: some View {
        ZStack {
            LabBackground()
            ScrollView {
                VStack(spacing: 12) {
                    VStack(spacing: 6) {
                        Image(systemName: "testtube.2")
                            .font(.system(size: 44))
                            .foregroundStyle(Color.labGlow)
                            .shadow(color: Color.labGlow.opacity(0.7), radius: 14)
                        Text("Sort the reagents")
                            .font(.chalk(22))
                            .foregroundStyle(Color.labGlow)
                        Text("Pour until every flask holds one reagent. A reagent only goes on its own kind, or into an empty flask.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 8)

                    if let game = store.inProgress {
                        Button { navigator.path.append(.labGame) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Back to the bench").font(.headline)
                                    Text("\(game.level.name) · \(game.moves) move\(game.moves == 1 ? "" : "s") so far")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "play.circle.fill").font(.title).foregroundStyle(Color.labGlow)
                            }
                            .labPanel(highlighted: true)
                        }
                        .buttonStyle(.plain)
                    }

                    PastGamesRow(game: .lab)

                    if let catalog = store.catalog {
                        ForEach(catalog.levels) { entry in
                            Button { begin(entry.level) } label: { LevelRow(entry: entry).labPanel() }
                                .buttonStyle(.plain)
                        }
                    } else {
                        ProgressView().padding()
                    }
                }
                .padding()
                .comfortableWidth()
            }
        }
        .environment(\.colorScheme, .dark)
        .navigationTitle("Mad Lab")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Mad Lab").font(.chalk(19)).foregroundStyle(Color.labGlow)
            }
        }
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().controlSize(.large) } }
        .task { await store.load() }
        .confirmationDialog("Start a new experiment?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { level in
            Button("Start", role: .destructive) { start(level) }
        } message: { _ in
            Text("The rack on the bench will be lost.")
        }
    }

    private func begin(_ level: LabLevel) {
        if store.inProgress != nil { pending = level } else { start(level) }
    }

    private func start(_ level: LabLevel) {
        Task {
            if await store.start(level: level.id) { navigator.path.append(.labGame) }
        }
    }
}

private struct LevelRow: View {
    let entry: LabCatalog.Entry

    var body: some View {
        HStack(spacing: 14) {
            // A swatch of the level's reagents.
            HStack(spacing: 2) {
                ForEach(0..<entry.level.colours, id: \.self) { c in
                    Capsule().fill(Reagent.of(c).color).frame(width: 4, height: 26)
                }
            }
            .frame(width: 84, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.level.name).font(.headline)
                Text(entry.level.blurb).font(.caption).foregroundStyle(.secondary)
                if entry.solved > 0 {
                    Text(stats).font(.caption.monospacedDigit()).foregroundStyle(Color.labGlow)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Starts a rack of \(entry.level.colours) reagents")
    }

    private var stats: String {
        var parts = ["\(entry.solved) solved"]
        if entry.clean > 0 { parts.append("\(entry.clean) without hints") }
        if let best = entry.bestMoves { parts.append("best \(best) moves") }
        return parts.joined(separator: " · ")
    }
}

private extension View {
    func labPanel(highlighted: Bool = false) -> some View {
        padding(14)
            .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.labGlow.opacity(highlighted ? 0.6 : 0.18), lineWidth: 1))
    }
}
