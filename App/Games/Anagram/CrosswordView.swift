import SwiftUI

/// The puzzle's crossword: a tile per letter, blank until a word through it
/// is found. Scales to fit the space it's given. Tap a letter of a word you've
/// found for its definition.
struct CrosswordView: View {
    let grid: AnagramGame.Grid
    /// The word just found, to light up.
    let highlight: String?
    var onDefine: (String) -> Void

    private static let largestCell: CGFloat = 38

    /// What's in a cell: its letter once a word through it is shown, and
    /// whether that's because it was found.
    private struct Cell {
        var letter: Character?
        var found = false
        /// The words through it that are shown, the one just found first.
        var words: [String] = []
        var lit = false
    }

    private var cells: [Int: Cell] {
        var cells: [Int: Cell] = [:]
        for entry in grid.entries {
            for (k, at) in entry.cells.enumerated() {
                let key = at.row * grid.cols + at.col
                var cell = cells[key] ?? Cell()
                if let word = entry.word {
                    cell.letter = Character(word[word.index(word.startIndex, offsetBy: k)].uppercased())
                    cell.found = cell.found || entry.found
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
        return cells
    }

    var body: some View {
        let cells = cells
        GeometryReader { geo in
            let size = min(geo.size.width / CGFloat(grid.cols), geo.size.height / CGFloat(grid.rows), Self.largestCell)
            let width = size * CGFloat(grid.cols)
            let height = size * CGFloat(grid.rows)
            ZStack(alignment: .topLeading) {
                ForEach(Array(cells.keys), id: \.self) { key in
                    let cell = cells[key]!
                    tile(cell, size: size)
                        .offset(x: CGFloat(key % grid.cols) * size, y: CGFloat(key / grid.cols) * size)
                        .onTapGesture { if let w = cell.words.first { onDefine(w) } }
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(CGFloat(max(grid.cols, 1)) / CGFloat(max(grid.rows, 1)), contentMode: .fit)
        .frame(maxWidth: Self.largestCell * CGFloat(grid.cols), maxHeight: Self.largestCell * CGFloat(grid.rows))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func tile(_ cell: Cell, size: CGFloat) -> some View {
        let inset = max(1, size * 0.05)
        return ZStack {
            RoundedRectangle(cornerRadius: size * 0.12)
                .fill(cell.lit ? Library.brightGilt.opacity(0.55) : Library.paper)
            RoundedRectangle(cornerRadius: size * 0.12)
                .stroke(Library.faded.opacity(0.45), lineWidth: 0.75)
            if let letter = cell.letter {
                Text(String(letter))
                    .font(.custom("Baskerville-SemiBold", size: size * 0.62))
                    .foregroundStyle(cell.found ? Library.ink : Library.stamp)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .padding(inset)
        .frame(width: size, height: size)
        .animation(.spring(duration: 0.35, bounce: 0.4), value: cell.letter)
        .animation(.easeOut(duration: 0.3), value: cell.lit)
    }

    private var accessibilityText: String {
        let found = grid.entries.filter(\.found).count
        let words = grid.entries.compactMap(\.word).map { $0.uppercased() }
        let shown = words.isEmpty ? "" : ": " + words.joined(separator: ", ")
        return "Crossword, \(found) of \(grid.entries.count) words found\(shown)"
    }
}
