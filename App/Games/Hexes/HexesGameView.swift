import SwiftUI

/// Playing a board: tap a stack to pick it up (its top run lifts), then an
/// empty cell. The run hops over tile by tile, flipping as it goes; then the
/// matching runs around it hop on; ten or more and the pile flies off into
/// the sky. Then the merges the board makes by itself play out, one by one.
struct HexesGameView: View {
    @Bindable var store: HexesStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inMatch) private var inMatch
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The stacks shown while a move is animating, in place of the game's.
    @State private var shown: [[Int]]?
    /// Tiles in the air.
    @State private var flyers: [Flyer] = []
    /// A pile that just flew away: its points, rising, and a burst of sparkles.
    @State private var pop: Pop?
    @State private var animating = false
    /// The last move that's been played out (or was already made when the
    /// screen opened, so it isn't played again).
    @State private var done: UUID?
    /// The board's frame, on screen (the sky starts above it).
    @State private var boardFrame: CGRect = .zero
    /// Each cell's refusals so far: a change shakes it.
    @State private var shakes: [Int: Int] = [:]
    @State private var confirmRestart = false
    @State private var confirmFinish = false
    @State private var confirmAbandon = false

    init(store: HexesStore) {
        self.store = store
        _done = State(initialValue: store.lastMove?.id)
    }

    /// The move just made, until it's played out: the board shows how it was before.
    private var pending: HexesStore.Played? {
        guard let played = store.lastMove, played.id != done else { return nil }
        return played
    }

    var body: some View {
        Group {
            if let game = store.game {
                content(game)
            } else {
                ContentUnavailableView("No board", systemImage: "hexagon")
            }
        }
        .foregroundStyle(NightSky.starlight)
        .nightScreen(title: store.game?.level.name ?? "Hexes")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
        .confirmationDialog("Start this board again?", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("Restart", role: .destructive) { Task { await store.restart() } }
        } message: {
            Text("Every tile goes back where it was dealt.")
        }
        .confirmationDialog("End this board?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("End Game", role: .destructive) { Task { await store.finish() } }
        } message: {
            Text("You keep the \(store.game?.score ?? 0) points you have.")
        }
        .confirmationDialog("Abandon this board?", isPresented: $confirmAbandon, titleVisibility: .visible) {
            Button("Abandon", role: .destructive) {
                Task {
                    await store.abandon()
                    dismiss()
                }
            }
        } message: {
            Text("It won't count towards your stats.")
        }
        .task(id: store.lastMove?.id) { await animate() }
        .onChange(of: store.refused) { _, new in
            guard let new else { return }
            withAnimation(.linear(duration: 0.35)) { shakes[new.cell, default: 0] += 1 }
        }
        .sensoryFeedback(.selection, trigger: store.selected)
        .sensoryFeedback(.impact(weight: .light), trigger: store.lastMove)
        .sensoryFeedback(.error, trigger: store.refused)
        .sensoryFeedback(.success, trigger: pop)
    }

    private var menu: some View {
        Menu {
            Button("Restart", systemImage: "arrow.counterclockwise") { confirmRestart = true }
                .disabled(store.game?.canUndo != true)
            if !inMatch {
                Button("End Game", systemImage: "flag.checkered") { confirmFinish = true }
                    .disabled(store.game?.over != false)
                Button("Abandon Board", systemImage: "xmark.bin", role: .destructive) { confirmAbandon = true }
                    .disabled(store.game?.over != false)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    // MARK: Layout

    private func content(_ game: HexesGame) -> some View {
        let settled = !animating && pending == nil
        return ZStack {
            VStack(spacing: 10) {
                scores(game)
                GeometryReader { geo in
                    board(game, layout: HexLayout(game: game, size: geo.size))
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { boardFrame = $0 }
                .padding(.horizontal, 8)
                if !game.over {
                    notice(game)
                        .frame(minHeight: 56)
                        .padding(.horizontal)
                    controls(game)
                        .padding(.horizontal)
                        .comfortableWidth(600)
                }
            }
            .padding(.bottom, 8)
            if game.over && settled {
                OverCard(game: game, actions: !inMatch,
                         onAnother: { Task { await store.start(level: game.level.id) } },
                         onDone: { dismiss() })
                    .theEnd()
                    .frame(maxWidth: 440)
                    .padding(24)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.45), value: game.over && settled)
    }

    private func scores(_ game: HexesGame) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(game.score)")
                    .font(NightSky.font(40, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(game.score)))
                    .animation(.snappy, value: game.score)
                Text("of \(game.total) tiles flown")
                    .font(NightSky.font(15, italic: true))
                    .foregroundStyle(NightSky.mist)
                Spacer()
                Text("\(game.moves) move\(game.moves == 1 ? "" : "s")")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(NightSky.mist)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: game.moves)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(NightSky.glass.opacity(0.8))
                    Capsule()
                        .fill(LinearGradient(colors: [NightSky.starlight, NightSky.moon], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * CGFloat(game.score) / CGFloat(max(game.total, 1)))
                        .shadow(color: NightSky.moon.opacity(0.7), radius: 4)
                }
            }
            .frame(height: 5)
            .animation(.spring(duration: 0.6), value: game.score)
        }
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
    }

    // MARK: The board

    private func board(_ game: HexesGame, layout: HexLayout) -> some View {
        let stacks = shown ?? pending?.before ?? game.stacks
        let picking = store.selected != nil && !animating
        return ZStack {
            ForEach(game.cells.indices, id: \.self) { i in
                let target = picking && stacks[i].isEmpty
                Hexagon()
                    .fill(target ? NightSky.starlight.opacity(0.16) : NightSky.glass.opacity(0.55))
                    .overlay(Hexagon().stroke(NightSky.starlight.opacity(target ? 0.55 : 0.16), lineWidth: target ? 1.5 : 1))
                    .frame(width: layout.hex * sqrt(3) * 0.95, height: layout.hex * 2 * HexLayout.squash * 0.95)
                    .position(layout.center(i))
                    .modifier(Shake(amount: CGFloat(shakes[i] ?? 0)))
                    .animation(.easeOut(duration: 0.2), value: target)
            }

            ForEach(game.cells.indices, id: \.self) { i in
                stack(i, stacks[i], layout: layout)
                    .modifier(Shake(amount: CGFloat(shakes[i] ?? 0)))
                    .accessibilityElement()
                    .accessibilityLabel(describe(i, stacks[i]))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { Task { await store.tap(i) } }
            }

            ForEach(flyers) { flyer in
                FlyingTile(flyer: flyer, radius: layout.tile, thickness: layout.thickness)
            }

            if let pop {
                PopView(pop: pop, gem: Gem.of(pop.colour))
                    .position(layout.spot(pop.cell, 3))
                    .id(pop.id)
                    .allowsHitTesting(false)
            }

            // Tap targets: each cell's hexagon, and the stack above it.
            ForEach(game.cells.indices, id: \.self) { i in
                Hexagon()
                    .fill(Color.white.opacity(0.001))
                    .frame(width: layout.hex * sqrt(3), height: layout.hex * 2 * HexLayout.squash)
                    .position(layout.center(i))
                    .onTapGesture { tap(i) }
                    .accessibilityHidden(true)
            }
        }
    }

    /// A cell's tiles, bottom first; if it's picked up, its top run lifted
    /// and glowing.
    private func stack(_ cell: Int, _ tiles: [Int], layout: HexLayout) -> some View {
        let picked = store.selected == cell && !animating
        let run = tiles.last.map { c in tiles.reversed().prefix { $0 == c }.count } ?? 0
        return ZStack {
            ForEach(tiles.indices, id: \.self) { k in
                let lifted = picked && k >= tiles.count - run
                HexTile(colour: tiles[k], radius: layout.tile, thickness: layout.thickness, symbol: k == tiles.count - 1)
                    .shadow(color: lifted ? Gem.of(tiles[k]).color.opacity(0.9) : .black.opacity(k == 0 ? 0.5 : 0), radius: lifted ? 8 : 3, y: lifted ? 0 : 2)
                    .position(layout.spot(cell, k))
                    .offset(y: lifted ? -layout.hex * 0.45 : 0)
                    .animation(.spring(duration: 0.28, bounce: 0.4), value: picked)
            }
        }
    }

    private func tap(_ cell: Int) {
        guard !animating else { return }
        Task { await store.tap(cell) }
    }

    private func describe(_ cell: Int, _ tiles: [Int]) -> String {
        guard !tiles.isEmpty else { return "Cell \(cell + 1): empty" }
        var runs: [(Int, Int)] = []
        for c in tiles.reversed() {
            if let last = runs.last, last.0 == c { runs[runs.count - 1].1 += 1 } else { runs.append((c, 1)) }
        }
        let text = runs.map { "\($0.1) \(Gem.of($0.0).name)" }.joined(separator: " on ")
        return "Cell \(cell + 1): \(text)" + (store.selected == cell ? ". Picked up" : "")
    }

    // MARK: The move

    /// Plays out `store.lastMove`: the run hops over, the matching runs
    /// around hop on, a big enough pile flies away, then each merge of the
    /// chain hops (and flies) in turn. Until it's done, the board shows the
    /// stacks as they were along the way.
    private func animate() async {
        guard let played = pending else { return }
        let move = played.move
        guard let game = store.game, boardFrame.width > 0, !reduceMotion else {
            if move.points > 0 { pop = Pop(cell: move.to, points: move.points, colour: move.colour) }
            done = played.id
            return
        }
        let layout = HexLayout(game: game, size: boardFrame.size)
        animating = true
        defer {
            shown = nil
            flyers = []
            animating = false
            done = played.id
        }
        var stacks = played.before
        guard await hop(&stacks, from: move.from, to: move.to, count: move.moved, layout: layout, duration: 0.34, stagger: 0.06) else { return }
        for gather in move.gathered {
            guard await hop(&stacks, from: gather.from, to: move.to, count: gather.count, layout: layout, duration: 0.28, stagger: 0.045) else { return }
        }
        if move.cleared > 0 {
            guard await flyAway(&stacks, cell: move.to, colour: move.colour, layout: layout) else { return }
        }
        for step in move.chain {
            // A beat between merges, so each one reads as its own.
            try? await Task.sleep(for: .milliseconds(120))
            guard await hop(&stacks, from: step.from, to: step.to, count: step.count, layout: layout, duration: 0.3, stagger: 0.05)
            else { return }
            if step.cleared > 0 {
                guard await flyAway(&stacks, cell: step.to, colour: step.colour, layout: layout) else { return }
            }
        }
    }

    /// The pile on `cell` flies up, up and away, top tile first. False if
    /// the animation was cancelled.
    private func flyAway(_ stacks: inout [[Int]], cell: Int, colour: Int, layout: HexLayout) async -> Bool {
        let pile = stacks[cell]
        stacks[cell] = []
        shown = stacks
        let sky = -(boardFrame.minY + layout.hex * 3)
        var seed = UInt64(truncatingIfNeeded: cell &* 7919 &+ pile.count)
        flyers = pile.indices.reversed().enumerated().map { order, k in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let sway = (Double(seed >> 33) / Double(1 << 31) - 0.5) * layout.hex * 4
            let start = layout.spot(cell, k)
            return Flyer(colour: pile[k], from: start, to: CGPoint(x: start.x + sway, y: sky),
                         delay: Double(order) * 0.04, duration: 0.75, kind: .sky)
        }
        pop = Pop(cell: cell, points: pile.count, colour: colour)
        try? await Task.sleep(for: .seconds(0.75 + 0.04 * Double(pile.count)))
        flyers = []
        return !Task.isCancelled
    }

    /// The top `count` tiles of `from` hop onto `to`, top tile first.
    /// False if the animation was cancelled (another move, an undo).
    private func hop(_ stacks: inout [[Int]], from: Int, to: Int, count: Int, layout: HexLayout,
                     duration: Double, stagger: Double) async -> Bool {
        guard count > 0, stacks[from].count >= count else { return !Task.isCancelled }
        let base = stacks[from].count - count
        let run = Array(stacks[from][base...])
        let landing = stacks[to].count
        stacks[from].removeLast(count)
        shown = stacks
        flyers = (0..<count).map { k in
            Flyer(colour: run[count - 1 - k], from: layout.spot(from, base + count - 1 - k), to: layout.spot(to, landing + k),
                  delay: Double(k) * stagger, duration: duration, kind: .hop)
        }
        try? await Task.sleep(for: .seconds(duration + stagger * Double(count - 1)))
        stacks[to] += run
        shown = stacks
        flyers = []
        return !Task.isCancelled
    }

    // MARK: Notices and controls

    @ViewBuilder
    private func notice(_ game: HexesGame) -> some View {
        if game.stuck && !animating {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").font(.title3).foregroundStyle(.orange)
                Text("No empty cell left to move to. Undo, or end the game for \(game.score) points.")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("End") { confirmFinish = true }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
            }
            .nightCard()
        } else if let selected = store.selected, let top = game.top(selected) {
            let gem = Gem.of(top.colour)
            Label("Tap an empty cell to move \(top.run == 1 ? "the" : "the \(top.run)") \(gem.name) tile\(top.run == 1 ? "" : "s").",
                  systemImage: gem.symbol)
                .font(.footnote)
                .foregroundStyle(NightSky.mist)
        } else if game.moves == 0 {
            Text("Tap a stack to pick it up, then tap an empty cell. Matching tiles touching it pile on; ten of a colour fly away.")
                .font(.footnote)
                .foregroundStyle(NightSky.mist)
                .multilineTextAlignment(.center)
        } else {
            Color.clear.frame(height: 1)
        }
    }

    private func controls(_ game: HexesGame) -> some View {
        HStack(spacing: 12) {
            NightButton(title: "Undo", systemImage: "arrow.uturn.backward", enabled: game.canUndo && !animating) {
                Task { await store.undo() }
            }
            NightButton(title: "Restart", systemImage: "arrow.counterclockwise", enabled: game.canUndo && !animating) {
                confirmRestart = true
            }
            NightButton(title: "End", systemImage: "flag.checkered", enabled: !animating) {
                confirmFinish = true
            }
        }
    }
}

/// Where each cell and tile goes: pointy-topped hexagons, rows half a cell
/// apart, the board seen a little from the front (rows `squash`ed closer),
/// with room above the top row for its stacks.
struct HexLayout {
    let cells: [[Int]]
    let size: CGSize
    /// Centre to corner of a cell.
    let hex: CGFloat

    /// How much closer rows are than they'd be seen from straight above.
    static let squash: CGFloat = 0.82
    /// Room above the board for stacks, in cells.
    static let headroom: CGFloat = 2

    init(game: HexesGame, size: CGSize) {
        cells = game.cells
        self.size = size
        let radius = CGFloat(game.level.radius)
        let across = (2 * radius + 1) * sqrt(3)
        let tall = (3 * radius + 2) * Self.squash + Self.headroom
        hex = max(1, min(size.width / across, size.height / tall))
    }

    /// A tile's radius: a little inside its cell.
    var tile: CGFloat { hex * 0.88 }
    /// How much of a tile's edge shows, and how far each tile sits above
    /// the one below.
    var thickness: CGFloat { hex * 0.22 }

    func center(_ i: Int) -> CGPoint {
        let (q, r) = (CGFloat(cells[i][0]), CGFloat(cells[i][1]))
        return CGPoint(x: size.width / 2 + sqrt(3) * hex * (q + r / 2),
                       y: size.height / 2 + 1.5 * hex * r * Self.squash + hex * Self.headroom / 2)
    }

    /// Where the `height`th tile of a cell's stack goes (0 at the bottom).
    func spot(_ cell: Int, _ height: Int) -> CGPoint {
        let c = center(cell)
        return CGPoint(x: c.x, y: c.y - thickness * CGFloat(height))
    }
}

/// A tile in the air: hopping from stack to stack, or flying off to the sky.
struct Flyer: Identifiable {
    enum Kind { case hop, sky }
    let id = UUID()
    let colour: Int
    let from: CGPoint
    let to: CGPoint
    let delay: Double
    let duration: Double
    let kind: Kind
}

/// A pile that flew away.
struct Pop: Equatable {
    let cell: Int
    let points: Int
    let colour: Int
    let id = UUID()
}

private struct FlyingTile: View {
    let flyer: Flyer
    let radius: CGFloat
    let thickness: CGFloat
    @State private var t: CGFloat = 0

    var body: some View {
        HexTile(colour: flyer.colour, radius: radius, thickness: thickness)
            .modifier(Flight(t: t, flyer: flyer, arc: radius * 1.6))
            .allowsHitTesting(false)
            .onAppear {
                let curve: Animation = flyer.kind == .hop ? .easeInOut(duration: flyer.duration) : .easeIn(duration: flyer.duration)
                withAnimation(curve.delay(flyer.delay)) { t = 1 }
            }
    }
}

/// A flyer `t` of the way along: a hop arcs over and flips; a flight to the
/// sky rises, spins, shrinks and fades, leaving a glow.
private struct Flight: ViewModifier, Animatable {
    var t: CGFloat
    let flyer: Flyer
    let arc: CGFloat

    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }

    func body(content: Content) -> some View {
        let (dx, dy) = (flyer.to.x - flyer.from.x, flyer.to.y - flyer.from.y)
        switch flyer.kind {
        case .hop:
            content
                .rotation3DEffect(.degrees(180 * t), axis: (x: -dy, y: dx, z: 0), perspective: 0.5)
                .position(x: flyer.from.x + dx * t, y: flyer.from.y + dy * t - sin(.pi * t) * arc)
        case .sky:
            content
                .shadow(color: Gem.of(flyer.colour).color.opacity(Double(t)), radius: 10 * t)
                .rotationEffect(.degrees(Double(t) * (dx >= 0 ? 160 : -160)))
                .scaleEffect(1 - 0.6 * t)
                .opacity(Double(1 - t * t))
                .position(x: flyer.from.x + dx * t, y: flyer.from.y + dy * t)
        }
    }
}

/// "+10" rising from where a pile flew, and sparkles bursting out.
private struct PopView: View {
    let pop: Pop
    let gem: Gem
    @State private var burst = false
    @State private var risen = false

    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { i in
                let angle = Double(i) / 12 * 2 * .pi
                Image(systemName: i % 2 == 0 ? "sparkle" : "star.fill")
                    .font(.system(size: i % 2 == 0 ? 14 : 8))
                    .foregroundStyle(i % 3 == 0 ? NightSky.moon : gem.color.mix(with: .white, by: 0.3))
                    .offset(x: burst ? cos(angle) * 70 : 0, y: burst ? sin(angle) * 70 : 0)
                    .scaleEffect(burst ? 0.4 : 1.2)
                    .opacity(burst ? 0 : 1)
            }
            Text("+\(pop.points)")
                .font(NightSky.font(34, weight: .bold))
                .foregroundStyle(NightSky.moon)
                .shadow(color: gem.color, radius: 8)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 2)
                .scaleEffect(risen ? 1 : 0.4)
                .offset(y: risen ? -60 : 0)
                .opacity(risen ? 0 : 1)
                .animation(.easeOut(duration: 1.2), value: risen)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.7)) { burst = true }
            risen = true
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

private struct NightButton: View {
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
            .foregroundStyle(enabled ? NightSky.starlight : NightSky.mist.opacity(0.5))
            .background(NightSky.glass.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(NightSky.starlight.opacity(enabled ? 0.35 : 0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

private struct OverCard: View {
    let game: HexesGame
    /// Another board, or done (not in a match).
    var actions = true
    var onAnother: () -> Void
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(NightSky.moon)
                Text(game.cleared ? "Board cleared!" : "The spell is spent")
                    .font(NightSky.font(28, weight: .bold, italic: true))
                Image(systemName: "sparkles").foregroundStyle(NightSky.moon)
            }
            .shadow(color: NightSky.moon.opacity(0.6), radius: 10)
            Text("\(game.score)")
                .font(NightSky.font(56, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(NightSky.moon)
            Text(game.cleared ? "Every tile flown, in \(game.moves) moves" : "\(game.score) of \(game.total) tiles flown")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(NightSky.mist)
            if actions {
                HStack {
                    Button("Another Board", action: onAnother)
                        .buttonStyle(.borderedProminent)
                        .tint(NightSky.starlight.opacity(0.9))
                        .foregroundStyle(NightSky.midnight)
                    Button("Done", action: onDone)
                        .buttonStyle(.bordered)
                        .tint(NightSky.starlight)
                }
                .padding(.top, 4)
            }
            PastGamesLink(game: .hexes)
        }
        .foregroundStyle(NightSky.starlight)
        .frame(maxWidth: .infinity)
        .padding(22)
        .background(NightSky.midnight.opacity(0.92), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(NightSky.starlight.opacity(0.45), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 8)
    }
}
