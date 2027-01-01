import SwiftUI

/// Playing a puzzle: the crossword at the top, the words that didn't fit in
/// it below (worth double), the word being traced, and the wheel of letters.
struct AnagramGameView: View {
    @Bindable var store: AnagramStore
    @Environment(\.dismiss) private var dismiss
    @State private var traced = ""
    @State private var showFeedback = false
    @State private var confirmGiveUp = false
    /// Showing the words off the shelf in place of the crossword.
    @State private var showingShelf = false
    /// The arrow's down: the next square tapped shows its letter.
    @State private var picking = false
    /// The word whose definition is showing.
    @State private var defining: DefinedWord?

    private struct DefinedWord: Identifiable {
        let word: String
        var id: String { word }
    }

    var body: some View {
        Group {
            if let game = store.game {
                content(game)
            } else {
                ContentUnavailableView("No puzzle", systemImage: "textformat.abc")
            }
        }
        .libraryScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { header }
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
        .sheet(item: $defining) { DefinitionSheet(word: $0.word, service: store.service) }
        #if DEBUG
        // FUTZ_DEBUG_DEFINE=<word> opens its definition (for screenshots).
        .task {
            if let word = ProcessInfo.processInfo.environment["FUTZ_DEBUG_DEFINE"] {
                try? await Task.sleep(for: .seconds(1.5))
                defining = DefinedWord(word: word)
            }
        }
        #endif
        .confirmationDialog(versus ? "End the match?" : "Give up?", isPresented: $confirmGiveUp, titleVisibility: .visible) {
            Button(versus ? "End the Match" : "Give Up", role: .destructive) { Task { await store.giveUp() } }
        } message: {
            Text(giveUpMessage)
        }
        .sensoryFeedback(trigger: store.feedback) { _, new in
            switch new?.result {
            case .found: .success
            case nil: nil
            case .taken where new?.byOpponent == true: .impact(weight: .light)
            default: .warning
            }
        }
    }

    // The space each part takes, for working out how big a crossword fits.
    private static let traceHeight: CGFloat = 44
    private static let shelfBarHeight: CGFloat = 52
    /// How wide the wheel's side of a wide screen is.
    private static let wheelSide: CGFloat = 400

    private static func wheelHeight(_ room: Room) -> CGFloat { room.roomy ? 370 : 270 }

    /// How big a crossword fits on a page `size` (the screen less its bars)
    /// with room for the off-the-shelf bar and the wheel. On an iPad, one that
    /// fits either way up, in squares as big as the space deserves.
    static func gridLimits(for size: CGSize) -> GridLimits {
        let room = Room(size: size)
        guard room.roomy else { return fitting(room, cell: 25) }
        let turned = Room(size: CGSize(width: size.height, height: size.width))
        return fitting(room, cell: 36).shared(with: fitting(turned, cell: 36)).shared(with: GridLimits(cols: 18, rows: 14))
    }

    private static func fitting(_ room: Room, cell: CGFloat) -> GridLimits {
        let width = room.size.width - 20 - 12 - (room.wide ? wheelSide : 0)
        let height = room.size.height - shelfBarHeight - 8 - 4 - 12 - 8 - (room.wide ? 0 : wheelHeight(room) + 8 + traceHeight)
        return GridLimits(cols: max(8, Int(width / cell)), rows: max(4, Int(height / cell)))
    }

    private func content(_ game: AnagramGame) -> some View {
        RoomReader { room in
            let layout = room.layout(spacing: 0)
            layout {
                page(game, room)
                    .layoutPriority(room.wide ? 0 : 1)
                desk(game, room)
                    .frame(width: room.wide ? Self.wheelSide : nil)
            }
            .padding(.bottom, room.wide ? 12 : 0)
        }
        .onChange(of: store.feedback?.id) { showWhereWordIs() }
        .task(id: store.feedback?.id) {
            guard store.feedback != nil else { return }
            showFeedback = true
            // Cancelled by the next guess, whose message this mustn't hide.
            do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
            showFeedback = false
        }
    }

    /// The crossword or the words off the shelf, and the bar that swaps them.
    private func page(_ game: AnagramGame, _ room: Room) -> some View {
        let extras = game.words.filter { !$0.inGrid }
        let onShelf = showingShelf && !extras.isEmpty
        return VStack(spacing: 0) {
            // The words slide up over the crossword from its bottom edge, and
            // back down: cut off there, so they never cross the bar or wheel.
            ZStack(alignment: .top) {
                if onShelf {
                    WordList(words: extras, finished: game.finished, highlight: store.lastFound,
                             onDefine: { defining = DefinedWord(word: $0) })
                        .frame(maxHeight: .infinity, alignment: .top)
                        .pageCard()
                        .transition(.move(edge: .bottom))
                        .zIndex(1)
                } else {
                    CrosswordView(grid: game.grid, highlight: store.lastFound, picking: picking && !game.finished,
                                  largestCell: room.roomy ? 54 : 38,
                                  onDefine: { defining = DefinedWord(word: $0) },
                                  onPick: { row, col in
                                      picking = false
                                      Task { await store.showLetter(row: row, col: col) }
                                  })
                        .padding(6)
                        .pageCard()
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
            HStack(spacing: 8) {
                // In a match, letters can't be shown.
                if !game.finished && !game.versus {
                    LetterPicker(active: picking) {
                        picking.toggle()
                        if picking { withAnimation(.snappy) { showingShelf = false } }
                    }
                    .frame(width: Self.shelfBarHeight)
                }
                if !extras.isEmpty {
                    ShelfBar(game: game, extras: extras, latest: store.lastExtra, showingShelf: onShelf) {
                        picking = false
                        withAnimation(.snappy) { showingShelf.toggle() }
                    }
                } else {
                    Spacer(minLength: 0)
                }
            }
            .frame(height: Self.shelfBarHeight)
            .padding(.horizontal, 10)
            .padding(.top, 2)
        }
    }

    /// The word being traced and the wheel, or how it went once it's over:
    /// under the page, or beside it on a wide screen.
    private func desk(_ game: AnagramGame, _ room: Room) -> some View {
        VStack(spacing: 0) {
            if game.completed {
                CompletedCard(game: game, busy: store.busy, opponent: store.opponentName,
                              onNext: { Task { await store.nextPuzzle() } })
                    .padding()
            } else if game.finished {
                FinishedCard(game: game,
                             onAnother: { Task { await store.start(length: game.letters.count) } },
                             onDone: { dismiss() })
                    .theEnd()
                    .padding()
            } else {
                traceLine
                    .frame(height: Self.traceHeight)
                LetterWheel(letters: store.letters, order: store.order,
                            onTrace: { traced = $0 },
                            onWord: { word in Task { await store.guess(word) } },
                            onShuffle: { store.shuffle() })
                    .frame(maxWidth: room.roomy ? 420 : 320)
                    .frame(height: Self.wheelHeight(room))
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
        }
        .comfortableWidth(560)
    }

    /// A word just found goes where it is: the crossword, or off the shelf,
    /// whichever's showing. Going back is up to the player. A repeat or a
    /// miss only shows its message.
    private func showWhereWordIs() {
        guard let feedback = store.feedback, feedback.result == .found,
              let word = store.game?.words.first(where: { $0.word == feedback.word.lowercased() }) else { return }
        let toShelf = !word.inGrid
        guard toShelf != showingShelf else { return }
        if toShelf { picking = false }
        withAnimation(.snappy) { showingShelf = toShelf }
    }

    private var header: some View {
        VStack(spacing: 0) {
            Text(store.game.map { $0.source == "entered" ? "Your letters" : "\($0.letters.count) letters" } ?? "Anagrams")
                .font(Library.serif(18, bold: true))
                .foregroundStyle(Library.ink)
            if let game = store.game, game.versus {
                Text("\(game.gridFound) of \(game.gridTotal) shelved · you \(game.score) · \(store.opponentName) \(game.opponentScore)")
                    .font(Library.serif(13, italic: true).monospacedDigit())
                    .foregroundStyle(Library.faded)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: game.score + game.opponentScore)
            } else if let game = store.game {
                Text("\(game.puzzle > 1 ? "No. \(game.puzzle) · " : "")\(game.gridFound) of \(game.gridTotal) shelved · \(game.score) points")
                    .font(Library.serif(13, italic: true).monospacedDigit())
                    .foregroundStyle(Library.faded)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: game.score)
            }
        }
    }

    private var menu: some View {
        Menu {
            Button("Shuffle", systemImage: "shuffle") { store.shuffle() }
                .disabled(store.game?.finished != false)
            Button(versus ? "End the Match" : "Give Up", systemImage: "flag") { confirmGiveUp = true }
                .disabled(store.game?.finished != false)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    private var versus: Bool { store.game?.versus == true }

    private var giveUpMessage: String {
        guard let game = store.game else { return "" }
        if game.versus {
            return "That shows every word and ends the match for you both. The higher score wins: you have \(game.score), \(store.opponentName) \(game.opponentScore)."
        }
        let ends = "That shows every word and ends the game."
        switch game.blanks {
        case 0: return ends
        case 1: return "\(ends) The blank square costs a point, leaving you \(game.score - 1)."
        default: return "\(ends) The \(game.blanks) blank squares cost a point each, leaving you \(game.score - game.blanks)."
        }
    }

    /// The word being traced, or what the last one came to.
    @ViewBuilder
    private var traceLine: some View {
        if picking && traced.isEmpty {
            Label("Tap a square to show its letter, for its cost", systemImage: "cursorarrow")
                .font(Library.serif(17, italic: true))
                .foregroundStyle(Library.mahogany)
                .transition(.opacity)
        } else if !traced.isEmpty {
            Text(traced)
                .font(Library.serif(32, bold: true))
                .tracking(4)
                .foregroundStyle(Library.ink)
        } else if showFeedback, let feedback = store.feedback {
            Label(message(feedback), systemImage: icon(feedback))
                .font(Library.serif(18, bold: feedback.result == .found, italic: feedback.result != .found))
                .foregroundStyle(feedback.result == .found ? Library.leather : feedback.result == .taken ? Library.rival : Library.stamp)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .transition(.opacity)
        } else {
            Color.clear
        }
    }

    private func icon(_ f: AnagramStore.Feedback) -> String {
        switch f.result {
        case .found: "books.vertical.fill"
        case .alreadyFound: "bookmark.fill"
        case .taken: "person.fill"
        default: "hand.raised.fill"
        }
    }

    private func message(_ f: AnagramStore.Feedback) -> String {
        switch f.result {
        case .found:
            if let w = store.game?.words.first(where: { $0.word == f.word.lowercased() }) {
                w.inGrid ? "\(f.word), shelved · +\(w.points)" : "\(f.word), off the shelf · +\(w.points)"
            } else {
                "\(f.word), shelved"
            }
        case .alreadyFound: "\(f.word) is already on the shelf"
        case .taken:
            if f.byOpponent, let w = store.game?.words.first(where: { $0.word == f.word.lowercased() }) {
                "\(store.opponentName) shelved \(f.word) · +\(w.points)"
            } else {
                "\(store.opponentName) shelved \(f.word) first"
            }
        case .tooShort: "Shh! At least \(store.catalog?.minWord ?? 3) letters"
        case .notTheLetters: "\(f.word) isn't in these letters"
        case .notAWord: "Shh! No \(f.word) in the catalogue"
        }
    }
}

private extension View {
    /// The card the crossword and the words off the shelf are each on, with
    /// room round it for its shadow.
    func pageCard() -> some View {
        libraryCard(cornerRadius: 4)
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 6)
    }
}

/// Every word, grouped by length, shortest first. A word not found yet shows
/// as a box per letter.
///
/// The columns are laid out here rather than with a lazy grid: a lazy grid
/// hasn't made the rows off screen, so it can't scroll to a word in one.
private struct WordList: View {
    let words: [AnagramGame.Word]
    let finished: Bool
    /// The word just found, to scroll to and light up.
    let highlight: String?
    /// A found (or revealed) word was tapped.
    var onDefine: (String) -> Void
    @State private var width: CGFloat = 0

    private static let spacing: CGFloat = 6

    private struct LengthGroup: Identifiable {
        let length: Int
        let items: [(index: Int, word: AnagramGame.Word)]
        var id: Int { length }
        var found: Int { items.filter { $0.word.found || $0.word.taken }.count }
    }

    private var groups: [LengthGroup] {
        let indexed = words.enumerated().map { (index: $0.offset, word: $0.element) }
        return Dictionary(grouping: indexed, by: \.word.length)
            .map { LengthGroup(length: $0.key, items: $0.value) }
            .sorted { $0.length < $1.length }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text("\(group.length) LETTERS").font(Library.serif(12, bold: true)).tracking(1.5).foregroundStyle(Library.mahogany)
                                Text("· \(group.found) of \(group.items.count)").font(Library.serif(12, italic: true)).foregroundStyle(Library.faded)
                                Rectangle().fill(Library.gilt.opacity(0.35)).frame(height: 0.75)
                            }
                            rows(group)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .padding()
            }
            .onChange(of: highlight) { scroll(proxy) }
            // Shown for a word just found: straight to it, once the columns
            // are laid out.
            .onChange(of: width) { old, _ in if old == 0 { scroll(proxy) } }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard width > 0, let highlight, let i = words.firstIndex(where: { $0.word == highlight }) else { return }
        withAnimation { proxy.scrollTo(Anchor(index: i), anchor: .center) }
    }

    /// A word's place to scroll to. Its own type, as a bare index would also
    /// match a row (named by its first word) or a group (named by its length).
    private struct Anchor: Hashable {
        let index: Int
    }

    /// A group's words in as many equal columns as fit the widest of them.
    private func rows(_ group: LengthGroup) -> some View {
        let cell = CGFloat(group.length) * 11 + 14
        let columns = max(1, Int((width + Self.spacing) / (cell + Self.spacing)))
        let columnWidth = columns > 0 && width > 0 ? (width - Self.spacing * CGFloat(columns - 1)) / CGFloat(columns) : cell
        let rows = stride(from: 0, to: group.items.count, by: columns).map { Array(group.items[$0..<min($0 + columns, group.items.count)]) }
        return VStack(alignment: .leading, spacing: Self.spacing) {
            ForEach(rows, id: \.first!.index) { row in
                HStack(spacing: Self.spacing) {
                    ForEach(row, id: \.index) { item in
                        WordCell(word: item.word, highlighted: item.word.word != nil && item.word.word == highlight)
                            .frame(width: columnWidth, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture { if let w = item.word.word { onDefine(w) } }
                            .accessibilityAddTraits(item.word.word == nil ? [] : .isButton)
                            .accessibilityHint(item.word.word == nil ? "" : "Shows its definition")
                            .id(Anchor(index: item.index))
                    }
                }
            }
        }
    }
}

private struct WordCell: View {
    let word: AnagramGame.Word
    let highlighted: Bool

    var body: some View {
        Group {
            if let text = word.word {
                Text(text.uppercased())
                    .font(.custom(word.found || word.taken ? "Baskerville-SemiBold" : "Baskerville-Italic", size: 16))
                    .tracking(0.5)
                    .foregroundStyle(highlighted ? Library.leather : word.found ? Library.ink : word.taken ? Library.rival : Library.stamp)
                    .lineLimit(1)
                    .fixedSize()
            } else {
                // A blank to fill in, a stroke of the pen per letter.
                HStack(spacing: 2.5) {
                    ForEach(0..<word.length, id: \.self) { _ in
                        Rectangle()
                            .fill(Library.faded.opacity(0.45))
                            .frame(width: 8.5, height: 1.25)
                    }
                }
                .frame(height: 14, alignment: .bottom)
                .accessibilityLabel("\(word.length)-letter word, not found yet")
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background(highlighted ? Library.brightGilt.opacity(0.35) : Color.clear, in: RoundedRectangle(cornerRadius: 3))
        .scaleEffect(highlighted ? 1.1 : 1, anchor: .leading)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: highlighted)
    }
}

/// The arrow: press it, then tap a square in the crossword to see its letter,
/// for a point a blank square of the words through it. It stays down until you've
/// picked one, or press it again.
private struct LetterPicker: View {
    let active: Bool
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Image(systemName: active ? "cursorarrow.click" : "cursorarrow")
                .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(active ? Library.paper : Library.mahogany)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if active {
                    RoundedRectangle(cornerRadius: 6).fill(Library.leather)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black.opacity(0.35), lineWidth: 2).blur(radius: 1.5)
                            .clipShape(RoundedRectangle(cornerRadius: 6)))
                } else {
                    Color.clear.libraryCard(cornerRadius: 6)
                }
            }
            .scaleEffect(active ? 0.95 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.15), value: active)
        .sensoryFeedback(.selection, trigger: active)
        .accessibilityLabel("Show a letter")
        .accessibilityValue(active ? "On" : "Off")
        .accessibilityHint("Then tap a square in the crossword to see its letter, for a point a blank square of the words through it")
    }
}

/// The way to the words that aren't in the crossword: the last one found
/// and how many there are. Tapped, it shows them all in the crossword's
/// place; tapped again, it goes back to the crossword.
private struct ShelfBar: View {
    let game: AnagramGame
    let extras: [AnagramGame.Word]
    /// The last word found that went off the shelf.
    let latest: String?
    let showingShelf: Bool
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: showingShelf ? "square.grid.3x3.fill" : "books.vertical.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Library.mahogany)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(showingShelf ? "BACK TO THE CROSSWORD" : "OFF THE SHELF")
                        .font(Library.serif(12, bold: true)).tracking(1.5)
                        .foregroundStyle(Library.mahogany)
                    detail
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(showingShelf ? "\(game.gridFound) of \(game.gridTotal)" : "\(extras.filter { $0.found || $0.taken }.count) of \(extras.count)")
                        .font(Library.serif(17, bold: true).monospacedDigit())
                        .foregroundStyle(Library.ink)
                        .contentTransition(.numericText())
                    Text(showingShelf ? "shelved" : "found")
                        .font(Library.serif(11, italic: true))
                        .foregroundStyle(Library.faded)
                }
                Image(systemName: showingShelf ? "chevron.down" : "chevron.up")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Library.faded)
            }
            .padding(.horizontal, 14)
            .frame(maxHeight: .infinity)
            .libraryCard(cornerRadius: 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: latest)
        .accessibilityHint(showingShelf ? "Shows the crossword" : "Shows every word that isn't in the crossword")
    }

    @ViewBuilder
    private var detail: some View {
        if showingShelf {
            Text("These words score double")
                .font(Library.serif(14, italic: true))
                .foregroundStyle(Library.faded)
        } else if let latest, let word = extras.first(where: { $0.word == latest }) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(latest.uppercased()).font(Library.serif(16, bold: true)).foregroundStyle(Library.leather)
                Text("+\(word.points)").font(Library.serif(14, italic: true)).foregroundStyle(Library.gilt)
            }
                .lineLimit(1)
                .id(latest)
                .transition(.push(from: .bottom))
        } else {
            Text("Each one scores double")
                .font(Library.serif(14, italic: true))
                .foregroundStyle(Library.faded)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

/// Every word in the crossword found: the score so far, and the way on to
/// the next puzzle once you've looked the words over.
private struct CompletedCard: View {
    let game: AnagramGame
    let busy: Bool
    /// In a match, the other player's name.
    let opponent: String
    var onNext: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text("Every volume shelved!")
                .font(Library.serif(24, bold: true))
                .foregroundStyle(Library.ink)
            Text(game.versus ? "You \(game.score) · \(opponent) \(game.opponentScore)" : "\(game.score) points so far · \(game.found) of \(game.total) words")
                .font(Library.serif(16, bold: true).monospacedDigit())
                .foregroundStyle(Library.leather)
            if let word = game.sourceWord {
                SourceWordLine(word: word)
            }
            Text("Tap a word for its definition")
                .font(Library.serif(14, italic: true))
                .foregroundStyle(Library.faded)
            if !game.versus {
                Button(action: onNext) {
                    HStack(spacing: 8) {
                        if busy { ProgressView().controlSize(.small) }
                        Text("Next \(game.letters.count) Letters")
                    }
                }
                .buttonStyle(LibraryButtonStyle())
                .disabled(busy)
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .libraryCard(cornerRadius: 8)
        .overlay(alignment: .topTrailing) {
            Text("COMPLETE")
                .font(Library.serif(13, bold: true))
                .tracking(2)
                .foregroundStyle(Library.stamp.opacity(0.8))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(Library.stamp.opacity(0.8), lineWidth: 1.5))
                .rotationEffect(.degrees(12))
                .offset(x: -6, y: -8)
        }
    }
}

/// "The letters spell" the word they were dealt from, in capitals.
private struct SourceWordLine: View {
    let word: String

    var body: some View {
        let lead = Text("The letters spell ").font(Library.serif(16, italic: true))
        let spelled = Text(word.uppercased()).font(Library.serif(16, bold: true))
        Text("\(lead)\(spelled)")
            .foregroundStyle(Library.faded)
    }
}

/// Given up: the game's over.
private struct FinishedCard: View {
    let game: AnagramGame
    var onAnother: () -> Void
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text("You shelved \(game.gridFound) of \(game.gridTotal)")
                .font(Library.serif(24, bold: true))
                .foregroundStyle(Library.ink)
            Text("\(game.score) points\(game.puzzle > 1 ? " · \(game.puzzle - 1) complete" : "") · \(game.found) of \(game.total) words")
                .font(Library.serif(16, bold: true).monospacedDigit())
                .foregroundStyle(Library.leather)
            if game.blanks > 0 && !game.versus {
                Text("Less \(game.blanks) for the blank \(game.blanks == 1 ? "square" : "squares")")
                    .font(Library.serif(14, italic: true).monospacedDigit())
                    .foregroundStyle(Library.faded)
            }
            if let word = game.sourceWord {
                SourceWordLine(word: word)
            }
            if game.found < game.total {
                Text("The words in red were overdue.")
                    .font(Library.serif(14, italic: true))
                    .foregroundStyle(Library.stamp)
            }
            if !game.versus {
                HStack {
                    if game.source == "dealt" {
                        Button("Another \(game.letters.count) Letters", action: onAnother)
                            .buttonStyle(LibraryButtonStyle())
                    }
                    Button("Done", action: onDone)
                        .buttonStyle(LibraryButtonStyle(prominent: false))
                }
                .padding(.top, 6)
            }
            PastGamesLink(game: .anagram)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .libraryCard(cornerRadius: 8)
    }
}
