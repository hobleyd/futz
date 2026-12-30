import SwiftUI

private func fell(_ old: Int?, _ new: Int?) -> Bool { (new ?? 0) < (old ?? 0) }
private func rose(_ old: Int?, _ new: Int?) -> Bool { (new ?? 0) > (old ?? 0) }

/// Playing a cube: turn it, tap the arrows off it, and jump to a side from
/// the row below.
struct ArrowsGameView: View {
    @Bindable var store: ArrowsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motion = CubeMotion.still(CubeFace.all[0].facing)
    @State private var confirmRestart = false

    var body: some View {
        screen
            .sensoryFeedback(.impact(weight: .light), trigger: store.game?.arrows.count, condition: fell)
            .sensoryFeedback(.error, trigger: store.game?.misses, condition: rose)
            .sensoryFeedback(.success, trigger: store.finished) { _, new in new }
            .onChange(of: store.game?.misses) { old, new in
                if rose(old, new) { AccessibilityNotification.Announcement("Blocked by another arrow").post() }
            }
    }

    /// Apart from `body` because Xcode 26 can't type-check it all in one go.
    private var screen: some View {
        Group {
            if let game = store.game {
                content(game)
            } else {
                ContentUnavailableView("No cube", systemImage: "cube")
            }
        }
        .blueprintScreen(title: store.game?.level.name ?? "Arrows")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Restart", systemImage: "arrow.counterclockwise") { confirmRestart = true }
                    .disabled(store.inProgress == nil || store.game?.taps == 0)
            }
        }
        .confirmationDialog("Start this cube again?", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Restart", role: .destructive) { Task { await store.restart() } }
        } message: {
            Text("Every arrow goes back, and the misses and time start again.")
        }
        // The clock runs while the cube's on screen.
        .onAppear { store.resumeClock() }
        .onDisappear { Task { await store.pauseClock() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.resumeClock() } else { Task { await store.pauseClock() } }
        }
    }

    private func content(_ game: ArrowsGame) -> some View {
        VStack(spacing: 10) {
            status(game)
                .padding(.horizontal)
                .comfortableWidth(600)
            ArrowCube(game: game, slides: store.slides, motion: $motion) { arrow in
                Task { await store.tap(arrow) }
            }
            .overlay { if store.finished { solved(game).theEnd().padding(28).transition(.scale(scale: 0.9).combined(with: .opacity)) } }
            sides(game)
                .padding(.horizontal)
                .comfortableWidth(600)
        }
        .padding(.vertical, 8)
        .animation(reduceMotion ? nil : .spring(duration: 0.45), value: store.finished)
    }

    private func status(_ game: ArrowsGame) -> some View {
        let missing = store.slides.contains { $0.hit != nil }
        return HStack {
            Text("\(game.arrows.count) of \(game.total) left")
            Spacer()
            if game.elapsed != nil {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(formatDuration(store.elapsed(at: context.date)))
                }
                .foregroundStyle(DrawingOffice.faint)
                Spacer()
            }
            Label("\(game.misses) \(game.misses == 1 ? "miss" : "misses")", systemImage: "xmark")
                .foregroundStyle(missing ? DrawingOffice.redPencil : DrawingOffice.faint)
                .scaleEffect(missing && !reduceMotion ? 1.15 : 1, anchor: .trailing)
                .animation(.easeOut(duration: 0.15), value: missing)
        }
        .font(DrawingOffice.font(16))
        .monospacedDigit()
    }

    /// The six sides and the arrows left on each: tap one to turn to it.
    private func sides(_ game: ArrowsGame) -> some View {
        HStack(spacing: 8) {
            ForEach(CubeFace.all.indices, id: \.self) { face in
                let left = game.left(on: face)
                Button {
                    let now = Date()
                    let from = motion.turn(at: now), to = CubeFace.all[face].facing
                    motion = reduceMotion ? .still(to) : .turning(from: from, to: to, at: now)
                } label: {
                    VStack(spacing: 2) {
                        Text(CubeFace.name(face)).font(DrawingOffice.font(13)).foregroundStyle(DrawingOffice.faint)
                        Group {
                            if left > 0 { Text("\(left)") } else { Image(systemName: "checkmark").foregroundStyle(DrawingOffice.highlighter) }
                        }
                        .font(DrawingOffice.font(17))
                        .frame(height: 20)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(DrawingOffice.shade.opacity(0.75), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(DrawingOffice.line.opacity(left > 0 ? 0.5 : 0.2), lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Side \(CubeFace.name(face)), \(left == 0 ? "clear" : "\(left) left")")
                .accessibilityHint("Turns the cube to this side")
            }
        }
    }

    private func summary(_ game: ArrowsGame) -> String {
        let time = game.elapsed.map { " in \(formatDuration($0))" } ?? ""
        let misses = game.misses == 0 ? "and not one miss" : "\(game.misses) \(game.misses == 1 ? "miss" : "misses")"
        return "\(game.total) arrows\(time), \(misses)."
    }

    private func solved(_ game: ArrowsGame) -> some View {
        VStack(spacing: 12) {
            Text("Cube cleared").font(DrawingOffice.font(24, weight: .bold))
            Text(summary(game))
                .font(.subheadline)
                .foregroundStyle(DrawingOffice.faint)
            HStack(spacing: 12) {
                Button("Done") { dismiss() }.buttonStyle(.bordered)
                Button("Another") {
                    Task {
                        if await store.start(level: game.level.id) { motion = .still(CubeFace.all[0].facing) }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(DrawingOffice.highlighter)
                .foregroundStyle(DrawingOffice.shade)
                .disabled(store.busy)
            }
            PastGamesLink(game: .arrows)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 340)
        .blueprintCard(highlighted: true)
    }
}
