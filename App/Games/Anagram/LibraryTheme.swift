import SwiftUI

/// Anagrams' look: a reading room. Parchment, sepia ink, gilt, leather and
/// mahogany, set in Baskerville, with a typewriter for request slips.
enum Library {
    static let ink = Color(red: 0.17, green: 0.11, blue: 0.07)
    static let faded = Color(red: 0.42, green: 0.33, blue: 0.24)
    static let parchment = Color(red: 0.96, green: 0.92, blue: 0.82)
    static let paper = Color(red: 0.99, green: 0.97, blue: 0.91)
    static let gilt = Color(red: 0.72, green: 0.53, blue: 0.17)
    static let brightGilt = Color(red: 0.90, green: 0.74, blue: 0.36)
    static let leather = Color(red: 0.16, green: 0.29, blue: 0.22)
    static let mahogany = Color(red: 0.40, green: 0.18, blue: 0.11)
    static let stamp = Color(red: 0.66, green: 0.18, blue: 0.16)
    /// In a match, the other player's words: another reader's ink.
    static let rival = Color(red: 0.17, green: 0.29, blue: 0.55)

    static func serif(_ size: CGFloat, bold: Bool = false, italic: Bool = false) -> Font {
        let name = switch (bold, italic) {
        case (true, true): "Baskerville-SemiBoldItalic"
        case (true, false): "Baskerville-SemiBold"
        case (false, true): "Baskerville-Italic"
        case (false, false): "Baskerville"
        }
        return .custom(name, size: size)
    }

    static func typewriter(_ size: CGFloat) -> Font { .custom("AmericanTypewriter", size: size) }

    /// Wood, for drawers and shelves.
    static let wood = LinearGradient(colors: [Color(red: 0.55, green: 0.30, blue: 0.16), Color(red: 0.36, green: 0.18, blue: 0.09)],
                                     startPoint: .top, endPoint: .bottom)
    static let brass = LinearGradient(colors: [Color(red: 0.96, green: 0.84, blue: 0.52), Color(red: 0.70, green: 0.52, blue: 0.20)],
                                      startPoint: .top, endPoint: .bottom)
}

/// An old page: parchment, darker at the edges, with a fine grain.
struct LibraryBackground: View {
    var body: some View {
        ZStack {
            Library.parchment
            RadialGradient(colors: [.clear, Color(red: 0.55, green: 0.38, blue: 0.18).opacity(0.22)],
                           center: .center, startRadius: 180, endRadius: 620)
            Canvas { context, size in
                // Deterministic speckle, so it doesn't crawl on redraw.
                var seed: UInt64 = 0x5EED
                for _ in 0..<900 {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    let x = CGFloat(seed >> 40 & 0xFFFF) / 65535 * size.width
                    let y = CGFloat(seed >> 20 & 0xFFFF) / 65535 * size.height
                    let r = CGFloat(seed & 0x3) * 0.35 + 0.3
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                                 with: .color(Library.faded.opacity(0.12)))
                }
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// The reading room's light, its parchment, and a navigation bar to suit.
    func libraryScreen() -> some View {
        background { LibraryBackground() }
            .environment(\.colorScheme, .light)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(Library.mahogany)
    }

    /// A card of good paper, lightly shadowed.
    func libraryCard(cornerRadius: CGFloat = 6) -> some View {
        background(Library.paper, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).stroke(Library.faded.opacity(0.25), lineWidth: 0.75))
            .shadow(color: Library.ink.opacity(0.15), radius: 3, y: 2)
    }
}

/// A leather-and-gilt button.
struct LibraryButtonStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Library.serif(17, bold: true))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .foregroundStyle(prominent ? Library.brightGilt : Library.mahogany)
            .background(prominent ? AnyShapeStyle(Library.leather) : AnyShapeStyle(Library.paper), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(prominent ? Library.gilt : Library.mahogany.opacity(0.4), lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Library.gilt.opacity(prominent ? 0.45 : 0), lineWidth: 0.5).padding(3))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
