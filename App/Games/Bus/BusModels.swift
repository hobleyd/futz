import Foundation

/// Where a game can start (core/src/bus/mod.rs); it goes up from there.
struct BusStart: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let blurb: String
    /// The first level, and what's in it.
    let level: Int
    let colours: Int
    let buses: Int
}

/// Bus Stop's front page (`bus.catalog`): where to start, and how you've done.
struct BusCatalog: Codable, Equatable, Sendable {
    struct Entry: Codable, Hashable, Identifiable, Sendable {
        let start: BusStart
        /// Games finished.
        let played: Int
        /// The furthest level reached in one.
        let best: Int?
        var id: String { start.id }
    }
    let starts: [Entry]
    let inProgress: Bool
}

struct BusVehicle: Codable, Equatable, Sendable {
    /// Unique within the level.
    let id: Int
    let colour: Int
    let aboard: Int
}

struct BusQueue: Codable, Equatable, Sendable {
    /// The colours still queueing, front first.
    let people: [Int]
    /// How many have boarded from this queue this level.
    let gone: Int
}

/// A game (core/src/bus/game.rs).
struct BusGame: Codable, Equatable, Sendable {
    let id: String
    let start: BusStart
    let level: Int
    let seats: Int
    let queues: [BusQueue]
    /// The depot: each lane's buses, front first. Only the front one can go.
    let lanes: [[BusVehicle]]
    let stops: [BusVehicle?]
    /// People carried over the whole game.
    let carried: Int
    /// A bus has been sent this level, and can be taken back.
    let canUndo: Bool
    let over: Bool
}

/// One thing that happened after a bus was sent (core/src/bus/yard.rs).
struct BusStep: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case sent, boarded, left }
    let kind: Kind
    let bus: Int
    let stop: Int
    /// The queue the person boarding came from.
    var queue: Int?
}

struct BusSendResult: Codable, Equatable, Sendable {
    /// In order; empty if the bus couldn't go.
    let steps: [BusStep]
    /// It finished the level: `game` is at the start of the next.
    let cleared: Bool
    let game: BusGame
}

/// The street as it's drawn. The engine answers a move all at once; the scene
/// gets there a step at a time, so each person can be seen getting on. A bus
/// sets off as soon as it's sent, though, ahead of any boarding still to show.
struct BusScene: Equatable, Sendable {
    struct Person: Identifiable, Equatable, Sendable {
        enum Place: Equatable, Sendable {
            /// This many from the front of their queue.
            case queue(Int)
            /// On the bus at this stop.
            case aboard(stop: Int)
        }
        let id: Int
        let colour: Int
        let queue: Int
        var place: Place
    }

    struct Bus: Identifiable, Equatable, Sendable {
        enum Place: Equatable, Sendable {
            case depot(lane: Int, depth: Int)
            case stop(Int)
            /// Sent to this stop, which the bus before it hasn't been seen to
            /// leave: at the mouth of its lane, ready to go.
            case waiting(stop: Int, lane: Int)
            case gone
        }
        let id: Int
        let colour: Int
        var aboard: Int
        var place: Place
    }

    let level: Int
    let seats: Int
    let lanes: Int
    let stops: Int
    /// The most buses in a lane at the start.
    let depth: Int
    var people: [Person]
    var buses: [Bus]
    var carried: Int
    /// The buses `waiting`, in the order they were sent.
    private var line: [Int] = []

    init(_ game: BusGame) {
        level = game.level
        seats = game.seats
        lanes = game.lanes.count
        stops = game.stops.count
        depth = game.lanes.map(\.count).max() ?? 0
        carried = game.carried
        people = game.queues.enumerated().flatMap { q, queue in
            queue.people.enumerated().map { i, colour in
                Person(id: (queue.gone + i) * game.queues.count + q, colour: colour, queue: q, place: .queue(i))
            }
        }
        buses = game.lanes.enumerated().flatMap { l, lane in
            lane.enumerated().map { d, bus in Bus(id: bus.id, colour: bus.colour, aboard: bus.aboard, place: .depot(lane: l, depth: d)) }
        }
        buses += game.stops.enumerated().compactMap { s, bus in
            bus.map { Bus(id: $0.id, colour: $0.colour, aboard: $0.aboard, place: .stop(s)) }
        }
        // One order whatever's where, so a bus keeps its place among the views.
        buses.sort { $0.id < $1.id }
    }

    /// The buses waiting at the mouth of a lane, first sent first.
    func waitingBuses(lane: Int) -> [Int] {
        line.filter { id in
            buses.contains { bus in
                if bus.id == id, case .waiting(_, lane) = bus.place { true } else { false }
            }
        }
    }

    /// Buses still to leave.
    var busesLeft: Int { buses.filter { $0.place != .gone }.count }

    /// The colours queueing, front first.
    func waiting(_ queue: Int) -> [Int] {
        people.compactMap { p -> (Int, Int)? in
            guard p.queue == queue, case let .queue(i) = p.place else { return nil }
            return (i, p.colour)
        }
        .sorted { $0.0 < $1.0 }.map(\.1)
    }

    mutating func apply(_ step: BusStep) {
        guard let b = buses.firstIndex(where: { $0.id == step.bus }) else { return }
        switch step.kind {
        case .sent:
            guard case let .depot(lane, _) = buses[b].place else { return }
            if buses.contains(where: { $0.place == .stop(step.stop) }) {
                buses[b].place = .waiting(stop: step.stop, lane: lane)
                line.append(step.bus)
            } else {
                buses[b].place = .stop(step.stop)
            }
            for i in buses.indices {
                if case let .depot(l, depth) = buses[i].place, l == lane { buses[i].place = .depot(lane: l, depth: depth - 1) }
            }
        case .boarded:
            buses[b].aboard += 1
            carried += 1
            for i in people.indices where people[i].queue == step.queue {
                guard case let .queue(n) = people[i].place else { continue }
                people[i].place = n == 0 ? .aboard(stop: step.stop) : .queue(n - 1)
            }
        case .left:
            buses[b].place = .gone
            people.removeAll { $0.place == .aboard(stop: step.stop) }
            // The next bus waiting for the stop pulls in.
            if let next = buses.indices.filter({ i in
                if case .waiting(step.stop, _) = buses[i].place { true } else { false }
            })
                .min(by: { (line.firstIndex(of: buses[$0].id) ?? 0) < (line.firstIndex(of: buses[$1].id) ?? 0) }) {
                buses[next].place = .stop(step.stop)
                line.removeAll { $0 == buses[next].id }
            }
        }
    }
}
