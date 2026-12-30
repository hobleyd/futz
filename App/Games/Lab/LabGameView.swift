import SwiftUI

/// Playing a rack: tap a flask to pick it up, tap another to pour into it.
/// The flask flies over and tips; the stream falls; the levels change.
struct LabGameView: View {
    @Bindable var store: LabStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inMatch) private var inMatch
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How far through animating `store.lastPour` the view is.
    @State private var stage: (id: UUID, step: PourStep)?
    /// Each flask's refusals so far: a change shakes it.
    @State private var shakes: [Int: Int] = [:]
    @State private var confirmRestart = false
    @State private var confirmAbandon = false
    @State private var flash = false

    enum PourStep { case tipping, pouring, returning }

    var body: some View {
        ZStack {
            LabBackground()
            if let game = store.game {
                content(game)
            } else {
                ContentUnavailableView("No experiment", systemImage: "testtube.2")
            }
            Color.white.opacity(flash ? 0.55 : 0).ignoresSafeArea().allowsHitTesting(false)
        }
        .environment(\.colorScheme, .dark)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) { header }
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
        .confirmationDialog("Start this rack again?", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Restart", role: .destructive) { Task { await store.restart() } }
        } message: {
            Text("Every pour goes back in its flask.")
        }
        .confirmationDialog("Abandon this experiment?", isPresented: $confirmAbandon, titleVisibility: .visible) {
            Button("Abandon", role: .destructive) {
                Task {
                    await store.abandon()
                    dismiss()
                }
            }
        }
        .task(id: store.lastPour?.id) { await animatePour() }
        .onChange(of: store.refused) { _, new in
            guard let new else { return }
            withAnimation(.linear(duration: 0.35)) { shakes[new.flask, default: 0] += 1 }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: store.lastPour)
        .sensoryFeedback(.error, trigger: store.refused)
        .sensoryFeedback(.selection, trigger: store.selected)
        .sensoryFeedback(.success, trigger: store.game?.solved == true)
    }

    // MARK: The pour

    private func animatePour() async {
        // Not again when the screen comes back.
        guard let pour = store.lastPour, stage?.id != pour.id else { return }
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.3)) { stage = (pour.id, .returning) }
            return
        }
        withAnimation(.easeInOut(duration: 0.24)) { stage = (pour.id, .tipping) }
        try? await Task.sleep(for: .milliseconds(240))
        withAnimation(.easeInOut(duration: 0.32)) { stage = (pour.id, .pouring) }
        try? await Task.sleep(for: .milliseconds(340))
        withAnimation(.spring(duration: 0.3, bounce: 0.2)) { stage = (pour.id, .returning) }
        if store.game?.solved == true {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 0.08)) { flash = true }
            try? await Task.sleep(for: .milliseconds(90))
            withAnimation(.easeIn(duration: 0.5)) { flash = false }
        }
    }

    /// The pour being shown, while it still is.
    private var activePour: (pour: LabStore.Pour, step: PourStep?)? {
        guard let pour = store.lastPour else { return nil }
        guard let stage, stage.id == pour.id else { return (pour, nil) }
        return stage.step == .returning ? nil : (pour, stage.step)
    }

    /// What the flasks show: until the stream starts, as they were before it.
    private func shownFlasks(_ game: LabGame) -> [[Int]] {
        guard let active = activePour, active.step != .pouring else { return game.flasks }
        var flasks = game.flasks
        let p = active.pour
        guard flasks.indices.contains(p.from), flasks.indices.contains(p.to), flasks[p.to].count >= p.count else { return flasks }
        flasks[p.from] += flasks[p.to].suffix(p.count)
        flasks[p.to].removeLast(p.count)
        return flasks
    }

    // MARK: Layout

    private func content(_ game: LabGame) -> some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                rack(game, layout: RackLayout(count: game.flasks.count, size: geo.size))
            }
            .padding(.horizontal, 6)

            if game.solved && activePour == nil {
                SolvedCard(game: game, actions: !inMatch,
                           onAnother: { Task { await store.start(level: game.level.id) } },
                           onDone: { dismiss() })
                    .theEnd()
                    .padding(.horizontal)
                    .comfortableWidth(520)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if !game.solved {
                notice(game)
                    .frame(minHeight: 64)
                    .padding(.horizontal)
                controls(game)
                    .padding(.horizontal)
                    .comfortableWidth(600)
            }
        }
        .padding(.bottom, 8)
        .animation(.spring(duration: 0.45), value: game.solved && activePour == nil)
    }

    private func rack(_ game: LabGame, layout: RackLayout) -> some View {
        let flasks = shownFlasks(game)
        let active = activePour
        let hint = store.hint?.kind == "pour" ? store.hint : nil
        return ZStack {
            ForEach(0..<layout.rows, id: \.self) { row in
                Shelf(width: layout.size.width - 8, flaskHeight: layout.flaskSize.height)
                    .position(x: layout.size.width / 2, y: layout.rowCenter(row) + layout.flaskSize.height * 0.08)
            }

            ForEach(flasks.indices, id: \.self) { i in
                let tipping = active.map { $0.pour.from == i && $0.step != nil } ?? false
                FlaskView(layers: flasks[i], capacity: game.capacity,
                          complete: flasks[i].count == game.capacity && Set(flasks[i]).count == 1,
                          selected: store.selected == i, hinted: hint?.from == i)
                    .frame(width: layout.flaskSize.width, height: layout.flaskSize.height)
                    .modifier(Shake(amount: CGFloat(shakes[i] ?? 0)))
                    .rotationEffect(tipping ? tilt(active!.pour, layout) : .zero, anchor: .top)
                    .position(tipping ? pourPosition(active!.pour, layout) : layout.center(i))
                    .offset(y: store.selected == i ? -18 : 0)
                    .zIndex(tipping ? 10 : 0)
                    .animation(.spring(duration: 0.3, bounce: 0.35), value: store.selected)
                    .accessibilityElement()
                    .accessibilityLabel(describe(i, flasks[i], game))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { Task { await store.tap(i) } }
            }

            // Tap targets: a whole slot each, so a thumb can't miss.
            ForEach(flasks.indices, id: \.self) { i in
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: layout.slot.width, height: layout.slot.height)
                    .position(layout.center(i))
                    .onTapGesture { Task { await store.tap(i) } }
                    .accessibilityHidden(true)
            }

            if let active, active.step == .pouring {
                Stream(color: Reagent.of(active.pour.reagent).color)
                    .frame(width: max(3, layout.flaskSize.width * 0.14), height: layout.flaskSize.height * 0.85)
                    .position(x: pourMouth(active.pour, layout).x,
                              y: pourMouth(active.pour, layout).y + layout.flaskSize.height * 0.425)
                    .zIndex(9)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }

            if let hint, let to = hint.to {
                HintArrow()
                    .position(x: layout.center(to).x, y: layout.center(to).y - layout.flaskSize.height / 2 - 22)
                    .allowsHitTesting(false)
            }
        }
    }

    /// The direction the source tips: towards the target.
    private func tilt(_ pour: LabStore.Pour, _ layout: RackLayout) -> Angle {
        layout.center(pour.to).x >= layout.center(pour.from).x ? .degrees(68) : .degrees(-68)
    }

    /// Where the tipped flask's mouth hangs: just above the target's.
    private func pourMouth(_ pour: LabStore.Pour, _ layout: RackLayout) -> CGPoint {
        let target = layout.center(pour.to)
        let right = layout.center(pour.to).x >= layout.center(pour.from).x
        return CGPoint(x: target.x + (right ? -1 : 1) * layout.flaskSize.width * 0.12,
                       y: target.y - layout.flaskSize.height / 2 - layout.flaskSize.width * 0.5)
    }

    /// The tipped flask's centre: its mouth (the pivot) over the target.
    private func pourPosition(_ pour: LabStore.Pour, _ layout: RackLayout) -> CGPoint {
        let mouth = pourMouth(pour, layout)
        return CGPoint(x: mouth.x, y: mouth.y + layout.flaskSize.height / 2)
    }

    private func describe(_ i: Int, _ layers: [Int], _ game: LabGame) -> String {
        let contents = layers.isEmpty ? "empty" : layers.reversed().map { Reagent.of($0).name }.joined(separator: ", ")
        var text = "Flask \(i + 1): \(contents)"
        if game.complete.indices.contains(i), game.complete[i] { text += ". Sealed" }
        if store.selected == i { text += ". Picked up" }
        return text
    }

    // MARK: Header, notices, controls

    private var header: some View {
        VStack(spacing: 0) {
            Text(store.game?.level.name ?? "Mad Lab")
                .font(.chalk(17))
                .foregroundStyle(Color.labGlow)
            if let game = store.game {
                Text("\(game.moves) move\(game.moves == 1 ? "" : "s")\(game.hints > 0 ? " · \(game.hints) hint\(game.hints == 1 ? "" : "s")" : "")")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: game.moves)
            }
        }
    }

    private var menu: some View {
        Menu {
            Button("Restart", systemImage: "arrow.counterclockwise") { confirmRestart = true }
                .disabled(store.game?.canUndo != true)
            if !inMatch {
                Button("Abandon Experiment", systemImage: "xmark.bin", role: .destructive) { confirmAbandon = true }
                    .disabled(store.game?.solved != false)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    /// The hint, or that the rack's stuck, or how to play.
    @ViewBuilder
    private func notice(_ game: LabGame) -> some View {
        if let hint = store.hint {
            switch hint.kind {
            case "pour":
                let name = hint.from.flatMap { game.flasks[$0].last }.map { Reagent.of($0).name } ?? "it"
                NoticeCard(icon: "lightbulb.max.fill", tint: .yellow,
                           text: "Pour the \(name) from the glowing flask into the one under the arrow.")
            case "undo":
                let n = hint.undo ?? 1
                NoticeCard(icon: "exclamationmark.triangle.fill", tint: .orange,
                           text: "Dead end: no way to finish from here. Take back \(n) pour\(n == 1 ? "" : "s").",
                           action: ("Undo \(n)", { Task { for _ in 0..<n { await store.undo() } } }))
            default:
                NoticeCard(icon: "questionmark.circle.fill", tint: .gray,
                           text: "Even the lab computer is stumped. Try undoing a few pours.")
            }
        } else if game.stuck {
            NoticeCard(icon: "exclamationmark.triangle.fill", tint: .orange,
                       text: "Nothing left to pour. Undo, or start the rack again.")
        } else if game.moves == 0 && store.selected == nil {
            Text("Tap a flask to pick it up, then tap where to pour it. A reagent only goes on top of its own kind, or into an empty flask.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        } else {
            // Nothing to say; a fixed height, as Color.clear would take all it's offered.
            Color.clear.frame(height: 1)
        }
    }

    private func controls(_ game: LabGame) -> some View {
        HStack(spacing: 12) {
            LabButton(title: "Undo", systemImage: "arrow.uturn.backward", enabled: game.canUndo) {
                Task { await store.undo() }
            }
            LabButton(title: "Restart", systemImage: "arrow.counterclockwise", enabled: game.canUndo) {
                confirmRestart = true
            }
            LabButton(title: "Hint", systemImage: "lightbulb.fill", enabled: store.hint == nil) {
                Task { await store.askHint() }
            }
        }
    }
}

/// Where each flask stands: one row of up to seven, otherwise two, each row
/// centred, on a shelf.
struct RackLayout {
    let count: Int
    let size: CGSize

    var rows: Int { count <= 7 ? 1 : 2 }
    var perRow: Int { (count + rows - 1) / rows }
    var slot: CGSize { CGSize(width: size.width / CGFloat(perRow), height: size.height / CGFloat(rows)) }

    var flaskSize: CGSize {
        // Bigger where there's room, on an iPad.
        let width = min(slot.width * 0.66, size.width > 560 ? 96 : 64)
        let height = min(width * 4.4, slot.height * 0.8)
        return CGSize(width: min(width, height / 3.2), height: height)
    }

    /// Rows sit together in the middle, a flask and a bit apart (room to
    /// lift one, and for the hint's arrow).
    func rowCenter(_ row: Int) -> CGFloat {
        let pitch = min(slot.height, flaskSize.height * 1.3)
        return size.height / 2 + (CGFloat(row) - CGFloat(rows - 1) / 2) * pitch + flaskSize.height * 0.05
    }

    func center(_ i: Int) -> CGPoint {
        let row = i / perRow
        let col = i % perRow
        let inRow = row == rows - 1 ? count - perRow * (rows - 1) : perRow
        let left = (size.width - slot.width * CGFloat(inRow)) / 2
        return CGPoint(x: left + slot.width * (CGFloat(col) + 0.5), y: rowCenter(row))
    }
}

/// A wooden test-tube rack: a back rail and a shelf.
private struct Shelf: View {
    let width: CGFloat
    let flaskHeight: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(red: 0.25, green: 0.17, blue: 0.11).opacity(0.85))
                .frame(width: width - 16, height: 7)
                .offset(y: -flaskHeight * 0.18)
            RoundedRectangle(cornerRadius: 4)
                .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.38, blue: 0.24), Color(red: 0.33, green: 0.22, blue: 0.13)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: width, height: 12)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 4)
                .offset(y: flaskHeight * 0.46)
        }
        .frame(width: width, height: flaskHeight)
        .allowsHitTesting(false)
    }
}

/// Liquid falling from one flask into another.
private struct Stream: View {
    let color: Color

    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [color, color.opacity(0.85)], startPoint: .top, endPoint: .bottom))
            .overlay(Capsule().fill(.white.opacity(0.25)).padding(.horizontal, 1).frame(maxWidth: 1))
    }
}

private struct HintArrow: View {
    @State private var bob = false

    var body: some View {
        Image(systemName: "arrowtriangle.down.fill")
            .font(.title3)
            .foregroundStyle(.yellow)
            .shadow(color: .yellow.opacity(0.7), radius: 6)
            .offset(y: bob ? 4 : -4)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { bob = true }
            }
    }
}

private struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(amount * .pi * 4), y: 0))
    }
}

private struct NoticeCard: View {
    let icon: String
    let tint: Color
    let text: String
    var action: (String, () -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(tint)
            Text(text).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            if let action {
                Button(action.0, action: action.1)
                    .buttonStyle(.borderedProminent)
                    .tint(tint)
            }
        }
        .padding(12)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(tint.opacity(0.5), lineWidth: 1))
    }
}

private struct LabButton: View {
    let title: String
    let systemImage: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.title3.weight(.semibold))
                Text(title).font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(enabled ? Color.labGlow : Color.secondary)
            .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke((enabled ? Color.labGlow : .secondary).opacity(0.4), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

private struct SolvedCard: View {
    let game: LabGame
    /// Another rack, or done (not in a match).
    var actions = true
    var onAnother: () -> Void
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "bolt.fill").foregroundStyle(.yellow)
                Text("It's alive!").font(.chalk(30)).foregroundStyle(Color.labGlow)
                Image(systemName: "bolt.fill").foregroundStyle(.yellow)
            }
            .shadow(color: Color.labGlow.opacity(0.6), radius: 10)
            Text("Sorted in \(game.moves) move\(game.moves == 1 ? "" : "s") · \(game.hints == 0 ? "no hints" : "\(game.hints) hint\(game.hints == 1 ? "" : "s")")")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            if actions {
                HStack {
                    Button("Another Experiment", action: onAnother)
                        .buttonStyle(.borderedProminent)
                        .tint(Color.labGlow.opacity(0.85))
                        .foregroundStyle(.black)
                    Button("Done", action: onDone)
                        .buttonStyle(.bordered)
                        .tint(Color.labGlow)
                }
                .padding(.top, 4)
            }
            PastGamesLink(game: .lab)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.labGlow.opacity(0.5), lineWidth: 1))
    }
}
