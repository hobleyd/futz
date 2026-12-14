import SwiftUI

/// Playing a puzzle: every word to find above, shortest first and in as many
/// columns as fit; the word being traced; and the wheel of letters.
struct AnagramGameView: View {
    @Bindable var store: AnagramStore
    @Environment(\.dismiss) private var dismiss
    @State private var traced = ""
    @State private var showFeedback = false
    @State private var confirmReveal = false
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
        .confirmationDialog("Show every word?", isPresented: $confirmReveal, titleVisibility: .visible) {
            Button("Show Every Word", role: .destructive) { Task { await store.reveal() } }
        } message: {
            Text("That ends this puzzle.")
        }
        .sensoryFeedback(trigger: store.feedback) { _, new in
            switch new?.result {
            case .found: .success
            case nil: nil
            default: .warning
            }
        }
    }

    private func content(_ game: AnagramGame) -> some View {
        VStack(spacing: 0) {
            WordList(words: game.words, finished: game.finished, highlight: store.lastFound, scrollToken: store.feedback?.id,
                     onDefine: { defining = DefinedWord(word: $0) })
            Divider()
            if game.finished {
                FinishedCard(game: game,
                             onAnother: { Task { await store.start(length: game.letters.count) } },
                             onDone: { dismiss() })
                    .padding()
            } else {
                traceLine
                    .frame(height: 44)
                LetterWheel(letters: store.letters, order: store.order,
                            onTrace: { traced = $0 },
                            onWord: { word in Task { await store.guess(word) } },
                            onShuffle: { store.shuffle() })
                    .frame(maxWidth: 340)
                    .frame(height: 300)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
        }
        .task(id: store.feedback?.id) {
            guard store.feedback != nil else { return }
            showFeedback = true
            try? await Task.sleep(for: .seconds(1.6))
            showFeedback = false
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            Text(store.game.map { $0.source == "entered" ? "Your letters" : "\($0.letters.count) letters" } ?? "Anagrams")
                .font(.headline)
            if let game = store.game {
                Text("\(game.found) of \(game.total) found")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: game.found)
            }
        }
    }

    private var menu: some View {
        Menu {
            Button("Shuffle", systemImage: "shuffle") { store.shuffle() }
                .disabled(store.game?.finished != false)
            Button("Show Every Word", systemImage: "eye") { confirmReveal = true }
                .disabled(store.game?.finished != false)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    /// The word being traced, or what the last one came to.
    @ViewBuilder
    private var traceLine: some View {
        if !traced.isEmpty {
            Text(traced)
                .font(.system(.title, design: .rounded).weight(.bold))
                .tracking(2)
                .foregroundStyle(.tint)
        } else if showFeedback, let feedback = store.feedback {
            Label(message(feedback), systemImage: feedback.result == .found ? "checkmark.circle.fill" : "xmark.circle")
                .font(.headline)
                .foregroundStyle(feedback.result == .found ? Color.green : Color.secondary)
                .transition(.opacity)
        } else {
            Color.clear
        }
    }

    private func message(_ f: AnagramStore.Feedback) -> String {
        switch f.result {
        case .found: f.word
        case .alreadyFound: "\(f.word): already found"
        case .tooShort: "At least \(store.catalog?.minWord ?? 3) letters"
        case .notTheLetters: "\(f.word) doesn't fit the letters"
        case .notAWord: "\(f.word) isn't in the dictionary"
        }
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
    /// Changes with each guess, so finding (or re-tracing) the same word
    /// scrolls to it again.
    let scrollToken: UUID?
    /// A found (or revealed) word was tapped.
    var onDefine: (String) -> Void
    @State private var width: CGFloat = 0

    private static let spacing: CGFloat = 6

    private struct LengthGroup: Identifiable {
        let length: Int
        let items: [(index: Int, word: AnagramGame.Word)]
        var id: Int { length }
        var found: Int { items.filter(\.word.found).count }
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
                            Text("\(group.length) letters · \(group.found) of \(group.items.count)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            rows(group)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .padding()
            }
            .onChange(of: scrollToken) { scroll(proxy) }
            .onChange(of: highlight) { scroll(proxy) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let highlight, let i = words.firstIndex(where: { $0.word == highlight }) else { return }
        withAnimation { proxy.scrollTo(i, anchor: .center) }
    }

    /// A group's words in as many equal columns as fit the widest of them.
    private func rows(_ group: LengthGroup) -> some View {
        let cell = CGFloat(group.length) * 10.5 + 14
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
                            .id(item.index)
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
                    .font(.system(size: 15, weight: word.found ? .semibold : .regular, design: .monospaced))
                    .foregroundStyle(highlighted ? Color.green : word.found ? Color.primary : Color.red.opacity(0.8))
                    .lineLimit(1)
                    .fixedSize()
            } else {
                HStack(spacing: 2) {
                    ForEach(0..<word.length, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.secondary.opacity(0.25))
                            .frame(width: 8.5, height: 12)
                    }
                }
                .accessibilityLabel("\(word.length)-letter word, not found yet")
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background(highlighted ? Color.green.opacity(0.18) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
        .scaleEffect(highlighted ? 1.1 : 1, anchor: .leading)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: highlighted)
    }
}

private struct FinishedCard: View {
    let game: AnagramGame
    var onAnother: () -> Void
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text(game.revealed ? "You found \(game.found) of \(game.total)" : "You found every word!")
                .font(.title3.bold())
            if let word = game.sourceWord {
                Text("The letters spell \(word.uppercased())")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if game.revealed && game.found < game.total {
                Text("The words in red are the ones you missed.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            HStack {
                if game.source == "dealt" {
                    Button("Another \(game.letters.count) Letters", action: onAnother)
                        .buttonStyle(.borderedProminent)
                }
                Button("Done", action: onDone)
                    .buttonStyle(.bordered)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }
}
