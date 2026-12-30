import SwiftUI

/// Playing: the score, the tray (the board), and the three pieces in hand
/// to drag onto it. While a piece is dragged it rides a little above your
/// finger, a ghost shows where it would land, and the lines it would clear
/// light up.
struct BlocksGameView: View {
    @Bindable var store: BlocksStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inMatch) private var inMatch
    @State private var drag: Drag?
    /// The board's cells, in the "blocks" coordinate space.
    @State private var boardFrame: CGRect = .zero
    @State private var confirmNew = false
    @State private var refused = 0

    private static let space = "blocks"
    /// How far above the finger a dragged piece rides, so it can be seen.
    private static let lift: CGFloat = 44
    private static let gap: CGFloat = 3

    struct Drag: Equatable {
        let slot: Int
        let location: CGPoint
    }

    var body: some View {
        Group {
            if let game = store.game {
                content(game)
            } else {
                ContentUnavailableView("No game", systemImage: "square.grid.3x3")
            }
        }
        .toyScreen(title: "Toy Blocks")
        .toolbar {
            if !inMatch { ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("New Game", systemImage: "arrow.counterclockwise") {
                        if store.game?.over == false { confirmNew = true } else { Task { await store.start() } }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            } }
        }
        .confirmationDialog("Start a new game?", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("Start", role: .destructive) { Task { await store.start() } }
        } message: {
            Text("This game's score will be lost.")
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: store.game?.pieces)
        .sensoryFeedback(.success, trigger: store.lastClear)
        .sensoryFeedback(.warning, trigger: refused)
        .sensoryFeedback(.selection, trigger: target.map { $0.row * 100 + $0.col })
    }

    private func content(_ game: BlocksGame) -> some View {
        ZStack {
            RoomReader { room in
                if room.wide {
                    HStack(spacing: 20) {
                        board(game)
                        VStack(spacing: 16) {
                            scores(game)
                            hand(game, room)
                        }
                        .frame(width: 280)
                    }
                    .padding(16)
                } else {
                    VStack(spacing: 16) {
                        scores(game)
                        board(game)
                            .padding(.horizontal, 12)
                        Spacer(minLength: 0)
                        hand(game, room)
                            .padding(.horizontal, 12)
                            .padding(.bottom, 12)
                            .comfortableWidth(720)
                    }
                }
            }
            floatingPiece(game)
            if game.over {
                GameOverCard(score: game.score, best: inMatch ? nil : store.best, newBest: store.newBest && !inMatch, lines: game.lines,
                             actions: !inMatch,
                             onAgain: { Task { await store.start() } }, onDone: { dismiss() })
                    .theEnd()
                    .frame(maxWidth: 420)
                    .padding(28)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .coordinateSpace(.named(Self.space))
        .animation(.spring(duration: 0.35), value: game.over)
    }

    // MARK: Score

    private func scores(_ game: BlocksGame) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Score").font(.caption.weight(.bold)).foregroundStyle(ToyBox.ink.opacity(0.6))
                Text("\(game.score)")
                    .font(ToyBox.font(40))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(game.score)))
                    .animation(.snappy, value: game.score)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text("Best").font(.caption.weight(.bold)).foregroundStyle(ToyBox.ink.opacity(0.6))
                Text(store.best.map { "\(max($0, game.score))" } ?? "–")
                    .font(ToyBox.font(22))
                    .monospacedDigit()
            }
        }
        .foregroundStyle(ToyBox.ink)
        .padding(.horizontal, 20)
    }

    // MARK: Board

    /// Where the dragged piece would land, if it fits there.
    private var target: (row: Int, col: Int)? {
        guard let drag, let game = store.game, let piece = game.hand[drag.slot], boardFrame.width > 0 else { return nil }
        let pitch = boardFrame.width / CGFloat(game.size)
        let origin = topLeft(of: piece.shape, at: drag.location, pitch: pitch)
        let col = Int(((origin.x - boardFrame.minX) / pitch).rounded())
        let row = Int(((origin.y - boardFrame.minY) / pitch).rounded())
        return game.fits(piece.shape, row: row, col: col) ? (row, col) : nil
    }

    /// A dragged piece's top-left: centred across the finger, sitting `lift` above it.
    private func topLeft(of shape: BlocksShape, at finger: CGPoint, pitch: CGFloat) -> CGPoint {
        CGPoint(x: finger.x - CGFloat(shape.cols) * pitch / 2, y: finger.y - CGFloat(shape.rows) * pitch - Self.lift)
    }

    private func board(_ game: BlocksGame) -> some View {
        GeometryReader { geo in
            let side = geo.size.width
            let pitch = side / CGFloat(game.size)
            let ghost: (shape: BlocksShape, row: Int, col: Int)? = {
                guard let drag, let t = target, let piece = game.hand[drag.slot] else { return nil }
                return (piece.shape, t.row, t.col)
            }()
            let lit = ghost.map { game.wouldClear($0.shape, row: $0.row, col: $0.col) } ?? ([], [])

            ZStack(alignment: .topLeading) {
                ForEach(0..<(game.size * game.size), id: \.self) { i in
                    let (r, c) = (i / game.size, i % game.size)
                    let glowing = lit.rows.contains(r) || lit.cols.contains(c)
                    Group {
                        if let kind = game.board[i] {
                            ToyBlock(kind: kind, size: pitch - Self.gap)
                                .brightness(glowing ? 0.18 : 0)
                                .scaleEffect(glowing ? 1.05 : 1)
                        } else {
                            RoundedRectangle(cornerRadius: pitch * 0.18)
                                .fill(glowing ? ToyBox.paint(1).opacity(0.45) : ToyBox.well.opacity(0.35))
                                .frame(width: pitch - Self.gap, height: pitch - Self.gap)
                        }
                    }
                    .offset(x: CGFloat(c) * pitch + Self.gap / 2, y: CGFloat(r) * pitch + Self.gap / 2)
                    .animation(.easeOut(duration: 0.15), value: glowing)
                }
                if let ghost {
                    ToyPiece(shape: ghost.shape, cell: pitch, gap: Self.gap)
                        .opacity(0.4)
                        .offset(x: CGFloat(ghost.col) * pitch, y: CGFloat(ghost.row) * pitch)
                        .allowsHitTesting(false)
                }
                if let clear = store.lastClear {
                    ClearBurst(clear: clear, size: game.size, pitch: pitch, gap: Self.gap)
                        .id(clear.id)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { boardFrame = $0 }
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 18)
                .fill(LinearGradient(colors: [ToyBox.maple, ToyBox.mapleDark], startPoint: .top, endPoint: .bottom))
                .shadow(color: ToyBox.ink.opacity(0.25), radius: 8, y: 4)
        }
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(ToyBox.walnut.opacity(0.35), lineWidth: 1.5))
    }

    // MARK: Hand

    /// The pieces: in a row, or down the side on a wide screen.
    private func hand(_ game: BlocksGame, _ room: Room) -> some View {
        // Small enough that a line of five fits its slot either way round.
        let most: CGFloat = room.wide ? min(32, (room.size.height - 200) / 15 - 4) : room.roomy ? 32 : 22
        let small = min(most, max(12, (boardFrame.width / CGFloat(game.size)) * 0.48))
        let layout = room.wide ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(game.hand.indices, id: \.self) { slot in
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(ToyBox.cream.opacity(0.6))
                    if let piece = game.hand[slot] {
                        ToyPiece(shape: piece.shape, cell: small, gap: 2)
                            // Whether it fits anywhere isn't shown: that's for the player to see coming.
                            .opacity(drag?.slot == slot ? 0 : 1)
                            .accessibilityLabel("\(piece.shape.name) piece")
                    }
                }
                .frame(height: small * 5 + 20)
                .contentShape(Rectangle())
                .gesture(game.hand[slot] == nil || game.over ? nil : dragGesture(slot))
            }
        }
    }

    private func dragGesture(_ slot: Int) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in drag = Drag(slot: slot, location: value.location) }
            .onEnded { _ in
                let landing = target
                drag = nil
                guard let landing else {
                    refused += 1
                    return
                }
                Task {
                    if await !store.place(slot: slot, row: landing.row, col: landing.col) { refused += 1 }
                }
            }
    }

    /// The dragged piece, full size, riding above the finger.
    @ViewBuilder
    private func floatingPiece(_ game: BlocksGame) -> some View {
        if let drag, let piece = game.hand[drag.slot], boardFrame.width > 0 {
            let pitch = boardFrame.width / CGFloat(game.size)
            let origin = topLeft(of: piece.shape, at: drag.location, pitch: pitch)
            ToyPiece(shape: piece.shape, cell: pitch, gap: Self.gap)
                .shadow(color: ToyBox.ink.opacity(0.35), radius: 10, y: 8)
                .position(x: origin.x + CGFloat(piece.shape.cols) * pitch / 2, y: origin.y + CGFloat(piece.shape.rows) * pitch / 2)
                .allowsHitTesting(false)
        }
    }
}

/// The blocks a piece cleared, popping and fading, and what it scored.
private struct ClearBurst: View {
    let clear: BlocksStore.Clear
    let size: Int
    let pitch: CGFloat
    let gap: CGFloat
    /// The cleared blocks have popped.
    @State private var popped = false
    /// The score's in, then risen away.
    @State private var shown = false
    @State private var risen = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(clear.blocks, id: \.index) { block in
                ToyBlock(kind: block.kind, size: pitch - gap)
                    .scaleEffect(popped ? 1.4 : 1)
                    .opacity(popped ? 0 : 1)
                    .offset(x: CGFloat(block.index % size) * pitch + gap / 2, y: CGFloat(block.index / size) * pitch + gap / 2)
            }
            VStack(spacing: 0) {
                if clear.bonus > 0 {
                    Text(clear.boardClears > 1 ? "All clear ×\(clear.boardClears)!" : "All clear!")
                        .font(ToyBox.font(36))
                        .foregroundStyle(ToyBox.paint(1))
                    Text("+\(clear.bonus) bonus")
                        .font(ToyBox.font(24))
                        .foregroundStyle(ToyBox.paint(3))
                } else if clear.multiplier > 1 {
                    Text(cheer)
                        .font(ToyBox.font(30))
                        .foregroundStyle(ToyBox.paint(4))
                }
                Text("+\(clear.points)" + (clear.multiplier > 1 ? "  ×\(clear.multiplier)" : ""))
                    .font(ToyBox.font(clear.multiplier > 1 || clear.bonus > 0 ? 34 : 26))
                    .foregroundStyle(ToyBox.paint(6))
            }
            .shadow(color: .white, radius: 0, x: 2, y: 2)
            .shadow(color: ToyBox.ink.opacity(0.4), radius: 4, y: 2)
            .frame(width: pitch * CGFloat(size), height: pitch * CGFloat(size))
            .scaleEffect(shown ? 1 : 0.5)
            .offset(y: risen ? -70 : 0)
            .opacity(risen || !shown ? 0 : 1)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.4)) { popped = true }
            withAnimation(.spring(duration: 0.35, bounce: 0.5)) { shown = true }
            withAnimation(.easeIn(duration: 0.7).delay(clear.bonus > 0 ? 1.6 : 0.9)) { risen = true }
        }
    }

    private var cheer: String {
        switch clear.multiplier {
        case 2: "Double!"
        case 3: "Triple!"
        case 4: "Quadruple!"
        default: "Mega!"
        }
    }
}

private struct GameOverCard: View {
    let score: Int
    let best: Int?
    let newBest: Bool
    let lines: Int
    /// Play again, or done (not in a match).
    var actions = true
    var onAgain: () -> Void
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text("No room left!").font(ToyBox.font(28))
            if newBest {
                Label("New best!", systemImage: "star.fill")
                    .font(ToyBox.font(17, weight: .bold))
                    .foregroundStyle(ToyBox.paint(1).mix(with: .black, by: 0.2))
            }
            Text("\(score)").font(ToyBox.font(56)).monospacedDigit()
            Text("\(lines) line\(lines == 1 ? "" : "s") cleared" + (best.map { newBest ? "" : " · best \($0)" } ?? ""))
                .font(.subheadline)
                .foregroundStyle(ToyBox.ink.opacity(0.7))
            if actions { HStack {
                Button("Play Again", action: onAgain)
                    .font(ToyBox.font(18))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(ToyBox.paint(4), in: Capsule())
                    .foregroundStyle(.white)
                Button("Done", action: onDone)
                    .font(ToyBox.font(18, weight: .bold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(ToyBox.cream, in: Capsule())
                    .overlay(Capsule().stroke(ToyBox.mapleDark, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.top, 4) }
            PastGamesLink(game: .blocks)
        }
        .foregroundStyle(ToyBox.ink)
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(ToyBox.cream, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(ToyBox.mapleDark, lineWidth: 1.5))
        .shadow(color: ToyBox.ink.opacity(0.3), radius: 16, y: 8)
    }
}
