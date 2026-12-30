import SwiftUI

/// Bus Stop's front page: carry on, or pick a level to start from; how it's
/// played.
struct BusHomeView: View {
    @Bindable var store: BusStore
    @Bindable var navigator: Navigator
    @State private var pending: BusStart?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                if let game = store.inProgress {
                    Button { navigator.path.append(.busGame) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Back on duty").font(Street.font(20))
                                Text("\(game.start.name) · level \(game.level) · \(game.carried) carried")
                                    .font(.subheadline)
                                    .foregroundStyle(Street.ink.opacity(0.7))
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill").font(.largeTitle).foregroundStyle(Livery.of(0).color)
                        }
                        .streetCard(highlighted: true)
                    }
                    .buttonStyle(.plain)
                }

                PastGamesRow(game: .bus)

                if let catalog = store.catalog {
                    ForEach(catalog.starts) { entry in
                        Button { begin(entry.start) } label: { StartRow(entry: entry).streetCard() }
                            .buttonStyle(.plain)
                    }
                } else {
                    ProgressView().padding()
                }

                rules
            }
            .padding()
            .comfortableWidth()
        }
        .foregroundStyle(Street.ink)
        .streetScreen(title: "Bus Stop")
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().controlSize(.large) } }
        .task { await store.load() }
        .confirmationDialog("Start a new game?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { start in
            Button("Start", role: .destructive) { go(start) }
        } message: { _ in
            Text("The game in progress will be lost.")
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(Livery.all.indices, id: \.self) { PersonFigure(id: $0, colour: $0) }
            }
            .accessibilityHidden(true)
            BlindText(text: "Match the bus to the queue")
        }
        .padding(.vertical, 8)
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How to play").font(Street.font(18))
            rule("hand.tap.fill", "Tap a bus at the front of its lane in the depot to send it to a stop. There are three stops.")
            rule("person.2.fill", "People only board a bus the colour of their clothes, and only from the front of their queue.")
            rule("bus.fill", "A bus leaves when its four seats are full, and frees the stop.")
            rule("flag.checkered", "When every bus has left, the next level starts, with more buses and more colours.")
            rule("xmark.octagon.fill", "If every stop has a bus and they're all the wrong colour for the people at the front, it's over.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .streetCard()
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Livery.of(0).color).frame(width: 26)
        }
    }

    private func begin(_ start: BusStart) {
        if store.inProgress != nil { pending = start } else { go(start) }
    }

    private func go(_ start: BusStart) {
        Task {
            if await store.start(start.id) { navigator.path.append(.busGame) }
        }
    }
}

/// Somewhere to start: its level on a route blind, and how you've done.
private struct StartRow: View {
    let entry: BusCatalog.Entry

    var body: some View {
        HStack(spacing: 14) {
            BlindText(text: "\(entry.start.level)", size: 24)
                .frame(width: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.start.name).font(Street.font(19))
                Text(entry.start.blurb).font(.caption).foregroundStyle(Street.ink.opacity(0.7))
                Text(stats).font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(Street.ink.opacity(0.85))
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Street.ink.opacity(0.4))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Starts a game at level \(entry.start.level)")
    }

    private var stats: String {
        guard entry.played > 0 else { return "\(entry.start.buses) buses · \(entry.start.colours) colours" }
        return "\(entry.played) played" + (entry.best.map { " · furthest level \($0)" } ?? "")
    }
}
