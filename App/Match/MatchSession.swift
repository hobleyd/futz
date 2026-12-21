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
    private var me: MCPeerID
    private var session: MCSession
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    override init() {
        let saved = UserDefaults.standard.string(forKey: Self.nameKey) ?? ""
        let name = saved.isEmpty ? UIDevice.current.name : saved
        self.name = name
        let me = MCPeerID(displayName: Self.peerName(name))
        self.me = me
        session = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        super.init()
        session.delegate = self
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
            me = MCPeerID(displayName: Self.peerName(name))
            session = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
            session.delegate = self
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
        session.disconnect()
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
        guard link == .searching, let browser else { return }
        invited = true
        link = .inviting(peer)
        browser.invitePeer(peer, to: session, withContext: nil, timeout: 30)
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
        guard let peer = opponent, let data = try? JSONEncoder().encode(message) else { return }
        do {
            try session.send(data, toPeers: [peer], with: .reliable)
        } catch {
            problem = "Couldn't reach \(peer.displayName): \(error.localizedDescription)"
        }
    }

    // MARK: What the delegates heard, on the main actor

    private func found(_ peer: MCPeerID) {
        guard peer != me, !nearby.contains(peer) else { return }
        nearby.append(peer)
    }

    private func lost(_ peer: MCPeerID) {
        nearby.removeAll { $0 == peer }
    }

    private func invited(by peer: MCPeerID, reply: @escaping (Bool, MCSession?) -> Void) {
        let session = session
        // Busy, or already asked: no.
        guard link == .searching, invitation == nil else {
            reply(false, nil)
            return
        }
        invitation = Invitation(peer: peer) { reply($0, $0 ? session : nil) }
    }

    private func changed(_ peer: MCPeerID, to state: MCSessionState) {
        switch state {
        case .connected:
            guard opponent == nil else { return }
            stopLooking()
            nearby = []
            link = .connected(peer)
            onConnect?(peer)
        case .notConnected:
            if opponent == peer {
                link = .idle
                onDisconnect?(peer)
            } else if case let .inviting(invitee) = link, invitee == peer {
                problem = "\(peer.displayName) didn't join."
                link = .searching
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
        Task { @MainActor in self.changed(peerID, to: state) }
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
        Task { @MainActor in self.invited(by: peerID, reply: invitationHandler) }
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
