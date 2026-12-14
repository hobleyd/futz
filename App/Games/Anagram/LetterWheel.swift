import SwiftUI

/// The letters in a circle. Drag from letter to letter to spell a word; drag
/// back onto the letter before to take the last one off. Letting go hands
/// the word to `onWord`. `onTrace` follows the word as it's traced.
struct LetterWheel: View {
    let letters: [Character]
    /// `order[place]` is the letter at each place round the circle, so a
    /// shuffle moves the tiles rather than relabelling them.
    let order: [Int]
    var enabled = true
    var onTrace: (String) -> Void = { _ in }
    var onWord: (String) -> Void
    var onShuffle: () -> Void

    /// The places traced so far.
    @State private var path: [Int] = []
    @State private var finger: CGPoint?

    var body: some View {
        GeometryReader { geo in
            let layout = Layout(size: geo.size, count: order.count)
            ZStack {
                // A leather-topped reading table, tooled in gilt.
                Circle()
                    .fill(RadialGradient(colors: [Library.leather.opacity(0.92), Library.leather], center: .center,
                                         startRadius: 0, endRadius: layout.diameter / 2))
                    .overlay(Circle().stroke(Library.gilt, lineWidth: 1.5).padding(5))
                    .overlay(Circle().stroke(Library.gilt.opacity(0.6), lineWidth: 0.75).padding(9))
                    .overlay(Circle().stroke(Library.mahogany, lineWidth: 4))
                    .shadow(color: Library.ink.opacity(0.4), radius: 8, y: 4)
                    .frame(width: layout.diameter, height: layout.diameter)
                    .position(layout.center)

                trail(layout)
                    .stroke(Library.brightGilt.opacity(0.75), style: StrokeStyle(lineWidth: layout.tile * 0.16, lineCap: .round, lineJoin: .round))

                ForEach(Array(order.enumerated()), id: \.element) { place, letter in
                    tile(letters[letter], chosen: path.contains(place), size: layout.tile)
                        .position(layout.point(place))
                }

                // Tapped through the drag gesture (see `drag`), which would
                // otherwise take the touch from a Button.
                Image(systemName: "shuffle")
                    .font(.title2.weight(.semibold))
                    .frame(width: layout.tile * 0.9, height: layout.tile * 0.9)
                    .background(Library.brass, in: Circle())
                    .overlay(Circle().stroke(Library.mahogany.opacity(0.5), lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
                    .foregroundStyle(Library.mahogany)
                    .position(layout.center)
                    .opacity(path.isEmpty ? 1 : 0)
                    .accessibilityElement()
                    .accessibilityLabel("Shuffle the letters")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { onShuffle() }
            }
            .contentShape(Rectangle())
            .gesture(drag(layout))
            .animation(.snappy(duration: 0.3), value: order)
        }
        .sensoryFeedback(.selection, trigger: path.count) { _, new in new > 0 }
        .accessibilityElement(children: .contain)
    }

    private func tile(_ letter: Character, chosen: Bool, size: CGFloat) -> some View {
        // An ivory type block; gilded once it's part of the word.
        Text(String(letter))
            .font(Library.serif(size * 0.56, bold: true))
            .foregroundStyle(chosen ? Library.ink : Library.ink.opacity(0.9))
            .frame(width: size, height: size)
            .background(chosen ? AnyShapeStyle(Library.brass) : AnyShapeStyle(Library.paper), in: RoundedRectangle(cornerRadius: size * 0.2))
            .overlay(RoundedRectangle(cornerRadius: size * 0.2).strokeBorder(chosen ? Library.mahogany.opacity(0.5) : Library.faded.opacity(0.35)))
            .shadow(color: .black.opacity(0.35), radius: chosen ? 4 : 2, y: chosen ? 3 : 2)
            .scaleEffect(chosen ? 1.08 : 1)
            .animation(.snappy(duration: 0.12), value: chosen)
    }

    /// The line from letter to letter, then on to the finger.
    private func trail(_ layout: Layout) -> Path {
        Path { p in
            guard let first = path.first else { return }
            p.move(to: layout.point(first))
            for i in path.dropFirst() { p.addLine(to: layout.point(i)) }
            if let finger { p.addLine(to: finger) }
        }
    }

    private func drag(_ layout: Layout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard enabled else { return }
                finger = value.location
                guard let i = layout.hit(value.location) else { return }
                if path.count >= 2, path[path.count - 2] == i {
                    path.removeLast()
                } else if !path.contains(i) {
                    path.append(i)
                } else {
                    return
                }
                onTrace(word)
            }
            .onEnded { value in
                let traced = word
                if path.isEmpty, layout.inCenter(value.startLocation), layout.inCenter(value.location) {
                    onShuffle()
                }
                path = []
                finger = nil
                onTrace("")
                if enabled, !traced.isEmpty { onWord(traced) }
            }
    }

    private var word: String { String(path.map { letters[order[$0]] }) }

    /// Where each letter sits: evenly round a circle, first at the top.
    struct Layout {
        let center: CGPoint
        let radius: CGFloat
        let tile: CGFloat
        let count: Int

        init(size: CGSize, count: Int) {
            let side = min(size.width, size.height)
            center = CGPoint(x: size.width / 2, y: size.height / 2)
            self.count = max(count, 1)
            // Tiles as big as fit round the circle, up to a comfortable size.
            let outer = side / 2
            let gap = sin(.pi / CGFloat(self.count))
            tile = min(side * 0.24, (outer * 2 * gap) / (1 + 2 * gap) * 0.9)
            radius = outer - tile / 2 - 4
        }

        var diameter: CGFloat { (radius + tile / 2 + 4) * 2 }

        func point(_ i: Int) -> CGPoint {
            let angle = 2 * .pi * CGFloat(i) / CGFloat(count)
            return CGPoint(x: center.x + radius * sin(angle), y: center.y - radius * cos(angle))
        }

        func inCenter(_ location: CGPoint) -> Bool {
            hypot(center.x - location.x, center.y - location.y) < tile / 2
        }

        /// The letter under `location`. The target is a little smaller than
        /// the tile, so a trace that cuts past a letter's edge doesn't pick
        /// it up.
        func hit(_ location: CGPoint) -> Int? {
            (0..<count).first { i in
                let p = point(i)
                return hypot(p.x - location.x, p.y - location.y) < tile * 0.42
            }
        }
    }
}
