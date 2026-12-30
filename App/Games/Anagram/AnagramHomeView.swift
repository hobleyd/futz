import SwiftUI

/// Anagrams' front page: carry on, pick how many letters, or type in your
/// own letters to find every word in them.
struct AnagramHomeView: View {
    @Bindable var store: AnagramStore
    @Bindable var navigator: Navigator
    @State private var pending: Pending?
    @State private var ownLetters = ""
    @FocusState private var typing: Bool

    /// A new puzzle waiting on "lose the one in progress?".
    private enum Pending: Identifiable {
        case length(Int)
        case letters(String)
        var id: String {
            switch self {
            case let .length(n): "length\(n)"
            case let .letters(s): "letters\(s)"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 4) {
                    Image(systemName: "books.vertical.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(Library.mahogany)
                    Text("The Reading Room")
                        .font(Library.serif(28, bold: true))
                        .foregroundStyle(Library.ink)
                    Text("Find every word hidden in the letters. Quietly.")
                        .font(Library.serif(16, italic: true))
                        .foregroundStyle(Library.faded)
                }
                .padding(.top, 4)

                if let game = store.inProgress {
                    Button { navigator.path.append(.anagramGame) } label: {
                        Bookmark(title: "Return to your reading",
                                 detail: "\(game.source == "entered" ? "Your letters" : "\(game.letters.count) letters") · \(game.gridFound) of \(game.gridTotal) shelved · \(game.score) points")
                    }
                    .buttonStyle(.plain)
                }

                PastGamesRow(game: .anagram)

                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("The card catalogue")
                    if let catalog = store.catalog {
                        CatalogueCabinet(lengths: catalog.lengths) { begin(.length($0)) }
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    }
                    Text("Open a drawer for the letters of a word that long, mixed up. Fill in the crossword of the words they make to finish; a word that's not in it scores double.")
                        .font(Library.serif(14, italic: true))
                        .foregroundStyle(Library.faded)
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("Request slip")
                    requestSlip
                    if let catalog = store.catalog {
                        Text("Up to \(catalog.maxLetters) letters. The collection: Collins Scrabble Words, \(catalog.dictionarySize.formatted()) volumes.")
                            .font(Library.serif(14, italic: true))
                            .foregroundStyle(Library.faded)
                    }
                }
            }
            .padding()
            .comfortableWidth()
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { store.gridLimits = AnagramGameView.gridLimits(for: $0) }
        .libraryScreen()
        .navigationTitle("Anagrams")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Anagrams").font(Library.serif(19, bold: true)).foregroundStyle(Library.ink)
            }
        }
        .disabled(store.busy)
        .overlay { if store.busy { ProgressView().controlSize(.large) } }
        .task { await store.load() }
        .confirmationDialog("Start a new puzzle?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { p in
            Button("Start", role: .destructive) { start(p) }
        } message: { _ in
            Text("The puzzle you're part-way through will be lost.")
        }
    }

    /// A library request slip: type the letters, hand it in.
    private var requestSlip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("REQUEST").font(Library.typewriter(12)).tracking(3).foregroundStyle(Library.stamp)
                Spacer()
                Text("Form 7-A")
                    .font(Library.typewriter(12))
                    .foregroundStyle(Library.faded)
            }
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text("Letters:").font(Library.typewriter(15)).foregroundStyle(Library.faded)
                VStack(spacing: 2) {
                    TextField("", text: $ownLetters, prompt: Text("e.g. your Scrabble rack").foregroundStyle(Library.faded.opacity(0.5)))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(Library.typewriter(20))
                        .foregroundStyle(Library.ink)
                        .focused($typing)
                        .submitLabel(.go)
                        .onSubmit(submitOwn)
                    Rectangle().fill(Library.faded.opacity(0.5)).frame(height: 0.75)
                }
            }
            HStack {
                Spacer()
                Button("Find Every Word", action: submitOwn)
                    .buttonStyle(LibraryButtonStyle())
                    .disabled(ownLetterCount < (store.catalog?.minWord ?? 3))
                    .opacity(ownLetterCount < (store.catalog?.minWord ?? 3) ? 0.5 : 1)
            }
        }
        .padding(14)
        .background(Color(red: 0.98, green: 0.93, blue: 0.80), in: Rectangle())
        .overlay(Rectangle().stroke(Library.faded.opacity(0.3), lineWidth: 0.75))
        .overlay(alignment: .top) { Rectangle().fill(Library.stamp.opacity(0.6)).frame(height: 2).padding(.top, 30) }
        .rotationEffect(.degrees(-0.6))
        .shadow(color: Library.ink.opacity(0.15), radius: 3, y: 2)
    }

    private var ownLetterCount: Int { ownLetters.filter(\.isLetter).count }

    private func submitOwn() {
        guard ownLetterCount >= (store.catalog?.minWord ?? 3) else { return }
        typing = false
        begin(.letters(ownLetters))
    }

    private func begin(_ p: Pending) {
        if store.inProgress != nil { pending = p } else { start(p) }
    }

    private func start(_ p: Pending) {
        Task {
            let ok = switch p {
            case let .length(n): await store.start(length: n)
            case let .letters(s): await store.enter(letters: s)
            }
            if ok {
                if case .letters = p { ownLetters = "" }
                navigator.path.append(.anagramGame)
            }
        }
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 8) {
            Text(text.uppercased()).font(Library.serif(13, bold: true)).tracking(2).foregroundStyle(Library.mahogany)
                .fixedSize()
            Rectangle().fill(Library.gilt.opacity(0.5)).frame(height: 0.75)
        }
    }
}

/// A ribbon bookmark: where you left off.
private struct Bookmark: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "bookmark.fill")
                .font(.system(size: 30))
                .foregroundStyle(Library.stamp)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Library.serif(19, bold: true)).foregroundStyle(Library.ink)
                Text(detail).font(Library.serif(15, italic: true)).foregroundStyle(Library.faded)
            }
            Spacer()
            Image(systemName: "book.fill").font(.title2).foregroundStyle(Library.mahogany)
        }
        .padding(14)
        .libraryCard()
        .contentShape(Rectangle())
    }
}

/// A wooden card-catalogue cabinet: a drawer for each length, two abreast.
private struct CatalogueCabinet: View {
    let lengths: [AnagramCatalog.Length]
    var onOpen: (Int) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(lengths) { length in
                Button { onOpen(length.length) } label: { Drawer(length: length) }
                    .buttonStyle(DrawerPress())
            }
        }
        .padding(10)
        .background(Library.wood, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black.opacity(0.35), lineWidth: 1))
        .shadow(color: Library.ink.opacity(0.35), radius: 6, y: 4)
    }
}

/// A drawer front: a card in a brass label holder, and a brass pull.
private struct Drawer: View {
    let length: AnagramCatalog.Length

    var body: some View {
        VStack(spacing: 6) {
            VStack(spacing: 1) {
                Text("\(length.length) letters").font(Library.serif(17, bold: true)).foregroundStyle(Library.ink)
                Text(stats).font(Library.serif(11, italic: true)).foregroundStyle(Library.faded).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(Library.paper)
            .padding(3)
            .background(Library.brass, in: RoundedRectangle(cornerRadius: 2))
            .padding(.horizontal, 14)
            Capsule()
                .fill(Library.brass)
                .frame(width: 34, height: 7)
                .shadow(color: .black.opacity(0.5), radius: 1, y: 1.5)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [Color(red: 0.62, green: 0.36, blue: 0.20), Color(red: 0.47, green: 0.25, blue: 0.13)],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(.black.opacity(0.4), lineWidth: 1))
        .overlay(RoundedRectangle(cornerRadius: 2).stroke(.white.opacity(0.12), lineWidth: 0.75).padding(2))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Starts a puzzle of \(length.length) letters")
    }

    private var stats: String {
        guard length.played > 0 else { return "unopened" }
        var text = "\(length.played) read"
        if length.completed > 0 { text += " · \(length.completed) complete" }
        if let best = length.bestScore { text += " · best \(best)" }
        return text
    }
}

/// A drawer slides out a little when pressed.
private struct DrawerPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 1.04 : 1)
            .shadow(color: .black.opacity(configuration.isPressed ? 0.45 : 0), radius: 4, y: 3)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
