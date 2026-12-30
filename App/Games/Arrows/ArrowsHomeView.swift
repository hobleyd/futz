import SwiftUI

/// Arrows' front page: carry on, or pick a level; how it's played.
struct ArrowsHomeView: View {
    @Bindable var store: ArrowsStore
    @Bindable var navigator: Navigator
    @State private var pending: ArrowsLevel?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(spacing: 8) {
                    Image(systemName: "cube").font(.system(size: 52, weight: .light))
                        .accessibilityHidden(true)
                    Text("Six sides, all points").font(DrawingOffice.font(18))
                }
                .padding(.vertical, 10)

                if let game = store.inProgress {
                    Button { navigator.path.append(.arrowsGame) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Back to the cube").font(DrawingOffice.font(17))
                                Text("\(game.level.name) · \(game.arrows.count) of \(game.total) arrows left")
                                    .font(.subheadline)
                                    .foregroundStyle(DrawingOffice.faint)
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill").font(.title).foregroundStyle(DrawingOffice.highlighter)
                        }
                        .blueprintCard(highlighted: true)
                    }
                    .buttonStyle(.plain)
                }

                PastGamesRow(game: .arrows)

                if let catalog = store.catalog {
                    ForEach(catalog.levels) { entry in
                        Button { begin(entry.level) } label: { LevelRow(entry: entry).blueprintCard() }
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
        .blueprintScreen(title: "Arrows")
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().controlSize(.large) } }
        .task { await store.load() }
        .confirmationDialog("Start a new cube?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { level in
            Button("Start", role: .destructive) { start(level) }
        } message: { _ in
            Text("The cube in progress will be lost.")
        }
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How to play").font(DrawingOffice.font(16))
            rule("hand.tap", "Tap an arrow and it slides the way its head points. When the head hits the edge of the side it's on, the arrow's gone.")
            rule("xmark", "If it hits another arrow, it flashes red and goes back where it was. That's a miss.")
            rule("arrow.turn.down.right", "Arrows bend round the cube's edges, so what's in the way may have its head on another side.")
            rule("rotate.3d", "Drag to turn the cube, or tap a letter below it to turn to that side.")
            rule("plus.magnifyingglass", "Pinch to zoom in on the bigger cubes, then drag to look round.")
            rule("cube", "Clear all six sides. You can't get stuck: there's always an arrow that can go.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .blueprintCard()
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(DrawingOffice.highlighter)
        }
    }

    private func begin(_ level: ArrowsLevel) {
        if store.inProgress != nil { pending = level } else { start(level) }
    }

    private func start(_ level: ArrowsLevel) {
        Task {
            if await store.start(level: level.id) { navigator.path.append(.arrowsGame) }
        }
    }
}

private struct LevelRow: View {
    let entry: ArrowsCatalog.Entry

    var body: some View {
        HStack(spacing: 14) {
            Text("\(entry.level.size)×\(entry.level.size)")
                .font(DrawingOffice.font(15))
                .frame(width: 50, height: 50)
                .overlay(Rectangle().stroke(DrawingOffice.line.opacity(0.6), lineWidth: 1))
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.level.name).font(DrawingOffice.font(17))
                Text(entry.level.blurb).font(.caption).foregroundStyle(DrawingOffice.faint)
                if entry.cleared > 0 {
                    Text(stats).font(.caption.monospacedDigit()).foregroundStyle(DrawingOffice.highlighter)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(DrawingOffice.faint.opacity(0.7))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var stats: String {
        var parts = ["\(entry.cleared) cleared"]
        if entry.clean > 0 {
            parts.append("\(entry.clean) without a miss")
        } else if let fewest = entry.fewestMisses {
            parts.append("fewest misses \(fewest)")
        }
        if let best = entry.bestSeconds { parts.append("fastest \(formatDuration(best))") }
        return parts.joined(separator: " · ")
    }
}
