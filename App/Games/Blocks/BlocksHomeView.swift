import SwiftUI

/// Toy Blocks' front page: carry on, or start a game; the best score, and
/// how it's played.
struct BlocksHomeView: View {
    @Bindable var store: BlocksStore
    @Bindable var navigator: Navigator
    @State private var confirmNew = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                if let game = store.inProgress {
                    Button { navigator.path.append(.blocksGame) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Back to the blocks").font(ToyBox.font(18))
                                Text("\(game.score) points · \(game.lines) line\(game.lines == 1 ? "" : "s") cleared")
                                    .font(.subheadline)
                                    .foregroundStyle(ToyBox.ink.opacity(0.7))
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill").font(.largeTitle).foregroundStyle(ToyBox.paint(6))
                        }
                        .toyCard(highlighted: true)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    if store.inProgress != nil { confirmNew = true } else { start() }
                } label: {
                    Label("New Game", systemImage: "square.grid.3x3.square")
                        .font(ToyBox.font(20))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(ToyBox.paint(4), in: RoundedRectangle(cornerRadius: 16))
                        .foregroundStyle(.white)
                        .shadow(color: ToyBox.paint(4).opacity(0.4), radius: 6, y: 3)
                }
                .buttonStyle(.plain)

                if let catalog = store.catalog, catalog.played > 0 {
                    HStack {
                        stat("Best", catalog.best.map(String.init) ?? "–")
                        Divider().frame(height: 36)
                        stat("Played", "\(catalog.played)")
                    }
                    .frame(maxWidth: .infinity)
                    .toyCard()
                }

                PastGamesRow(game: .blocks)

                rules
            }
            .padding()
            .comfortableWidth()
        }
        .foregroundStyle(ToyBox.ink)
        .toyScreen(title: "Toy Blocks")
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().controlSize(.large) } }
        .task { await store.load() }
        .confirmationDialog("Start a new game?", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("Start", role: .destructive) { start() }
        } message: {
            Text("The game on the table will be lost.")
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            // A little row of every kind's colour.
            HStack(spacing: 3) {
                ForEach(0..<ToyBox.paint.count, id: \.self) { k in
                    ToyBlock(kind: k, size: 22).offset(y: k % 2 == 0 ? 0 : -5)
                }
            }
            .padding(.top, 8)
            Text("Drag the pieces onto the tray")
                .font(ToyBox.font(20, weight: .bold))
        }
        .padding(.bottom, 4)
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How to play").font(ToyBox.font(17))
            rule("square.grid.3x3", "Drag each of the three pieces onto the 8 × 8 tray. Three more come when they're all down.")
            rule("puzzlepiece", "Pieces are the Tetris shapes, a three-block corner, lines of two, three and five, two blocks touching at a corner, a 3 × 3 square, and a big corner of five, turned any way.")
            rule("arrow.left.and.right", "Fill a row or a column and it clears.")
            rule("multiply", "Clear several at once for a multiplier: two lines score ×2, three ×3, and so on.")
            rule("xmark.square", "It's over when none of your pieces will fit.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .toyCard()
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(ToyBox.paint(0))
        }
    }

    private func stat(_ name: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(ToyBox.font(26)).monospacedDigit()
            Text(name).font(.caption.weight(.semibold)).foregroundStyle(ToyBox.ink.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
    }

    private func start() {
        Task {
            if await store.start() { navigator.path.append(.blocksGame) }
        }
    }
}
