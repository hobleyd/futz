import SwiftUI

/// Playing a board: tap a stack to pick it up (its top run lifts), then an
/// empty cell. The run hops over tile by tile, flipping as it goes; then the
/// matching runs around it hop on; ten or more and the pile flies off into
/// the sky. Then the merges the board makes by itself play out, one by one.
/// Drag to spin the board round and tilt it (a flick keeps it spinning).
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
    @State private var shakes = HexLevels()
    /// Which way the board's turned.
    @State private var motion = HexMotion.still(HexSpin())
    /// How it was turned when the finger went down, once that's moved enough to be a drag.
    @State private var held: HexSpin?
    /// The finger caught the board as it spun, so it isn't a tap.
    @State private var caught = false
    /// Goes back to false even if the drag's cancelled.
    @GestureState private var dragging = false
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
            withAnimation(.linear(duration: 0.35)) { shakes[new.cell] += 1 }
        }
        .onChange(of: dragging) { _, now in
            if !now {
                held = nil
                caught = false
            }
        }
        .task(id: motion) {
            guard motion.duration > 0 else { return }
            try? await Task.sleep(for: .seconds(motion.duration))
            if !Task.isCancelled { motion = .still(motion.spin(at: .distantFuture)) }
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

    /// Turned away from where it started (or coasting away), the board gets a
    /// button that turns it back.
    private var turned: Bool { !motion.spin(at: .distantFuture).isHome }

    private func turnBack() {
        motion = reduceMotion ? .still(HexSpin()) : .home(from: motion.spin(at: Date()), at: Date())
    }

    private var recentre: some View {
        Button(action: turnBack) {
            Image(systemName: "scope")
                .font(.body.weight(.semibold))
                .foregroundStyle(NightSky.starlight)
                .frame(width: 40, height: 40)
                .background(NightSky.glass.opacity(0.7), in: Circle())
                .overlay(Circle().stroke(NightSky.starlight.opacity(0.35), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Turn Board Back")
        .padding(8)
        .opacity(turned ? 1 : 0)
        .scaleEffect(turned ? 1 : 0.6)
        .allowsHitTesting(turned)
        .accessibilityHidden(!turned)
        .animation(.spring(duration: 0.3), value: turned)
    }

    // MARK: Layout

    private func content(_ game: HexesGame) -> some View {
        let settled = !animating && pending == nil
        return ZStack {
            VStack(spacing: 10) {
                scores(game)
                GeometryReader { geo in
                    board(game, layout: HexLayout(cells: game.cells, radius: game.level.radius, size: geo.size))
                }
                .overlay(alignment: .bottomTrailing) { recentre }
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

    private func board(_ game: HexesGame, layout dealt: HexLayout) -> some View {
        let stacks = shown ?? pending?.before ?? game.stacks
        let picked = animating ? nil : store.selected
        return TimelineView(.animation(paused: motion.duration == 0)) { _ in
            let layout = dealt.seen(motion.spin(at: Date()))
            ZStack {
                HexBoard(layout: layout, stacks: stacks, lifts: HexLevels(only: picked), targets: picked == nil ? 0 : 1, shakes: shakes)
                    .animation(.spring(duration: 0.28, bounce: 0.4), value: picked)

                ForEach(flyers) { flyer in
                    FlyingTile(flyer: flyer, layout: layout, sky: -(boardFrame.minY + layout.hex * 3))
                }

                if let pop {
                    PopView(pop: pop, gem: Gem.of(pop.colour))
                        .position(layout.spot(pop.cell, 3))
                        .id(pop.id)
                }
            }
            .allowsHitTesting(false)
        }
        .frame(width: dealt.size.width, height: dealt.size.height)
        .contentShape(Rectangle())
        .gesture(drag(dealt, heights: stacks.map(\.count)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Board")
        .accessibilityChildren {
            ForEach(game.cells.indices, id: \.self) { i in
                Button(describe(i, stacks[i])) { tap(i) }
            }
        }
    }

    /// A drag turns the board; a tap picks a stack up, or puts it down.
    private func drag(_ layout: HexLayout, heights: [Int]) -> some Gesture {
        // A finger across half the board spins it about a quarter.
        let radians = 3.4 / max(1, min(layout.size.width, layout.size.height))
        return DragGesture(minimumDistance: 0)
            .updating($dragging) { _, state, _ in state = true }
            .onChanged { value in
                if motion.duration > 0 {
                    motion = .still(motion.spin(at: Date()))
                    caught = true
                }
                let d = value.translation
                if held == nil {
                    guard hypot(d.width, d.height) > 9 else { return }
                    held = motion.spin(at: Date())
                }
                guard let held else { return }
                motion = .still(held.dragged(by: CGSize(width: d.width * radians, height: d.height * radians)))
            }
            .onEnded { value in
                let spin = motion.spin(at: Date())
                if held != nil {
                    if !reduceMotion { motion = .coasting(from: spin, speed: value.velocity.width * radians, at: Date()) }
                } else if !caught, let cell = layout.seen(spin).cell(at: value.startLocation, heights: heights) {
                    tap(cell)
                }
                held = nil
                caught = false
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
        guard !reduceMotion else {
            if move.points > 0 { pop = Pop(cell: move.to, points: move.points, colour: move.colour) }
            done = played.id
            return
        }
        animating = true
        defer {
            shown = nil
            flyers = []
            animating = false
            done = played.id
        }
        var stacks = played.before
        guard await hop(&stacks, from: move.from, to: move.to, count: move.moved, duration: 0.34, stagger: 0.06) else { return }
        for gather in move.gathered {
            guard await hop(&stacks, from: gather.from, to: move.to, count: gather.count, duration: 0.28, stagger: 0.045) else { return }
        }
        if move.cleared > 0 {
            guard await flyAway(&stacks, cell: move.to, colour: move.colour) else { return }
        }
        for step in move.chain {
            // A beat between merges, so each one reads as its own.
            try? await Task.sleep(for: .milliseconds(120))
            guard await hop(&stacks, from: step.from, to: step.to, count: step.count, duration: 0.3, stagger: 0.05)
            else { return }
            if step.cleared > 0 {
                guard await flyAway(&stacks, cell: step.to, colour: step.colour) else { return }
            }
        }
    }

    /// The pile on `cell` flies up, up and away, top tile first. False if
    /// the animation was cancelled.
    private func flyAway(_ stacks: inout [[Int]], cell: Int, colour: Int) async -> Bool {
        let pile = stacks[cell]
        stacks[cell] = []
        shown = stacks
        var seed = UInt64(truncatingIfNeeded: cell &* 7919 &+ pile.count)
        flyers = pile.indices.reversed().enumerated().map { order, k in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let sway = (Double(seed >> 33) / Double(1 << 31) - 0.5) * 4
            return Flyer(colour: pile[k], from: .init(cell: cell, up: k), to: .sky(sway: sway),
                         delay: Double(order) * 0.04, duration: 0.75)
        }
        pop = Pop(cell: cell, points: pile.count, colour: colour)
        try? await Task.sleep(for: .seconds(0.75 + 0.04 * Double(pile.count)))
        flyers = []
        return !Task.isCancelled
    }

    /// The top `count` tiles of `from` hop onto `to`, top tile first.
    /// False if the animation was cancelled (another move, an undo).
    private func hop(_ stacks: inout [[Int]], from: Int, to: Int, count: Int,
                     duration: Double, stagger: Double) async -> Bool {
        guard count > 0, stacks[from].count >= count else { return !Task.isCancelled }
        let base = stacks[from].count - count
        let run = Array(stacks[from][base...])
        let landing = stacks[to].count
        stacks[from].removeLast(count)
        shown = stacks
        flyers = (0..<count).map { k in
            Flyer(colour: run[count - 1 - k], from: .init(cell: from, up: base + count - 1 - k), to: .stack(.init(cell: to, up: landing + k)),
                  delay: Double(k) * stagger, duration: duration)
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
            Text("Tap a stack to pick it up, then tap an empty cell. Matching tiles touching it pile on; ten of a colour fly away. Drag to spin the board.")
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

/// A number for each cell, which can animate. Any not given are 0.
struct HexLevels: VectorArithmetic {
    private var values: [Double] = []

    init() {}

    /// 1 for `cell`, if there is one, and 0 for the rest.
    init(only cell: Int?) {
        if let cell { self[cell] = 1 }
    }

    subscript(i: Int) -> Double {
        get { values.indices.contains(i) ? values[i] : 0 }
        set {
            if i >= values.count { values += Array(repeating: 0, count: i + 1 - values.count) }
            values[i] = newValue
        }
    }

    static var zero: HexLevels { HexLevels() }
    static func + (a: HexLevels, b: HexLevels) -> HexLevels { a.with(b, +) }
    static func - (a: HexLevels, b: HexLevels) -> HexLevels { a.with(b, -) }
    static func == (a: HexLevels, b: HexLevels) -> Bool {
        (0..<max(a.values.count, b.values.count)).allSatisfy { a[$0] == b[$0] }
    }

    mutating func scale(by k: Double) { values = values.map { $0 * k } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }

    private func with(_ other: HexLevels, _ op: (Double, Double) -> Double) -> HexLevels {
        var out = HexLevels()
        out.values = (0..<max(values.count, other.values.count)).map { op(self[$0], other[$0]) }
        return out
    }
}

/// The cells and the stacks on them, farthest first.
private struct HexBoard: View, Animatable {
    let layout: HexLayout
    let stacks: [[Int]]
    /// How far up each stack's top run is, picked up.
    var lifts: HexLevels
    /// How lit the empty cells are, when there's a stack to put down.
    var targets: Double
    var shakes: HexLevels

    var animatableData: AnimatablePair<HexLevels, AnimatablePair<Double, HexLevels>> {
        get { AnimatablePair(lifts, AnimatablePair(targets, shakes)) }
        set { (lifts, targets, shakes) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    var body: some View {
        // Tall stacks reach out of the board's frame.
        let margin = layout.hex * 5
        Canvas { gc, _ in
            var gc = gc
            gc.translateBy(x: margin, y: margin)
            for i in layout.cells.indices { drawCell(gc, i) }
            for i in layout.order where !stacks[i].isEmpty { drawStack(gc, i) }
        }
        .padding(-margin)
    }

    private func center(_ cell: Int) -> CGPoint {
        let c = layout.center(cell)
        return CGPoint(x: c.x + 6 * sin(shakes[cell] * .pi * 4), y: c.y)
    }

    private func drawCell(_ gc: GraphicsContext, _ i: Int) {
        let on = stacks[i].isEmpty ? min(max(0, targets), 1) : 0
        let cell = Path(polygon: layout.outline.points(at: center(i), radius: layout.hex * 0.95))
        gc.fill(cell, with: .color(NightSky.glass.opacity(0.55)))
        if on > 0 { gc.fill(cell, with: .color(NightSky.starlight.opacity(0.16 * on))) }
        gc.stroke(cell, with: .color(NightSky.starlight.opacity(0.16 + 0.39 * on)), lineWidth: 1 + 0.5 * on)
    }

    /// A cell's tiles, bottom first; if it's picked up, its top run lifted
    /// and glowing.
    private func drawStack(_ gc: GraphicsContext, _ i: Int) {
        let tiles = stacks[i], lift = CGFloat(lifts[i]), c = center(i)
        let run = abs(lift) > 0.001 ? tiles.reversed().prefix { $0 == tiles.last }.count : 0
        gc.fill(Path(polygon: layout.outline.points(at: CGPoint(x: c.x, y: c.y + 2), radius: layout.hex * 0.94)), with: .color(.black.opacity(0.35)))
        for k in tiles.indices {
            let lifted = k >= tiles.count - run
            let at = CGPoint(x: c.x, y: c.y - layout.thickness * CGFloat(k + 1) - (lifted ? layout.hex * 0.45 * layout.upright * lift : 0))
            if lifted && k == tiles.count - run {
                let gem = Gem.of(tiles[k]).color, r = layout.tile * 1.5, shine = Double(min(max(0, lift), 1))
                gc.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)),
                        with: .radialGradient(Gradient(stops: [.init(color: gem.opacity(0.9 * shine), location: 0),
                                                               .init(color: gem.opacity(0.6 * shine), location: 0.55),
                                                               .init(color: gem.opacity(0), location: 1)]),
                                              center: at, startRadius: 0, endRadius: r))
            }
            gc.hexTile(tiles[k], at: at, radius: layout.tile, thickness: layout.thickness, symbol: k == tiles.count - 1, outline: layout.outline)
        }
    }
}

/// A tile in the air: hopping from stack to stack, or flying off to the sky.
struct Flyer: Identifiable {
    /// A place in a stack, `up` tiles from the bottom.
    struct Spot {
        let cell: Int
        let up: Int
    }
    enum Goal {
        case stack(Spot)
        /// The sky, `sway` cells across from where it was.
        case sky(sway: Double)
    }
    let id = UUID()
    let colour: Int
    let from: Spot
    let to: Goal
    let delay: Double
    let duration: Double

    var toSky: Bool {
        if case .sky = to { true } else { false }
    }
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
    let layout: HexLayout
    /// How far up the sky is.
    let sky: CGFloat
    @State private var t: CGFloat = 0

    var body: some View {
        HexTile(colour: flyer.colour, radius: layout.tile, thickness: layout.thickness, outline: layout.outline)
            .modifier(Flight(t: t, flyer: flyer, from: from, to: to, arc: layout.tile * 1.6 * layout.upright))
            .allowsHitTesting(false)
            .onAppear {
                let curve: Animation = flyer.toSky ? .easeIn(duration: flyer.duration) : .easeInOut(duration: flyer.duration)
                withAnimation(curve.delay(flyer.delay)) { t = 1 }
            }
    }

    private var from: CGPoint { layout.spot(flyer.from.cell, flyer.from.up) }

    private var to: CGPoint {
        switch flyer.to {
        case let .stack(spot): layout.spot(spot.cell, spot.up)
        case let .sky(sway): CGPoint(x: from.x + sway * layout.hex, y: sky)
        }
    }
}

/// A flyer `t` of the way along: a hop arcs over and flips; a flight to the
/// sky rises, spins, shrinks and fades, leaving a glow.
private struct Flight: ViewModifier, Animatable {
    var t: CGFloat
    let flyer: Flyer
    let from: CGPoint
    let to: CGPoint
    let arc: CGFloat

    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }

    func body(content: Content) -> some View {
        let (dx, dy) = (to.x - from.x, to.y - from.y)
        if !flyer.toSky {
            content
                .rotation3DEffect(.degrees(180 * t), axis: (x: -dy, y: dx, z: 0), perspective: 0.5)
                .position(x: from.x + dx * t, y: from.y + dy * t - sin(.pi * t) * arc)
        } else {
            content
                .shadow(color: Gem.of(flyer.colour).color.opacity(Double(t)), radius: 10 * t)
                .rotationEffect(.degrees(Double(t) * (dx >= 0 ? 160 : -160)))
                .scaleEffect(1 - 0.6 * t)
                .opacity(Double(1 - t * t))
                .position(x: from.x + dx * t, y: from.y + dy * t)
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
