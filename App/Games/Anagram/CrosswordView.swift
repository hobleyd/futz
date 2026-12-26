import SwiftUI

/// The puzzle's crossword: a tile per letter, blank until a word through it
/// is found (or shown). Scales to fit the space it's given. Tap a letter of a
/// word you've found for its definition, or, while `picking`, a blank square
/// to see its letter.
struct CrosswordView: View {
    let grid: AnagramGame.Grid
    /// The word just found, to light up.
    let highlight: String?
    /// Waiting for a square to show the letter of.
    var picking = false
    /// How big a square gets, however much room there is.
    var largestCell: CGFloat = 38
    var onDefine: (String) -> Void
    var onPick: (Int, Int) -> Void = { _, _ in }


    /// What's in a cell: its letter once a word through it is shown, and
    /// whether that's because it was found.
    private struct Cell {
        var letter: Character?
        var found = false
        /// The words through it that are shown, the one just found first.
        var words: [String] = []
        var lit = false
        /// Shown for points, not found.
        var bought = false
        /// In a match, found by the other player.
        var taken = false
        /// What showing its letter would cost.
        var cost = 0
    }

    private var cells: [Int: Cell] {
        var cells: [Int: Cell] = [:]
        let known = grid.knownSquares
        for entry in grid.entries {
            let blanks = grid.blanks(in: entry, known: known)
            for (k, at) in entry.cells.enumerated() {
                let key = at.row * grid.cols + at.col
                var cell = cells[key] ?? Cell()
                cell.cost += blanks
                if let word = entry.word {
                    cell.letter = Character(word[word.index(word.startIndex, offsetBy: k)].uppercased())
                    cell.found = cell.found || entry.found
                    // A square both players' words cross is theirs only if
                    // nothing of this player's goes through it.
                    cell.taken = (cell.taken || entry.taken) && !cell.found
                    if word == highlight {
                        cell.words.insert(word, at: 0)
                        cell.lit = true
                    } else {
                        cell.words.append(word)
                    }
                }
                cells[key] = cell
            }
        }
        for shown in grid.shown {
            let key = shown.row * grid.cols + shown.col
            guard var cell = cells[key], cell.letter == nil else { continue }
            cell.letter = Character(shown.letter.uppercased())
            cell.bought = true
            cells[key] = cell
        }
        return cells
    }

    var body: some View {
        let cells = cells
        GeometryReader { geo in
            let size = min(geo.size.width / CGFloat(grid.cols), geo.size.height / CGFloat(grid.rows), largestCell)
            let width = size * CGFloat(grid.cols)
            let height = size * CGFloat(grid.rows)
            ZStack(alignment: .topLeading) {
                ForEach(Array(cells.keys), id: \.self) { key in
                    let cell = cells[key]!
                    tile(cell, size: size)
                        .offset(x: CGFloat(key % grid.cols) * size, y: CGFloat(key / grid.cols) * size)
                        .onTapGesture {
                            if picking {
                                if cell.letter == nil { onPick(key / grid.cols, key % grid.cols) }
                            } else if let w = cell.words.first {
                                onDefine(w)
                            }
                        }
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(CGFloat(max(grid.cols, 1)) / CGFloat(max(grid.rows, 1)), contentMode: .fit)
        .frame(maxWidth: largestCell * CGFloat(grid.cols), maxHeight: largestCell * CGFloat(grid.rows))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func tile(_ cell: Cell, size: CGFloat) -> some View {
        let inset = max(1, size * 0.05)
        return ZStack {
            RoundedRectangle(cornerRadius: size * 0.12)
                .fill(cell.lit ? Library.brightGilt.opacity(0.55) : picking && cell.letter == nil ? Library.brightGilt.opacity(0.22) : Library.paper)
            RoundedRectangle(cornerRadius: size * 0.12)
                .stroke(picking && cell.letter == nil ? Library.gilt : Library.faded.opacity(0.45),
                        style: StrokeStyle(lineWidth: picking && cell.letter == nil ? 1.25 : 0.75, dash: picking && cell.letter == nil ? [3, 2] : []))
            if picking && cell.letter == nil {
                Text("−\(cell.cost)")
                    .font(Library.serif(size * 0.34, bold: true).monospacedDigit())
                    .foregroundStyle(Library.mahogany.opacity(0.75))
                    .minimumScaleFactor(0.6)
                    .transition(.opacity)
            }
            if let letter = cell.letter {
                Text(String(letter))
                    .font(.custom(cell.bought ? "Baskerville-SemiBoldItalic" : "Baskerville-SemiBold", size: size * 0.62))
                    .foregroundStyle(cell.bought ? Library.gilt : cell.found ? Library.ink : cell.taken ? Library.rival : Library.stamp)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .padding(inset)
        .frame(width: size, height: size)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: cell.letter)
        .animation(.easeOut(duration: 0.3), value: cell.lit)
        .animation(.easeOut(duration: 0.2), value: picking)
    }

    private var accessibilityText: String {
        let found = grid.entries.filter(\.found).count
        let words = grid.entries.compactMap(\.word).map { $0.uppercased() }
        let shown = words.isEmpty ? "" : ": " + words.joined(separator: ", ")
        return "Crossword, \(found) of \(grid.entries.count) words found\(shown)"
    }
}
