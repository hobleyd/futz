import SwiftUI

/// Head to head: find another phone nearby with this screen open, invite it
/// (or accept its invitation), then the host picks a game and both play it
/// at once.
struct MatchLobbyView: View {
    @Bindable var match: MatchCoordinator
    @Bindable var navigator: Navigator
    @FocusState private var editingName: Bool

    private var session: MatchSession { match.session }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                header
                if let peer = session.opponent {
                    opponentCard(peer)
                    if match.opponent == nil {
                        ProgressView().tint(Workshop.brass)
                    } else if match.isHost {
                        GamePicker(match: match)
                    } else {
                        waiting
                    }
                } else {
                    nameField
                    nearby
                }
            }
            .padding()
            .comfortableWidth()
        }
        .scrollContentBackground(.hidden)
        .background { WorkshopBackground() }
        .environment(\.colorScheme, .dark)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Head to Head").font(Workshop.didot(19, bold: true)).foregroundStyle(Workshop.ash)
            }
        }
        // The space a game gets, less the match bar: how big a crossword fits.
        .onGeometryChange(for: CGSize.self) { $0.size } action: {
            match.gridLimits = AnagramGameView.gridLimits(for: CGSize(width: $0.width, height: $0.height - MatchBar.height))
        }
        .task { await match.enterLobby() }
        .alert("\(session.invitation?.peer.displayName ?? "Someone") wants to play",
               isPresented: Binding(get: { session.invitation != nil }, set: { if !$0 { session.answer(false) } })) {
            Button("Play") { session.answer(true) }
            Button("Not Now", role: .cancel) { session.answer(false) }
        } message: {
            Text("They'll pick the game.")
        }
        .alert("Couldn't start", isPresented: Binding(get: { match.error != nil }, set: { if !$0 { match.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(match.error ?? "")
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(systemName: "person.2.fill")
                .font(.system(size: 34))
                .foregroundStyle(Workshop.brass)
            Text("Idle hands, in pairs.")
                .font(Workshop.didot(24, bold: true))
                .foregroundStyle(Workshop.ash)
            Text("Play someone nearby on the same game at the same moment. Both of you open this screen.")
                .font(.subheadline)
                .foregroundStyle(Workshop.smoke)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    private var nameField: some View {
        @Bindable var session = session
        return VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Your name")
            HStack {
                TextField("Name", text: $session.name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .focused($editingName)
                    .submitLabel(.done)
                    .onSubmit {
                        // A new name shows once looking starts again.
                        session.stop()
                        session.startSearching()
                    }
                    .font(Workshop.didot(20))
                    .foregroundStyle(Workshop.ash)
                Image(systemName: "pencil").foregroundStyle(Workshop.smoke)
            }
            .padding(12)
            .workshopCard()
            Text("What others nearby see.")
                .font(.caption)
                .foregroundStyle(Workshop.smoke)
        }
    }

    private var nearby: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Nearby")
            if session.nearby.isEmpty {
                HStack(spacing: 12) {
                    ProgressView().tint(Workshop.brass)
                    Text("Looking for others nearby with this screen open…")
                        .font(.subheadline)
                        .foregroundStyle(Workshop.smoke)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .workshopCard()
            } else {
                ForEach(session.nearby, id: \.self) { peer in
                    PeerRow(name: peer.displayName, status: status(of: peer),
                            busy: session.link != .searching) {
                        session.invite(peer)
                    }
                }
            }
            if let problem = session.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(Workshop.flame)
            }
            Text("iPhones and iPads find each other on the same Wi-Fi, or directly when they're close by. Keep Wi-Fi on for both, even away from a network. The first time, iOS asks to let Futz find devices on your local network.")
                .font(.caption)
                .foregroundStyle(Workshop.smoke)
        }
    }

    private func status(of peer: MatchPeer) -> String? {
        switch session.link {
        case .connecting(peer): "Connecting…"
        case .inviting(peer): "Asking…"
        default: nil
        }
    }

    private func opponentCard(_ peer: MatchPeer) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 36))
                .foregroundStyle(Workshop.flame)
            VStack(alignment: .leading, spacing: 2) {
                Text("Playing \(match.opponentName)")
                    .font(Workshop.didot(21, bold: true))
                    .foregroundStyle(Workshop.ash)
                Text(session.reconnecting ? "Reconnecting…" : match.isHost ? "You pick the games." : "\(match.opponentName) picks the games.")
                    .font(.subheadline)
                    .foregroundStyle(Workshop.smoke)
            }
            Spacer(minLength: 0)
            Button("Leave") {
                match.leave()
                session.startSearching()
            }
            .buttonStyle(.bordered)
            .tint(Workshop.brass)
        }
        .padding()
        .workshopCard()
    }

    private var waiting: some View {
        VStack(spacing: 10) {
            ProgressView().tint(Workshop.brass)
            Text(match.starting ? "Dealing…" : "Waiting for \(match.opponentName) to pick a game")
                .font(Workshop.didot(18, italic: true))
                .foregroundStyle(Workshop.smoke)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }
}

/// A phone found nearby, to invite.
private struct PeerRow: View {
    let name: String
    /// How an invitation to or from it is going.
    let status: String?
    let busy: Bool
    var onInvite: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "iphone.gen3")
                .font(.title2)
                .foregroundStyle(Workshop.brass)
            Text(name)
                .font(Workshop.didot(19, bold: true))
                .foregroundStyle(Workshop.ash)
            Spacer()
            if let status {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small).tint(Workshop.brass)
                    Text(status).font(.subheadline).foregroundStyle(Workshop.smoke)
                }
            } else {
                Button("Invite", action: onInvite)
                    .buttonStyle(.borderedProminent)
                    .tint(Workshop.ember)
                    .disabled(busy)
            }
        }
        .padding()
        .workshopCard()
    }
}

/// The host's pick of game. Each game lists its levels; picking one starts
/// the match on both phones.
private struct GamePicker: View {
    let match: MatchCoordinator

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Pick a game")
            PickRow(name: "Anagrams", systemImage: "books.vertical.fill", tint: .brown,
                    rule: MatchGame.anagram(length: 6).rule, busy: match.starting) {
                ForEach(4...10, id: \.self) { n in
                    Button("\(n) letters") { play(.anagram(length: n)) }
                }
            }
            PickRow(name: "Hexes", systemImage: "hexagon.fill", tint: Color(red: 0.40, green: 0.22, blue: 0.68),
                    rule: "Clear the board. First to finish wins.",
                    busy: match.starting) {
                ForEach(match.hexes.catalog?.levels ?? []) { entry in
                    Button(entry.level.name) { play(.hexes(level: entry.level.id, name: entry.level.name)) }
                }
            }
            PickRow(name: "Mad Lab", systemImage: "testtube.2", tint: .green,
                    rule: "Sort every flask. First to finish wins.", busy: match.starting) {
                ForEach(match.lab.catalog?.levels ?? []) { entry in
                    Button(entry.level.name) { play(.lab(level: entry.level.id, name: entry.level.name)) }
                }
            }
            PickRow(name: "Sudoku", systemImage: "x.squareroot", tint: Color(red: 0.16, green: 0.30, blue: 0.26),
                    rule: "A puzzle needing the rule you pick. First to finish wins.",
                    busy: match.starting) {
                ForEach(match.sudoku.catalog?.tiers ?? []) { tier in
                    Section(tier.name) {
                        ForEach(tier.rules.filter { $0.available > 0 }) { rule in
                            Button(rule.technique.name) { play(.sudoku(rule: rule.technique.id, name: rule.technique.name)) }
                        }
                    }
                }
            }
            PickRow(name: "Toy Blocks", systemImage: "square.grid.3x3.middle.filled",
                    tint: Color(red: 0.93, green: 0.30, blue: 0.27), rule: MatchGame.blocks.rule, busy: match.starting) {
                Button("Play") { play(.blocks) }
            }
        }
    }

    private func play(_ game: MatchGame) {
        Task { await match.start(game) }
    }
}

/// A game to pick, with a menu of its levels.
private struct PickRow<Choices: View>: View {
    let name: String
    let systemImage: String
    let tint: Color
    let rule: String
    let busy: Bool
    @ViewBuilder var choices: () -> Choices

    var body: some View {
        Menu {
            choices()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 22))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(Workshop.didot(20, bold: true))
                        .foregroundStyle(Workshop.ash)
                    Text(rule)
                        .font(.footnote)
                        .foregroundStyle(Workshop.smoke)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .foregroundStyle(Workshop.brass.opacity(0.8))
            }
            .padding(12)
            .workshopCard()
            .contentShape(Rectangle())
        }
        .disabled(busy)
    }
}

private struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 8) {
            Text(text.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(2)
                .foregroundStyle(Workshop.brass)
                .fixedSize()
            Rectangle().fill(Workshop.brass.opacity(0.35)).frame(height: 0.75)
        }
    }
}

extension View {
    /// Charred wood with a brass edge, as the home page's cards.
    func workshopCard() -> some View {
        background {
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [Workshop.char.opacity(0.92), Workshop.soot.opacity(0.92)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Workshop.brass.opacity(0.3), lineWidth: 1))
    }
}
