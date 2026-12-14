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
        List {
            if let game = store.inProgress {
                Section {
                    Button {
                        navigator.path.append(.anagramGame)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Continue").font(.headline)
                                Text("\(game.source == "entered" ? "Your letters" : "\(game.letters.count) letters") · \(game.found) of \(game.total) found")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill").font(.title).foregroundStyle(.tint)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            Section {
                if let catalog = store.catalog {
                    ForEach(catalog.lengths) { length in
                        Button { begin(.length(length.length)) } label: {
                            LengthRow(length: length)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            } header: {
                Text("How many letters?")
            } footer: {
                Text("The letters of a word that long, mixed up. Find every word of \(store.catalog?.minWord ?? 3) letters or more in them.")
            }

            Section {
                HStack {
                    TextField("Letters", text: $ownLetters)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                        .focused($typing)
                        .submitLabel(.go)
                        .onSubmit(submitOwn)
                    Button("Find Words", action: submitOwn)
                        .disabled(ownLetterCount < (store.catalog?.minWord ?? 3))
                }
            } header: {
                Text("Your own letters")
            } footer: {
                if let catalog = store.catalog {
                    Text("Up to \(catalog.maxLetters) letters. Words from Collins Scrabble Words: \(catalog.dictionarySize.formatted()) of them.")
                }
            }
        }
        .navigationTitle("Anagrams")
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

private struct LengthRow: View {
    let length: AnagramCatalog.Length

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(length.length) letters").font(.body.weight(.medium))
                if length.played > 0 {
                    Text(stats)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.tint)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .accessibilityHint("Starts a puzzle of \(length.length) letters")
    }

    private var stats: String {
        var parts = ["\(length.played) played"]
        if length.completed > 0 { parts.append("\(length.completed) with every word found") }
        return parts.joined(separator: " · ")
    }
}
