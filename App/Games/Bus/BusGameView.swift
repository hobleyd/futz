import SwiftUI

/// Playing: the two queues on the pavement, the stops on the road, and the
/// depot below. Everyone and everything is placed by `StreetPlan`, so moving
/// one is a change of place that animates.
struct BusGameView: View {
    @Bindable var store: BusStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmNew = false

    var body: some View {
        Group {
            if let scene = store.scene {
                content(scene)
            } else {
                ContentUnavailableView("No game", systemImage: "bus")
            }
        }
        .streetScreen(title: "Bus Stop")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("New Game", systemImage: "arrow.counterclockwise") {
                        if store.inProgress != nil { confirmNew = true } else { again() }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog("Start a new game?", isPresented: $confirmNew, titleVisibility: .visible) {
            Button("Start", role: .destructive) { again() }
        } message: {
            Text("You'll go back to level \(store.game?.start.level ?? 1).")
        }
        .sensoryFeedback(.impact(weight: .light), trigger: store.scene?.carried)
        .sensoryFeedback(.impact(weight: .medium), trigger: store.scene?.busesLeft)
        .sensoryFeedback(.warning, trigger: store.refused)
        .sensoryFeedback(.success, trigger: store.cleared) { _, new in new != nil }
        .sensoryFeedback(.error, trigger: store.ended) { _, new in new }
    }

    /// Another game, from where this one started.
    private func again() {
        guard let start = store.game?.start.id else { return }
        Task { await store.start(start) }
    }

    private func content(_ scene: BusScene) -> some View {
        ZStack {
            VStack(spacing: 8) {
                status(scene)
                GeometryReader { geo in
                    // Laid out as for a phone, then magnified to fill an iPad.
                    let zoom = StreetPlan.zoom(for: geo.size)
                    let plan = StreetPlan(size: CGSize(width: geo.size.width / zoom, height: geo.size.height / zoom), scene: scene)
                    StreetScene(scene: scene, plan: plan, refused: store.refused) { bus in
                        Task { await store.send(bus) }
                    }
                    .scaleEffect(zoom, anchor: .topLeading)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.38), value: scene)
                    .id("\(store.game?.id ?? "")-\(scene.level)")
                    .transition(.opacity)
                }
            }
            if let level = store.cleared {
                VStack(spacing: 10) {
                    BlindText(text: "Level \(level) done", size: 32)
                    BlindText(text: "Next: level \(level + 1)", size: 20)
                }
                .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            if store.ended {
                Color.black.opacity(0.35).ignoresSafeArea()
                gameOver(scene)
                    .frame(maxWidth: 420)
                    .padding(28)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: store.cleared)
        .animation(.spring(duration: 0.35), value: store.ended)
        .animation(.easeInOut(duration: 0.3), value: scene.level)
    }

    private func status(_ scene: BusScene) -> some View {
        HStack {
            BlindText(text: "Level \(scene.level)")
            Spacer()
            figure("Carried", scene.carried)
            figure("Buses left", scene.busesLeft)
        }
        .padding(.horizontal, 14)
    }

    private func figure(_ name: String, _ value: Int) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text("\(value)").font(Street.font(20)).monospacedDigit().contentTransition(.numericText(value: Double(value)))
            Text(name).font(.caption2.weight(.semibold)).foregroundStyle(Street.ink.opacity(0.7))
        }
        .foregroundStyle(Street.ink)
        .padding(.leading, 12)
        .accessibilityElement(children: .combine)
    }

    // MARK: The end

    private func gameOver(_ scene: BusScene) -> some View {
        let fronts = Set((0..<2).compactMap { scene.waiting($0).first }).sorted()
        return VStack(spacing: 12) {
            BlindText(text: "Not in service", size: 28)
            Text("Next to board: \(fronts.map { Livery.of($0).name.lowercased() }.joined(separator: " and ")). None of the buses at the stops match.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            Text("Level \(scene.level)").font(Street.font(44))
            if store.newBest {
                Label("Your furthest yet", systemImage: "star.fill").font(Street.font(17))
            }
            Text("\(scene.carried) carried" + (store.newBest ? "" : store.best.map { " · furthest level \($0)" } ?? ""))
                .font(.subheadline)
                .foregroundStyle(Street.ink.opacity(0.7))
            HStack {
                Button { again() } label: {
                    Text("Play Again")
                        .padding(.horizontal, 18).padding(.vertical, 11)
                        .background(Livery.of(0).color, in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(.white)
                }
                Button { dismiss() } label: {
                    Text("Done")
                        .padding(.horizontal, 18).padding(.vertical, 11)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Street.ink.opacity(0.4), lineWidth: 1))
                        .contentShape(Rectangle())
                }
            }
            .font(Street.font(18))
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .foregroundStyle(Street.ink)
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(Street.card, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }
}

/// Where everything goes, for the space there is.
private struct StreetPlan {
    static let perRow = 5
    static let rows = 4
    /// People shown in each queue; the rest are counted.
    static let shown = perRow * rows

    let size: CGSize
    /// The middle of the street, where everything stops: all of it on a phone.
    let middle: ClosedRange<CGFloat>
    let lanes: Int
    let stops: Int
    let personRow: CGFloat
    let personScale: CGFloat
    let road: CGRect
    let depot: CGRect
    let depotScale: CGFloat
    let depotRow: CGFloat

    /// The street's no wider than this; the road and depot carry on past it.
    static let widest: CGFloat = 620

    /// How much bigger than a phone's to draw it.
    static func zoom(for size: CGSize) -> CGFloat {
        min(1.9, max(1, min(size.width / 440, size.height / 640)))
    }

    private var width: CGFloat { middle.upperBound - middle.lowerBound }

    /// The middle of the `i`th of `count` equal parts across the street.
    func across(_ i: Int, of count: Int) -> CGFloat {
        middle.lowerBound + width / CGFloat(count) * (CGFloat(i) + 0.5)
    }

    init(size: CGSize, scene: BusScene) {
        self.size = size
        let width = min(size.width, Self.widest)
        middle = (size.width - width) / 2...(size.width + width) / 2
        lanes = max(1, scene.lanes)
        stops = max(1, scene.stops)
        // On a short screen the queues close up first.
        personRow = min(44, max(34, size.height * 0.07))
        personScale = min(1, (personRow - 2) / PersonFigure.size.height)
        let queues = personRow * CGFloat(Self.rows) + 26
        road = CGRect(x: 0, y: queues, width: size.width, height: 118)
        depot = CGRect(x: 0, y: road.maxY + 6, width: size.width, height: max(0, size.height - road.maxY - 6))
        // Parked nose to tail, as big as the fullest lane allows.
        let row = (depot.height - Self.mouth - 6) / CGFloat(max(2, scene.depth))
        depotScale = max(0.3, min((width / CGFloat(lanes) - 10) / BusFigure.size.height, (row - 6) / BusFigure.size.width, 0.9))
        depotRow = min(row, BusFigure.size.width * depotScale + 8)
    }

    /// The front of each queue is at the kerb by the middle of the street;
    /// the queue snakes outwards and back, row by row.
    func person(queue: Int, position: Int) -> CGPoint {
        let i = min(position, Self.shown - 1)
        let (row, along) = (i / Self.perRow, i % Self.perRow)
        let step = row % 2 == 0 ? along : Self.perRow - 1 - along
        let half = size.width / 2
        let pitch = min(46, (width / 2 - 22) / CGFloat(Self.perRow))
        let out = 12 + pitch * (CGFloat(step) + 0.5)
        return CGPoint(x: queue == 0 ? half - out : half + out, y: road.minY - 6 - personRow * (CGFloat(row) + 0.5))
    }

    /// Clear ground between the front of the lanes and the road.
    static let mouth: CGFloat = 34

    func stop(_ s: Int) -> CGPoint {
        CGPoint(x: across(s, of: stops), y: roads.bayY)
    }

    var roads: BusRoad { BusRoad(bayY: road.minY + 34, laneY: road.minY + 90, width: size.width) }

    /// Where a bus parks. (One that's left has driven off from wherever it was.)
    func bus(_ bus: BusScene.Bus, in scene: BusScene) -> BusPose {
        switch bus.place {
        case let .stop(s):
            BusPose(center: stop(s), heading: 0, scale: min(1, (width / CGFloat(stops) - 26) / BusFigure.size.width))
        case let .depot(lane, depth):
            inLane(lane, spot(bus, in: scene) ?? depth, scene)
        case let .waiting(_, lane):
            inLane(lane, spot(bus, in: scene) ?? 0, scene)
        case .gone:
            BusPose(center: .zero, heading: 0, scale: 1)
        }
    }

    /// How many are ahead of a bus in its lane, counting any waiting to pull out.
    func spot(_ bus: BusScene.Bus, in scene: BusScene) -> Int? {
        switch bus.place {
        case let .depot(lane, depth): scene.waitingBuses(lane: lane).count + depth
        case let .waiting(_, lane): scene.waitingBuses(lane: lane).firstIndex(of: bus.id)
        case .stop, .gone: nil
        }
    }

    /// So many from the front of a lane. With a bus waiting to pull out, the
    /// whole lane's rolled up to the road.
    private func inLane(_ lane: Int, _ n: Int, _ scene: BusScene) -> BusPose {
        let up = scene.waitingBuses(lane: lane).isEmpty ? 0 : Self.mouth
        return BusPose(center: CGPoint(x: across(lane, of: lanes),
                                       y: depot.minY + Self.mouth - up + depotRow * (CGFloat(n) + 0.5)),
                       heading: -.pi / 2, scale: depotScale)
    }
}

private struct StreetScene: View {
    let scene: BusScene
    let plan: StreetPlan
    let refused: BusStore.Refusal?
    let onSend: (Int) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ground
            ForEach(0..<2, id: \.self) { queue in queueMarks(queue) }
            ForEach(scene.buses) { bus($0) }
            ForEach(scene.people) { person($0) }
        }
        .frame(width: plan.size.width, height: plan.size.height, alignment: .topLeading)
        .clipped()
    }

    // MARK: The street

    private var ground: some View {
        ZStack(alignment: .topLeading) {
            Canvas { gc, size in
                gc.fill(Path(plan.road), with: .color(Street.asphalt))
                gc.fill(Path(CGRect(x: 0, y: plan.road.minY - 4, width: size.width, height: 4)), with: .color(.white.opacity(0.85)))
                let width = (plan.middle.upperBound - plan.middle.lowerBound) / CGFloat(plan.stops)
                for s in 0..<plan.stops {
                    let bay = CGRect(x: plan.across(s, of: plan.stops) - width / 2 + 4, y: plan.road.minY + 5, width: width - 8, height: 58)
                    gc.stroke(Path(roundedRect: bay, cornerRadius: 4), with: .color(Street.paint), style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
                    gc.draw(Text("BUS STOP").font(Street.font(13)).foregroundStyle(Street.paint.opacity(0.8)), at: CGPoint(x: bay.midX, y: bay.midY))
                }
                // The kerb side's for stopping; the far side's for passing.
                var divider = Path()
                divider.move(to: CGPoint(x: 0, y: plan.road.minY + 66))
                divider.addLine(to: CGPoint(x: size.width, y: plan.road.minY + 66))
                gc.stroke(divider, with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 2, dash: [14, 12]))
                gc.fill(Path(plan.depot), with: .color(Street.depot))
                // Between the lanes, and outside the first and last if there's space.
                let lane = (plan.middle.upperBound - plan.middle.lowerBound) / CGFloat(plan.lanes)
                for l in 0...plan.lanes {
                    let x = plan.middle.lowerBound + lane * CGFloat(l)
                    guard x > 1, x < size.width - 1 else { continue }
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: plan.depot.minY + 28))
                    line.addLine(to: CGPoint(x: x, y: size.height))
                    gc.stroke(line, with: .color(.white.opacity(0.45)), lineWidth: 1.5)
                }
            }
            Text("Depot: tap a front bus")
                .font(Street.font(15))
                .foregroundStyle(.white)
                .position(x: plan.size.width / 2, y: plan.depot.minY + 15)
        }
        .accessibilityHidden(true)
    }

    /// A pad under the front of the queue, and how many are out of sight.
    private func queueMarks(_ queue: Int) -> some View {
        let waiting = scene.waiting(queue)
        let front = plan.person(queue: queue, position: 0)
        let hidden = waiting.count - StreetPlan.shown
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 7)
                .fill(Street.paint.opacity(0.55))
                .stroke(Street.ink.opacity(0.7), lineWidth: 1.5)
                .frame(width: 32, height: plan.personRow + 2)
                .position(front)
            if hidden > 0 {
                Text("+\(hidden) more")
                    .font(Street.font(14))
                    .foregroundStyle(Street.ink)
                    .position(x: (front.x + plan.person(queue: queue, position: StreetPlan.perRow - 1).x) / 2, y: 10)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(queue == 0 ? "Left" : "Right") queue, \(waiting.count) waiting"
            + (waiting.isEmpty ? "" : ". From the front: " + waiting.prefix(8).map { Livery.of($0).name }.joined(separator: ", ")))
    }

    // MARK: Who's on it

    private func person(_ person: BusScene.Person) -> some View {
        let (point, shown): (CGPoint, Bool) = switch person.place {
        case let .queue(i): (plan.person(queue: person.queue, position: i), i < StreetPlan.shown)
        case let .aboard(stop): (plan.stop(stop), false)
        }
        return PersonFigure(id: person.id, colour: person.colour)
            .scaleEffect(plan.personScale)
            .opacity(shown ? 1 : 0)
            .position(point)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func bus(_ bus: BusScene.Bus) -> some View {
        let depth: Int? = if case let .depot(_, depth) = bus.place { depth } else { nil }
        let moving = switch bus.place {
        case .gone, .stop: true
        case .depot, .waiting: false
        }
        // Each bus behind moves off a moment after the one in front.
        return DrivenBus(bus: bus, seats: scene.seats, target: plan.bus(bus, in: scene), spot: plan.spot(bus, in: scene), road: plan.roads,
                         delay: depth.map { 0.25 + 0.1 * Double($0) } ?? 0, blocked: (depth ?? 0) > 0)
            .onTapGesture { if depth != nil { onSend(bus.id) } }
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: refused?.bus == bus.id ? refused?.id : nil) { view, x in
                view.offset(x: x)
            } keyframes: { _ in
                // Letting go of the last refusal also triggers this: only shake for a new one.
                let far: CGFloat = refused?.bus == bus.id ? 6 : 0
                CubicKeyframe(far, duration: 0.06)
                CubicKeyframe(-far, duration: 0.1)
                CubicKeyframe(far / 2, duration: 0.08)
                CubicKeyframe(0, duration: 0.08)
            }
            .zIndex(moving ? 1 : 0)
            .accessibilityElement()
            .accessibilityLabel(label(bus))
            .accessibilityAddTraits(depth == 0 ? .isButton : [])
            .accessibilityAction { if depth != nil { onSend(bus.id) } }
            .accessibilityHidden(bus.place == .gone)
    }

    private func label(_ bus: BusScene.Bus) -> String {
        let name = "\(Livery.of(bus.colour).name) bus"
        switch bus.place {
        case let .stop(s): return "\(name) at stop \(s + 1), \(bus.aboard) of \(scene.seats) aboard"
        case let .waiting(s, _): return "\(name), waiting for stop \(s + 1)"
        case let .depot(lane, depth): return depth == 0 ? "\(name), front of lane \(lane + 1)" : "\(name), lane \(lane + 1), behind \(depth)"
        case .gone: return name
        }
    }
}
