import SwiftUI

/// Hexes' front page: carry on, or pick a level; how it's played.
struct HexesHomeView: View {
    @Bindable var store: HexesStore
    @Bindable var navigator: Navigator
    @State private var pending: HexesLevel?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header

                if let game = store.inProgress {
                    Button { navigator.path.append(.hexesGame) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Back to the board").font(NightSky.font(18))
                                Text("\(game.level.name) · \(game.score) of \(game.total) tiles flown")
                                    .font(.subheadline)
                                    .foregroundStyle(NightSky.mist)
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill").font(.title).foregroundStyle(NightSky.moon)
                        }
                        .nightCard(highlighted: true)
                    }
                    .buttonStyle(.plain)
                }

                PastGamesRow(game: .hexes)

                if let catalog = store.catalog {
                    ForEach(catalog.levels) { entry in
                        Button { begin(entry.level) } label: { LevelRow(entry: entry).nightCard() }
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
        .foregroundStyle(NightSky.starlight)
        .nightScreen(title: "Hexes")
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().controlSize(.large) } }
        .task { await store.load() }
        .confirmationDialog("Start a new board?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { level in
            Button("Start", role: .destructive) { start(level) }
        } message: { _ in
            Text("The board in progress will be lost.")
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            // A little stack of every colour, rising like steps.
            HStack(alignment: .bottom, spacing: -4) {
                ForEach(0..<6, id: \.self) { c in
                    VStack(spacing: -16) {
                        ForEach(0..<(1 + c % 3), id: \.self) { _ in
                            HexTile(colour: c, radius: 14, thickness: 4)
                        }
                    }
                }
            }
            .padding(.top, 8)
            Text("Ten of a colour, and they fly")
                .font(NightSky.font(22, italic: true))
                .foregroundStyle(NightSky.moon)
        }
        .padding(.vertical, 6)
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How to play").font(NightSky.font(17))
            rule("hand.tap", "Tap a stack to pick it up, then tap an empty cell. The tiles of one colour on top move there.")
            rule("arrow.down.right.and.arrow.up.left", "Every stack touching that cell with the same colour on top adds its top tiles to the pile.")
            rule("sparkles", "Ten or more of one colour, and nothing else, fly off into the sky: a point each.")
            rule("wand.and.stars", "Whenever touching stacks show the same colour on top, they merge by themselves, onto whichever stack is the better place for them.")
            rule("hexagon", "Empty the board to win. If every cell fills up, undo, or end the game for the points you have.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nightCard()
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(NightSky.moon)
        }
    }

    private func begin(_ level: HexesLevel) {
        if store.inProgress != nil { pending = level } else { start(level) }
    }

    private func start(_ level: HexesLevel) {
        Task {
            if await store.start(level: level.id) { navigator.path.append(.hexesGame) }
        }
    }
}

private struct LevelRow: View {
    let entry: HexesCatalog.Entry

    var body: some View {
        HStack(spacing: 14) {
            // A swatch of the level's colours, in a ring of little hexagons.
            ZStack {
                ForEach(0..<entry.level.colours, id: \.self) { c in
                    let angle = Double(c) / Double(entry.level.colours) * 2 * .pi - .pi / 2
                    Hexagon()
                        .fill(Gem.of(c).color)
                        .frame(width: 10, height: 11.5)
                        .offset(x: cos(angle) * 17, y: sin(angle) * 17)
                }
            }
            .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.level.name).font(NightSky.font(18))
                Text(entry.level.blurb).font(.caption).foregroundStyle(NightSky.mist)
                if entry.played > 0 {
                    Text(stats).font(.caption.monospacedDigit()).foregroundStyle(NightSky.moon)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(NightSky.mist.opacity(0.6))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Starts a board of \(entry.level.colours) colours")
    }

    private var stats: String {
        var parts = ["\(entry.played) played"]
        if entry.cleared > 0 { parts.append("\(entry.cleared) cleared") }
        if let best = entry.best, entry.cleared == 0 { parts.append("best \(best)") }
        if let moves = entry.bestMoves { parts.append("best \(moves) moves") }
        return parts.joined(separator: " · ")
    }
}
