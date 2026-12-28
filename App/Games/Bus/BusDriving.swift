import SwiftUI

/// Where a bus is and which way it's pointing (0: right, -π/2: up).
struct BusPose: Equatable {
    var center: CGPoint
    var heading: Double
    var scale: CGFloat
}

/// How long the driving takes. The store waits for a bus to arrive before
/// anyone boards, so both it and the view go by these.
enum BusTiming {
    static let toStop = 1.0
    /// A bus that's been waiting for its stop gives the last one time to clear.
    static let gap = 0.3
    static let leave = 1.2
    static let creep = 0.55
}

/// A line to drive along: straights and curves, measured, so a bus can be put
/// so many points along it. Past either end it carries straight on.
struct BusRoute {
    private(set) var points: [CGPoint]
    private var lengths: [CGFloat] = [0]
    private let startHeading: Double
    private var endHeading: Double

    var length: CGFloat { lengths.last ?? 0 }

    init(from start: CGPoint, heading: Double) {
        points = [start]
        startHeading = heading
        endHeading = heading
    }

    mutating func line(to p: CGPoint) {
        guard let last = points.last, hypot(p.x - last.x, p.y - last.y) > 0.01 else { return }
        endHeading = atan2(p.y - last.y, p.x - last.x)
        add(p)
    }

    mutating func curve(to p: CGPoint, _ a: CGPoint, _ b: CGPoint) {
        guard let o = points.last else { return }
        let steps = 40
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps), u = 1 - t
            let (w0, w1, w2, w3) = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
            add(CGPoint(x: w0 * o.x + w1 * a.x + w2 * b.x + w3 * p.x, y: w0 * o.y + w1 * a.y + w2 * b.y + w3 * p.y))
        }
        endHeading = atan2(p.y - b.y, p.x - b.x)
    }

    private mutating func add(_ p: CGPoint) {
        guard let last = points.last else { return }
        points.append(p)
        lengths.append(length + hypot(p.x - last.x, p.y - last.y))
    }

    func point(at s: CGFloat) -> CGPoint {
        if s <= 0 { return CGPoint(x: points[0].x + cos(startHeading) * s, y: points[0].y + sin(startHeading) * s) }
        if s >= length {
            let end = points[points.count - 1], over = s - length
            return CGPoint(x: end.x + cos(endHeading) * over, y: end.y + sin(endHeading) * over)
        }
        let i = max(1, lengths.firstIndex { $0 >= s } ?? points.count - 1)
        let part = (s - lengths[i - 1]) / max(0.0001, lengths[i] - lengths[i - 1])
        let (a, b) = (points[i - 1], points[i])
        return CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part)
    }

    /// A bus with its middle `s` along: both axles are on the line, so on a
    /// bend the body cuts the corner and swings round as a real one does.
    func place(at s: CGFloat, wheelbase: CGFloat) -> (center: CGPoint, heading: Double) {
        let front = point(at: s + wheelbase / 2), rear = point(at: s - wheelbase / 2)
        return (CGPoint(x: (front.x + rear.x) / 2, y: (front.y + rear.y) / 2), atan2(front.y - rear.y, front.x - rear.x))
    }
}

/// One journey: a route, driven from a standstill.
struct BusDrive {
    enum Kind { case toStop, leaving, creeping }

    let id = UUID()
    let kind: Kind
    let route: BusRoute
    let from: BusPose
    let toScale: CGFloat
    let start: Date
    let duration: Double

    /// The shares of the time spent speeding up and braking. A bus leaving is
    /// still speeding up as it goes out of sight.
    private var ramps: (up: Double, down: Double) {
        switch kind {
        case .toStop: (0.3, 0.5)
        case .leaving: (0.85, 0)
        case .creeping: (0.4, 0.5)
        }
    }

    private func time(_ now: Date) -> Double { min(1, max(0, now.timeIntervalSince(start) / duration)) }

    /// How much of the route's been driven at `t`: speed rises steadily,
    /// holds, then falls steadily to a stop.
    func travelled(_ t: Double) -> Double {
        let (up, down) = ramps
        let top = 1 / (1 - up / 2 - down / 2)
        if t < up { return top * t * t / (2 * up) }
        if t <= 1 - down { return top * (t - up / 2) }
        return 1 - top * (1 - t) * (1 - t) / (2 * down)
    }

    func pose(at now: Date) -> BusPose {
        let done = travelled(time(now))
        let scale = from.scale + (toScale - from.scale) * done
        let at = route.place(at: route.length * done, wheelbase: BusFigure.wheelbase * scale)
        return BusPose(center: at.center, heading: at.heading, scale: scale)
    }

    func braking(at now: Date) -> Bool {
        let t = time(now)
        return ramps.down > 0 && t > 1 - ramps.down && t < 1
    }

    /// Indicators, while pulling in or out: on and off.
    func indicating(at now: Date) -> Bool {
        let t = now.timeIntervalSince(start)
        guard kind != .creeping, t < duration else { return false }
        return (kind == .toStop || t < 0.7) && Int(max(0, t) / 0.17) % 2 == 0
    }
}

/// The road the buses use: the bays, and the lane that runs past them.
struct BusRoad {
    let bayY: CGFloat
    let laneY: CGFloat
    let width: CGFloat

    /// Out of the depot, round onto the road and into the bay at `x`, facing
    /// whichever way it's gone.
    func toBay(from: BusPose, x: CGFloat) -> BusRoute {
        var route = BusRoute(from: from.center, heading: from.heading)
        let o = from.center
        let way: CGFloat = x >= o.x - 1 ? 1 : -1
        // Straight for the last bit, so the back's come round too: parked square.
        let end = CGPoint(x: x - way * (BusFigure.wheelbase / 2 + 1), y: bayY)
        if abs(x - o.x) > 190 {
            // Along the road a way first, then across into the bay.
            let corner: CGFloat = 60
            route.line(to: CGPoint(x: o.x, y: max(laneY + corner, min(o.y, laneY + corner))))
            let turn = route.points[route.points.count - 1]
            route.curve(to: CGPoint(x: o.x + way * corner, y: laneY),
                        CGPoint(x: o.x, y: turn.y - (turn.y - laneY) * 0.6), CGPoint(x: o.x + way * corner * 0.4, y: laneY))
            let pullIn = CGPoint(x: end.x - way * 90, y: laneY)
            route.line(to: pullIn)
            route.curve(to: end, CGPoint(x: pullIn.x + way * 45, y: laneY), CGPoint(x: end.x - way * 45, y: bayY))
        } else {
            // Straight across: a bay right opposite takes a swing out first.
            let foot = CGPoint(x: o.x, y: min(o.y, laneY + 70))
            route.line(to: foot)
            route.curve(to: end, CGPoint(x: o.x, y: laneY - 10), CGPoint(x: end.x - way * 55, y: bayY))
        }
        route.line(to: CGPoint(x: x, y: bayY))
        return route
    }

    /// Out of the bay into the road, and away.
    func away(from: BusPose) -> BusRoute {
        var route = BusRoute(from: from.center, heading: from.heading)
        let way: CGFloat = cos(from.heading) >= 0 ? 1 : -1
        let o = from.center
        let out = CGPoint(x: o.x + way * 88, y: laneY)
        route.curve(to: out, CGPoint(x: o.x + way * 38, y: o.y), CGPoint(x: out.x - way * 42, y: laneY))
        let edge = way > 0 ? width + BusFigure.size.width : -BusFigure.size.width
        if (edge - out.x) * way > 1 { route.line(to: CGPoint(x: edge, y: laneY)) }
        return route
    }
}

/// A bus, driving to wherever the scene next puts it.
struct DrivenBus: View {
    let bus: BusScene.Bus
    let seats: Int
    /// Where its place in the scene is; ignored once it's left.
    let target: BusPose
    /// Its spot in its lane, if it's in one: it only drives when this or its
    /// place changes. Anything else that moves `target` is the screen's layout.
    let spot: Int?
    let road: BusRoad
    /// Seconds before it moves off (for the ones behind in a lane).
    var delay = 0.0
    let blocked: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where its last drive ended (or it started), and the place in the scene
    /// that was for: while it's still there, it's simply at `target`.
    @State private var parked: BusPose
    @State private var parkedAt: Spot
    @State private var drive: BusDrive?

    init(bus: BusScene.Bus, seats: Int, target: BusPose, spot: Int?, road: BusRoad, delay: Double, blocked: Bool) {
        self.bus = bus
        self.seats = seats
        self.target = target
        self.spot = spot
        self.road = road
        self.delay = delay
        self.blocked = blocked
        _parked = State(initialValue: target)
        _parkedAt = State(initialValue: Spot(place: bus.place, spot: spot))
    }

    private struct Spot: Equatable {
        let place: BusScene.Bus.Place
        let spot: Int?
    }

    private struct Goal: Equatable {
        let at: Spot
        let pose: BusPose
    }

    private var goal: Goal { Goal(at: Spot(place: bus.place, spot: spot), pose: target) }

    /// Where it is when it isn't driving. The screen's layout can move that
    /// at any time, so it's worked out, not remembered.
    private var still: BusPose {
        guard parkedAt == goal.at, bus.place != .gone else { return parked }
        return BusPose(center: target.center, heading: parked.heading, scale: target.scale)
    }

    var body: some View {
        TimelineView(.animation(paused: drive == nil)) { context in
            let now = context.date
            let pose = drive?.pose(at: now) ?? still
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.black.opacity(0.28))
                    .frame(width: BusFigure.size.width, height: BusFigure.size.height)
                    .rotationEffect(.radians(pose.heading))
                    .offset(x: 2, y: 5)
                BusFigure(colour: bus.colour, aboard: bus.aboard, seats: seats, heading: pose.heading,
                          braking: drive?.braking(at: now) ?? false, indicating: drive?.indicating(at: now) ?? false)
                    .brightness(blocked ? -0.14 : 0)
                    // A seat's taken as whoever's boarding gets there.
                    .animation(.easeOut(duration: 0.2).delay(reduceMotion ? 0 : WalkTiming.board - 0.1), value: bus.aboard)
                    .animation(.easeOut(duration: 0.3), value: blocked)
                    .contentShape(Rectangle().inset(by: -10))
                    .rotationEffect(.radians(pose.heading))
            }
            .scaleEffect(pose.scale)
            .position(pose.center)
            // The driving's all worked out here: nothing's to be tweened as well.
            .transaction { if !$0.disablesAnimations { $0.animation = nil } }
        }
        .onChange(of: goal) { old, new in go(from: old, to: new) }
    }

    private func go(from old: Goal, to new: Goal) {
        guard old.at != new.at else {
            // Only the screen's layout has changed. A drive under way would
            // end in the wrong spot, so it's over: `still` has the right one.
            if let drive {
                parked = drive.pose(at: .distantFuture)
                self.drive = nil
            }
            return
        }
        let now = Date()
        let from = drive?.pose(at: now) ?? (parkedAt == old.at && old.at.place != .gone
            ? BusPose(center: old.pose.center, heading: parked.heading, scale: old.pose.scale) : parked)
        parkedAt = new.at
        let next: BusDrive
        switch new.at.place {
        case .stop:
            // From alongside, the last bus needs a moment to get out first.
            let waited = if case .waiting = old.at.place { true } else { false }
            next = BusDrive(kind: .toStop, route: road.toBay(from: from, x: new.pose.center.x), from: from, toScale: new.pose.scale,
                            start: now.addingTimeInterval(waited ? BusTiming.gap : 0), duration: BusTiming.toStop)
        case .gone:
            next = BusDrive(kind: .leaving, route: road.away(from: from), from: from, toScale: from.scale, start: now, duration: BusTiming.leave)
        case .depot, .waiting:
            var route = BusRoute(from: from.center, heading: from.heading)
            route.line(to: new.pose.center)
            next = BusDrive(kind: .creeping, route: route, from: from, toScale: new.pose.scale,
                            start: now.addingTimeInterval(delay), duration: BusTiming.creep)
        }
        let end = next.pose(at: .distantFuture)
        guard !reduceMotion, next.route.length > 0.5 else {
            drive = nil
            parked = end
            return
        }
        drive = next
        Task {
            try? await Task.sleep(for: .seconds(next.start.timeIntervalSince(now) + next.duration + 0.05))
            guard drive?.id == next.id else { return }
            parked = end
            drive = nil
        }
    }
}
