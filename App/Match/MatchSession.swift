import CryptoKit
import Foundation
import Network
import Observation
import UIKit

/// Another phone running Futz, found nearby.
struct MatchPeer: Hashable, Sendable {
    /// Random, made the first time a phone looks for others, and kept.
    let id: String
    let displayName: String
}

/// Finding another phone running Futz nearby, inviting it, and passing
/// messages once connected. One opponent at a time.
///
/// Phones find each other over Bonjour, on the same Wi-Fi or directly from
/// phone to phone (peer-to-peer Wi-Fi: Wi-Fi has to be on, but needn't be
/// joined to a network). Bluetooth alone can't carry a match: iOS has no
/// way to do it. The Bonjour type is in Info.plist (`NSBonjourServices`),
/// as iOS asks.
///
/// While searching, each phone both advertises itself and looks for others.
/// An invitation opens the connection first and asks over it, so by the time
/// the other player's asked the phones are known to reach each other, and
/// accepting is just a message. If both phones invite each other at once,
/// the lower token's phone accepts the other's invitation.
///
/// Once connected, each phone says it's there every couple of seconds, so
/// both notice a lost connection. It's reopened if it can be, with nothing
/// lost: messages are numbered, and kept until the other phone's had them.
@MainActor
@Observable
final class MatchSession {
    static let serviceType = "_futz-duel._tcp"

    enum Link: Equatable {
        case idle
        case searching
        /// Opening a connection to `peer`, or joining it after accepting.
        case connecting(MatchPeer)
        /// `peer`'s been asked: waiting for an answer.
        case inviting(MatchPeer)
        case connected(MatchPeer)
    }

    /// Another phone's invitation, waiting for an answer.
    struct Invitation {
        let peer: MatchPeer
        fileprivate let key: String
        fileprivate let wire: MatchWire
    }

    private(set) var link: Link = .idle
    /// Phones found nearby.
    private(set) var nearby: [MatchPeer] = []
    private(set) var invitation: Invitation?
    /// This phone sent the invitation that connected.
    private(set) var invited = false
    /// The connection's been lost, and may come back.
    private(set) var reconnecting = false
    /// Why the last invitation or connection didn't work out.
    var problem: String?

    /// The name the other phone sees. Saved for next time.
    var name: String {
        didSet {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(trimmed, forKey: Self.nameKey)
        }
    }

    var onMessage: ((MatchMessage) -> Void)?
    var onConnect: ((MatchPeer) -> Void)?
    var onDisconnect: ((MatchPeer) -> Void)?

    private static let nameKey = "matchName"
    private static let idKey = "matchID"
    /// How long to try reaching a phone, and how long its player has to answer.
    private static let reachTimeout: Duration = .seconds(20)
    private static let answerTimeout: Duration = .seconds(45)

    private static let beat: Duration = .seconds(2)
    private static let longestSilence: Duration = .seconds(7)
    /// How long a lost connection has to come back.
    private static let reconnectTimeout: Duration = .seconds(25)

    private let id: String
    /// Settles which invitation's kept when both phones invite each other.
    private let token = UInt64.random(in: 0...UInt64.max)
    private var endpoints: [MatchPeer: NWEndpoint] = [:]
    private var listener: NWListener?
    private var browser: NWBrowser?
    /// The connected opponent's.
    private var wire: MatchWire?
    /// This phone's invitation.
    private var outgoing: MatchWire?
    /// Opened by other phones, which haven't said what they want yet.
    private var arriving: [MatchWire] = []
    /// The other phone's crossed invitation, in case this phone's fails.
    private var crossed: Invitation?
    private var timeout: Task<Void, Never>?

    /// Names this connection, for reopening it. Made by the phone that invites.
    private var key = ""
    private var opponentEndpoint: NWEndpoint?
    /// Messages sent that the other phone hasn't said it's had.
    private var outbox: [(number: Int, message: MatchMessage)] = []
    private var sent = 0
    private var received = 0
    private var lastHeard = ContinuousClock.now
    private var heartbeat: Task<Void, Never>?
    private var reconnection: Task<Void, Never>?

    init() {
        let saved = UserDefaults.standard.string(forKey: Self.nameKey) ?? ""
        name = saved.isEmpty ? UIDevice.current.name : saved
        if let saved = UserDefaults.standard.string(forKey: Self.idKey) {
            id = saved
        } else {
            id = String(format: "%08x", UInt32.random(in: 0...UInt32.max))
            UserDefaults.standard.set(id, forKey: Self.idKey)
        }
    }

    var opponent: MatchPeer? {
        if case let .connected(peer) = link { return peer }
        return nil
    }

    // MARK: Who's who

    /// This phone, as others see it.
    private var me: MatchPeer { MatchPeer(id: id, displayName: Self.peerName(name)) }

    /// The name and ID share Bonjour's service name, at most 63 bytes of UTF-8.
    private static func peerName(_ name: String) -> String {
        var trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { trimmed = "Futz player" }
        while trimmed.utf8.count > 54 { trimmed.removeLast() }
        return trimmed
    }

    private static func peer(at endpoint: NWEndpoint) -> MatchPeer? {
        guard case let .service(name, _, _, _) = endpoint, let split = name.lastIndex(of: "~") else { return nil }
        return MatchPeer(id: String(name[name.index(after: split)...]), displayName: String(name[..<split]))
    }

    // MARK: Searching

    /// Advertises this phone and looks for others. A changed name takes
    /// effect here.
    func startSearching() {
        guard link == .idle else { return }
        nearby = []
        endpoints = [:]
        problem = nil
        link = .searching
        advertise()
        browse()
    }

    /// Stops advertising and looking, and drops any connection.
    func stop() {
        hangUp()
        stopLooking()
        nearby = []
        link = .idle
    }

    /// Stops advertising and looking, and drops every invitation.
    private func stopLooking() {
        listener?.cancel()
        listener = nil
        stopInviting()
    }

    /// Stops looking, and drops every invitation. Still advertises: that
    /// keeps the direct link between phones up during a match, and lets the
    /// other phone reconnect.
    private func stopInviting() {
        timeout?.cancel()
        browser?.cancel()
        browser = nil
        outgoing?.close()
        outgoing = nil
        crossed?.wire.close()
        crossed = nil
        invitation?.wire.close(after: .decline)
        invitation = nil
        arriving.forEach { $0.close() }
        arriving = []
    }

    /// How this phone's advertised: marked busy during a match, so others
    /// leave it out of their lists.
    private var service: NWListener.Service {
        NWListener.Service(name: "\(me.displayName)~\(id)", type: Self.serviceType,
                           txtRecord: NWTXTRecord(["busy": opponent == nil ? "0" : "1"]))
    }

    private func advertise() {
        guard let listener = try? NWListener(using: MatchWire.parameters()) else {
            problem = "Couldn't show this phone to others nearby."
            return
        }
        listener.service = service
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.arrived(connection) }
        }
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            MainActor.assumeIsolated {
                guard let self, let listener, self.listener === listener else { return }
                switch state {
                case let .waiting(error): self.explain(error)
                case .failed:
                    // iOS ends it when the app's been in the background.
                    listener.cancel()
                    self.listener = nil
                    self.again { if self.listener == nil { self.advertise() } }
                default: break
                }
            }
        }
        self.listener = listener
        listener.start(queue: .main)
    }

    private func browse() {
        browser?.cancel()
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: parameters)
        browser.browseResultsChangedHandler = { [weak self, weak browser] results, _ in
            MainActor.assumeIsolated {
                guard let self, let browser, self.browser === browser else { return }
                self.found(results)
            }
        }
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            MainActor.assumeIsolated {
                guard let self, let browser, self.browser === browser else { return }
                switch state {
                case let .waiting(error): self.explain(error)
                case .failed:
                    browser.cancel()
                    self.browser = nil
                    self.again { if self.browser == nil, self.link == .searching { self.browse() } }
                default: break
                }
            }
        }
        self.browser = browser
        browser.start(queue: .main)
    }

    /// Tries again shortly, if this phone's still looking.
    private func again(_ retry: @escaping () -> Void) {
        Task {
            try? await Task.sleep(for: .seconds(1))
            switch link {
            case .searching, .connecting, .inviting, .connected: retry()
            case .idle: break
            }
        }
    }

    private func explain(_ error: NWError) {
        if case let .dns(code) = error, code == kDNSServiceErr_PolicyDenied {
            problem = "Futz isn't allowed to find devices on your local network. Turn on Local Network for Futz in Settings."
        } else {
            problem = "Couldn't look for phones nearby. Check that Wi-Fi's on."
        }
    }

    private func found(_ results: Set<NWBrowser.Result>) {
        endpoints = [:]
        for result in results {
            if case let .bonjour(record) = result.metadata, record["busy"] == "1" { continue }
            if let peer = Self.peer(at: result.endpoint), peer.id != id { endpoints[peer] = result.endpoint }
        }
        nearby = endpoints.keys.sorted { ($0.displayName, $0.id) < ($1.displayName, $1.id) }
    }

    // MARK: Inviting

    func invite(_ peer: MatchPeer) {
        // They've asked already: that's a yes.
        if invitation?.peer.id == peer.id {
            answer(true)
            return
        }
        guard link == .searching, let endpoint = endpoints[peer] else { return }
        problem = nil
        link = .connecting(peer)
        // Looking for phones gets in the way of connecting to one.
        browser?.cancel()
        browser = nil

        let key = UUID().uuidString
        let wire = MatchWire(NWConnection(to: endpoint, using: MatchWire.parameters()))
        outgoing = wire
        wire.onReady = { [weak self, weak wire] in
            guard let self, let wire, outgoing === wire else { return }
            wire.send(.invite(id: id, name: me.displayName, token: token, key: key))
            link = .inviting(peer)
            giveUp(on: wire, after: Self.answerTimeout, "\(peer.displayName) didn't answer. Both phones need the same version of Futz.")
        }
        wire.onFrame = { [weak self, weak wire] frame in
            guard let self, let wire, outgoing === wire else { return }
            switch frame {
            case .accept:
                outgoing = nil
                opponentEndpoint = endpoint
                connected(wire, to: peer, invited: true, key: key)
            case .decline: failed(wire, "\(peer.displayName) can't play just now.")
            default: break
            }
        }
        wire.onClose = { [weak self, weak wire] in
            guard let self, let wire else { return }
            failed(wire, link == .inviting(peer) ? "Lost touch with \(peer.displayName)." : Self.unreachable(peer))
        }
        giveUp(on: wire, after: Self.reachTimeout, Self.unreachable(peer))
        wire.start()
    }

    private static func unreachable(_ peer: MatchPeer) -> String {
        "Couldn't reach \(peer.displayName). Check that Wi-Fi's on for both phones; they needn't be on a network."
    }

    private func giveUp(on wire: MatchWire, after wait: Duration, _ why: String) {
        timeout?.cancel()
        timeout = Task { [weak self, weak wire] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled, let self, let wire else { return }
            failed(wire, why)
        }
    }

    /// This phone's invitation came to nothing.
    private func failed(_ wire: MatchWire, _ why: String) {
        guard outgoing === wire else { return }
        timeout?.cancel()
        outgoing = nil
        wire.close()
        // They'd invited this phone too: take that one.
        if let crossed {
            self.crossed = nil
            accept(crossed)
            return
        }
        problem = why
        link = .searching
        browse()
    }

    // MARK: Being invited

    private func arrived(_ connection: NWConnection) {
        let wire = MatchWire(connection)
        arriving.append(wire)
        wire.onFrame = { [weak self, weak wire] frame in
            guard let self, let wire, arriving.contains(where: { $0 === wire }) else { return }
            switch frame {
            case let .invite(id, name, token, key):
                arriving.removeAll { $0 === wire }
                asked(Invitation(peer: MatchPeer(id: id, displayName: name), key: key, wire: wire), token: token)
            case let .resume(key, received):
                arriving.removeAll { $0 === wire }
                resumed(wire, key: key, received: received)
            default: break
            }
        }
        wire.onClose = { [weak self, weak wire] in
            guard let self, let wire else { return }
            wire.close()
            arriving.removeAll { $0 === wire }
            if crossed?.wire === wire { crossed = nil }
            // They thought better of it.
            if invitation?.wire === wire { invitation = nil }
        }
        wire.start()
    }

    private func asked(_ asking: Invitation, token theirs: UInt64) {
        switch link {
        case let .connecting(peer) where peer.id == asking.peer.id && outgoing != nil,
             let .inviting(peer) where peer.id == asking.peer.id:
            // Both invited each other at once: the lower token accepts.
            if token < theirs {
                accept(asking)
            } else {
                crossed?.wire.close()
                crossed = asking
            }
        case .searching where invitation == nil:
            invitation = asking
        default:
            // Busy, or already asked.
            asking.wire.close(after: .decline)
        }
    }

    func answer(_ accept: Bool) {
        guard let invitation else { return }
        self.invitation = nil
        if accept {
            self.accept(invitation)
        } else {
            invitation.wire.close(after: .decline)
        }
    }

    private func accept(_ invitation: Invitation) {
        timeout?.cancel()
        outgoing?.close()
        outgoing = nil
        problem = nil
        link = .connecting(invitation.peer)
        invitation.wire.send(.accept)
        connected(invitation.wire, to: invitation.peer, invited: false, key: invitation.key)
    }

    // MARK: Connected

    private func connected(_ wire: MatchWire, to peer: MatchPeer, invited: Bool, key: String) {
        self.invited = invited
        self.key = key
        outbox = []
        sent = 0
        received = 0
        stopInviting()
        nearby = []
        link = .connected(peer)
        listener?.service = service
        take(wire)
        // A phone that locks itself while its player thinks drops out.
        UIApplication.shared.isIdleTimerDisabled = true
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.beat)
                guard !Task.isCancelled else { return }
                self?.checkIn()
            }
        }
        onConnect?(peer)
    }

    /// Talks to the opponent over `wire` from now on.
    private func take(_ wire: MatchWire) {
        if let old = self.wire, old !== wire { old.close() }
        self.wire = wire
        reconnecting = false
        reconnection?.cancel()
        lastHeard = .now
        wire.onReady = nil
        wire.onFrame = { [weak self, weak wire] frame in
            guard let self, let wire, wire === self.wire else { return }
            lastHeard = .now
            switch frame {
            case let .game(number, message):
                // Sent again after reconnecting, but it had got here.
                guard number == received + 1 else { return }
                received = number
                onMessage?(message)
            case let .alive(received): outbox.removeAll { $0.number <= received }
            case .bye: dropped()
            case .invite, .accept, .decline, .resume, .resumed: break
            }
        }
        wire.onClose = { [weak self, weak wire] in
            guard let self, let wire, wire === self.wire else { return }
            lost()
        }
    }

    /// Every couple of seconds: tells the other phone this one's there, and
    /// notices if it's gone quiet. (TCP alone can take minutes to, when
    /// something sent is waiting to get through.)
    private func checkIn() {
        guard let wire else { return }
        if lastHeard.duration(to: .now) > Self.longestSilence {
            lost()
        } else {
            wire.send(.alive(received: received))
        }
    }

    /// The connection went without a goodbye. The phone that invited opens
    /// another, and each sends again whatever the other hasn't had.
    private func lost() {
        guard opponent != nil, !reconnecting else { return }
        wire?.close()
        wire = nil
        reconnecting = true
        reconnection?.cancel()
        reconnection = Task { [weak self] in
            let deadline = ContinuousClock.now + Self.reconnectTimeout
            while !Task.isCancelled, ContinuousClock.now < deadline {
                self?.reopen()
                try? await Task.sleep(for: .seconds(5))
            }
            guard !Task.isCancelled else { return }
            self?.dropped()
        }
    }

    private func reopen() {
        guard invited, let endpoint = opponentEndpoint else { return }
        outgoing?.close()
        let wire = MatchWire(NWConnection(to: endpoint, using: MatchWire.parameters()))
        outgoing = wire
        wire.onReady = { [weak self, weak wire] in
            guard let self else { return }
            wire?.send(.resume(key: key, received: received))
        }
        wire.onFrame = { [weak self, weak wire] frame in
            guard let self, let wire, outgoing === wire else { return }
            switch frame {
            case let .resumed(received):
                outgoing = nil
                take(wire)
                sendAgain(after: received)
            // They've given up on the match.
            case .bye: dropped()
            default: break
            }
        }
        wire.start()
    }

    /// The other phone's opened another connection for this match.
    private func resumed(_ wire: MatchWire, key: String, received theirs: Int) {
        guard opponent != nil, key == self.key else {
            wire.close(after: .bye)
            return
        }
        take(wire)
        wire.send(.resumed(received: received))
        sendAgain(after: theirs)
    }

    private func sendAgain(after received: Int) {
        outbox.removeAll { $0.number <= received }
        for (number, message) in outbox { wire?.send(.game(number: number, message: message)) }
    }

    /// Ends the connection for good, telling the other phone if it can.
    private func hangUp() {
        heartbeat?.cancel()
        reconnection?.cancel()
        reconnecting = false
        wire?.close(after: .bye)
        wire = nil
        outbox = []
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// The opponent's gone.
    private func dropped() {
        guard let peer = opponent else { return }
        hangUp()
        stopLooking()
        link = .idle
        onDisconnect?(peer)
    }

    /// Sends it now, or once reconnected.
    func send(_ message: MatchMessage) {
        guard opponent != nil else { return }
        sent += 1
        outbox.append((sent, message))
        wire?.send(.game(number: sent, message: message))
    }

    #if DEBUG
    /// Loses the connection as going out of range does: nothing gets
    /// through, and neither phone's told.
    func debugSever() { wire?.severed = true }
    #endif
}

/// What goes over a connection: the invitation, its answer, then the match's
/// own messages.
enum MatchFrame: Codable, Sendable {
    case invite(id: String, name: String, token: UInt64, key: String)
    case accept
    case decline
    /// The match's messages, numbered from 1.
    case game(number: Int, message: MatchMessage)
    /// Still here, and has had messages up to `received`.
    case alive(received: Int)
    /// Reopening a lost connection, and the answer.
    case resume(key: String, received: Int)
    case resumed(received: Int)
    /// Leaving for good.
    case bye
}

/// A connection to another phone: each frame is JSON after its length (four
/// bytes, big-endian). Everything happens on the main queue.
@MainActor
private final class MatchWire {
    var onReady: (() -> Void)?
    var onFrame: ((MatchFrame) -> Void)?
    /// The other phone closed it, or it failed. Not called after `close()`.
    var onClose: (() -> Void)?

    private let connection: NWConnection
    private var closed = false
    #if DEBUG
    var severed = false
    #endif
    private static let longestFrame = 1 << 20

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    /// TCP over TLS. The key's in the app, so it keeps moves and names from
    /// casual listeners, not from someone who's taken Futz apart.
    static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true

        let tls = NWProtocolTLS.Options()
        let key = Data(SHA256.hash(data: Data("Futz: Head to Head".utf8)))
        let identity = Data("futz".utf8)
        let options = tls.securityProtocolOptions
        sec_protocol_options_add_pre_shared_key(options, key.dispatched, identity.dispatched)
        sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)

        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.includePeerToPeer = true
        return parameters
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                guard let self, !self.closed else { return }
                switch state {
                case .ready:
                    self.receive()
                    self.onReady?()
                case .failed, .cancelled: self.onClose?()
                // Waiting: Network keeps trying, until the invitation's given up on.
                default: break
                }
            }
        }
        connection.start(queue: .main)
    }

    func send(_ frame: MatchFrame) {
        #if DEBUG
        if severed { return }
        #endif
        guard let body = try? JSONEncoder().encode(frame) else { return }
        let length = withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) }
        connection.send(content: length + body, completion: .contentProcessed { _ in })
    }

    /// Closes it, once anything sent has gone.
    func close(after last: MatchFrame? = nil) {
        guard !closed else { return }
        closed = true
        if let last { send(last) }
        let connection = connection
        connection.send(content: nil, contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() })
        // Never connected: nothing's going to be sent.
        if connection.state != .ready { connection.cancel() }
    }

    private func receive() {
        read(4) { [weak self] header in
            let length = header.reduce(0) { $0 << 8 | Int($1) }
            guard let self else { return }
            guard length > 0, length <= Self.longestFrame else {
                onClose?()
                return
            }
            read(length) { [weak self] body in
                guard let self else { return }
                #if DEBUG
                if severed { return }
                #endif
                if let frame = try? JSONDecoder().decode(MatchFrame.self, from: body) { onFrame?(frame) }
                if !closed { receive() }
            }
        }
    }

    private func read(_ count: Int, then: @escaping (Data) -> Void) {
        connection.receive(minimumIncompleteLength: count, maximumLength: count) { [weak self] data, _, _, _ in
            MainActor.assumeIsolated {
                guard let self, !self.closed else { return }
                if let data, data.count == count { then(data) } else { self.onClose?() }
            }
        }
    }
}

private extension Data {
    var dispatched: dispatch_data_t {
        withUnsafeBytes { DispatchData(bytes: $0) } as dispatch_data_t
    }
}
