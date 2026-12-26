import SwiftUI

/// Bus Stop's front page: carry on, or start a game; the furthest level, and
/// how it's played.
struct BusHomeView: View {
    @Bindable var store: BusStore
    @Bindable var navigator: Navigator
    @State private var confirmNew = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                if let game = store.inProgress {
                    Button { navigator.path.append(.busGame) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Back on duty").font(Street.font(20))
                                Text("Level \(game.level) · \(game.carried) carried")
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

                Button {
                    if store.inProgress != nil { confirmNew = true } else { start() }
                } label: {
                    Label("New Game", systemImage: "bus.fill")
                        .font(Street.font(21))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Livery.of(0).color, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                if let catalog = store.catalog, catalog.played > 0 {
                    HStack {
                        stat("Furthest level", catalog.best.map(String.init) ?? "–")
                        Divider().frame(height: 36)
                        stat("Played", "\(catalog.played)")
                    }
                    .frame(maxWidth: .infinity)
                    .streetCard()
                }

                rules
            }
            .padding()
        }
        .foregroundStyle(Street.ink)
        .streetScreen(title: "Bus Stop")
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().controlSize(.large) } }
        .task { await store.load() }
        .confirmationDialog("Start a new game?", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("Start", role: .destructive) { start() }
        } message: {
            Text("You'll go back to level 1, and the game in progress will be lost.")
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

    private func stat(_ name: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Street.font(28)).monospacedDigit()
            Text(name).font(.caption.weight(.semibold)).foregroundStyle(Street.ink.opacity(0.65))
        }
        .frame(maxWidth: .infinity)
    }

    private func start() {
        Task {
            if await store.start() { navigator.path.append(.busGame) }
        }
    }
}
