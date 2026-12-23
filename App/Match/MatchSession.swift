import Foundation
import MultipeerConnectivity
import Observation
import UIKit

/// Finding another phone running Futz nearby (same Wi-Fi, or close enough
/// for peer-to-peer Wi-Fi or Bluetooth), inviting it, and passing messages
/// once connected. One opponent at a time.
///
/// While searching, each phone both advertises itself and looks for others,
/// so either can invite the other. Bonjour's service type is in Info.plist
/// (`NSBonjourServices`), as iOS asks.
///
/// Each invitation, sent or accepted, gets a session of its own: the first
/// to connect is kept and the rest dropped, so a stale invitation timing out
/// can't take down the connection that worked. If both phones invite each
/// other at once, the invitations carry a random token and the lower token's
/// phone accepts the other's (and its own is turned down).
@MainActor
@Observable
final class MatchSession: NSObject {
    static let serviceType = "futz-match"

    enum Link: Equatable {
        case idle
        case searching
        /// Invited `peer`, waiting for an answer.
        case inviting(MCPeerID)
        case connected(MCPeerID)
    }

    /// Another phone's invitation, waiting for an answer.
    struct Invitation: Identifiable {
        let peer: MCPeerID
        let reply: (Bool) -> Void
        var id: MCPeerID { peer }
    }

    private(set) var link: Link = .idle
    /// Phones found nearby, in the order found.
    private(set) var nearby: [MCPeerID] = []
    private(set) var invitation: Invitation?
    /// This phone sent the invitation that connected.
    private(set) var invited = false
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
    var onConnect: ((MCPeerID) -> Void)?
    var onDisconnect: ((MCPeerID) -> Void)?

    private static let nameKey = "matchName"
    private static let peerKey = "matchPeer"
    private var me: MCPeerID
    /// The connected session.
    private var session: MCSession?
    /// Sessions for invitations sent or accepted, not yet connected.
    private var pending: [MCSession] = []
    /// Settles which invitation's kept when both phones invite each other.
    private let token = UInt64.random(in: 0...UInt64.max)
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    override init() {
        let saved = UserDefaults.standard.string(forKey: Self.nameKey) ?? ""
        let name = saved.isEmpty ? UIDevice.current.name : saved
        self.name = name
        me = Self.peerID(for: name)
        super.init()
    }

    /// This phone's peer ID for a name. Kept from one launch to the next, as
    /// Apple advises: a new one each time leaves the old one listed on other
    /// phones for a while, and inviting that goes nowhere.
    private static func peerID(for name: String) -> MCPeerID {
        let display = peerName(name)
        if let data = UserDefaults.standard.data(forKey: peerKey),
           let saved = try? NSKeyedUnarchiver.unarchivedObject(ofClass: MCPeerID.self, from: data),
           saved.displayName == display {
            return saved
        }
        let id = MCPeerID(displayName: display)
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: id, requiringSecureCoding: true) {
            UserDefaults.standard.set(data, forKey: peerKey)
        }
        return id
    }

    private func newSession() -> MCSession {
        let session = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        pending.append(session)
        return session
    }

    /// MCPeerID wants a name of at most 63 bytes of UTF-8.
    private static func peerName(_ name: String) -> String {
        var trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { trimmed = "Futz player" }
        while trimmed.utf8.count > 63 { trimmed.removeLast() }
        return trimmed
    }

    var opponent: MCPeerID? {
        if case let .connected(peer) = link { return peer }
        return nil
    }

    // MARK: Searching

    /// Advertises this phone and looks for others. A changed name takes
    /// effect here.
    func startSearching() {
        guard link == .idle else { return }
        if me.displayName != Self.peerName(name) {
            me = Self.peerID(for: name)
        }
        nearby = []
        problem = nil
        let advertiser = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: nil, serviceType: Self.serviceType)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
        let browser = MCNearbyServiceBrowser(peer: me, serviceType: Self.serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser
        link = .searching
    }

    /// Stops advertising and looking, and drops any connection.
    func stop() {
        stopLooking()
        session?.disconnect()
        session = nil
        pending.forEach { $0.disconnect() }
        pending = []
        invitation?.reply(false)
        invitation = nil
        nearby = []
        link = .idle
    }

    private func stopLooking() {
        advertiser?.stopAdvertisingPeer()
        advertiser = nil
        browser?.stopBrowsingForPeers()
        browser = nil
    }

    func invite(_ peer: MCPeerID) {
        // They've asked already: that's a yes.
        if invitation?.peer == peer {
            answer(true)
            return
        }
        guard link == .searching, let browser else { return }
        invited = true
        link = .inviting(peer)
        browser.invitePeer(peer, to: newSession(), withContext: withUnsafeBytes(of: token.bigEndian) { Data($0) }, timeout: 30)
    }

    func answer(_ accept: Bool) {
        guard let invitation else { return }
        self.invitation = nil
        if accept {
            invited = false
            link = .inviting(invitation.peer)
        }
        invitation.reply(accept)
    }

    // MARK: Messages

    func send(_ message: MatchMessage) {
        guard let peer = opponent, let session, let data = try? JSONEncoder().encode(message) else { return }
        do {
            try session.send(data, toPeers: [peer], with: .reliable)
        } catch {
            problem = "Couldn't reach \(peer.displayName): \(error.localizedDescription)"
        }
    }

    // MARK: What the delegates heard, on the main actor

    private func found(_ peer: MCPeerID) {
        guard peer != me, !nearby.contains(peer) else { return }
        // The same phone again under a new ID: the newer one's the one that answers.
        if let old = nearby.firstIndex(where: { $0.displayName == peer.displayName }) {
            nearby[old] = peer
        } else {
            nearby.append(peer)
        }
    }

    private func lost(_ peer: MCPeerID) {
        nearby.removeAll { $0 == peer }
    }

    private func invited(by peer: MCPeerID, context: Data?, reply: @escaping (Bool, MCSession?) -> Void) {
        // Both invited each other at once: the lower token accepts.
        if case let .inviting(invitee) = link, invitee.displayName == peer.displayName {
            let theirs = context.flatMap { $0.count == 8 ? $0.withUnsafeBytes { UInt64(bigEndian: $0.loadUnaligned(as: UInt64.self)) } : nil }
            if let theirs, token < theirs {
                invited = false
                link = .inviting(peer)
                reply(true, newSession())
            } else {
                reply(false, nil)
            }
            return
        }
        // Busy, or already asked: no.
        guard link == .searching, invitation == nil else {
            reply(false, nil)
            return
        }
        invitation = Invitation(peer: peer) { [weak self] accept in
            guard let self, accept else { return reply(false, nil) }
            reply(true, newSession())
        }
    }

    private func changed(_ which: MCSession, _ peer: MCPeerID, to state: MCSessionState) {
        switch state {
        case .connected:
            guard opponent == nil, pending.contains(where: { $0 === which }) else {
                // A second connection, after one's been kept.
                if which !== session { which.disconnect() }
                return
            }
            pending.removeAll { $0 === which }
            pending.forEach { $0.disconnect() }
            pending = []
            session = which
            stopLooking()
            nearby = []
            link = .connected(peer)
            onConnect?(peer)
        case .notConnected:
            if which === session {
                guard opponent == peer else { return }
                session = nil
                link = .idle
                onDisconnect?(peer)
            } else if pending.contains(where: { $0 === which }) {
                pending.removeAll { $0 === which }
                // Turned down, or timed out, with nothing else under way.
                if pending.isEmpty, case let .inviting(invitee) = link, invitee == peer {
                    problem = "\(peer.displayName) didn't join."
                    link = .searching
                }
            }
        case .connecting:
            break
        @unknown default:
            break
        }
    }

    private func received(_ data: Data) {
        guard let message = try? JSONDecoder().decode(MatchMessage.self, from: data) else { return }
        onMessage?(message)
    }
}

// MultipeerConnectivity calls its delegates on its own queues: each hops to
// the main actor.

extension MatchSession: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        Task { @MainActor in self.changed(session, peerID, to: state) }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in self.received(data) }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension MatchSession: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor in self.invited(by: peerID, context: context, reply: invitationHandler) }
    }

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        Task { @MainActor in self.problem = "Couldn't show this phone to others nearby: \(error.localizedDescription)" }
    }
}

extension MatchSession: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor in self.found(peerID) }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in self.lost(peerID) }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        Task { @MainActor in self.problem = "Couldn't look for phones nearby: \(error.localizedDescription)" }
    }
}
