import SwiftUI

/// The colours of the buses and the outfits: a name and a symbol each, so
/// they can be told apart without telling colours apart. The engine numbers
/// them 0–7.
struct Livery {
    let name: String
    let symbol: String
    let color: Color
    /// The symbol on it: white, or dark on a bright one.
    var ink: Color = .white

    static let all: [Livery] = [
        Livery(name: "Red", symbol: "heart.fill", color: Color(red: 0.84, green: 0.14, blue: 0.16)),
        Livery(name: "Blue", symbol: "drop.fill", color: Color(red: 0.13, green: 0.36, blue: 0.84)),
        Livery(name: "Yellow", symbol: "sun.max.fill", color: Color(red: 0.99, green: 0.82, blue: 0.10), ink: Street.ink),
        Livery(name: "Green", symbol: "leaf.fill", color: Color(red: 0.10, green: 0.52, blue: 0.26)),
        Livery(name: "Purple", symbol: "moon.fill", color: Color(red: 0.47, green: 0.22, blue: 0.68)),
        Livery(name: "Orange", symbol: "flame.fill", color: Color(red: 0.98, green: 0.50, blue: 0.08), ink: Street.ink),
        Livery(name: "Pink", symbol: "star.fill", color: Color(red: 0.98, green: 0.56, blue: 0.75), ink: Street.ink),
        Livery(name: "Turquoise", symbol: "snowflake", color: Color(red: 0.20, green: 0.78, blue: 0.80), ink: Street.ink),
    ]

    static func of(_ n: Int) -> Livery { all[((n % all.count) + all.count) % all.count] }
}

/// Bus Stop's look: a wet-weather high street. Paving, asphalt with painted
/// bays, and signs in Gill Sans, like a destination blind.
enum Street {
    static let ink = Color(red: 0.13, green: 0.14, blue: 0.18)
    static let paving = Color(red: 0.86, green: 0.85, blue: 0.82)
    static let pavingDark = Color(red: 0.76, green: 0.75, blue: 0.72)
    static let asphalt = Color(red: 0.27, green: 0.28, blue: 0.32)
    static let depot = Color(red: 0.40, green: 0.42, blue: 0.46)
    static let paint = Color(red: 0.98, green: 0.84, blue: 0.30)
    static let blind = Color(red: 0.09, green: 0.09, blue: 0.10)
    static let card = Color(red: 0.98, green: 0.98, blue: 0.96)

    static func font(_ size: CGFloat, bold: Bool = true) -> Font {
        .custom(bold ? "GillSans-Bold" : "GillSans", size: size)
    }
}

/// A bus from the side: a window for each seat, with whoever's aboard in it.
/// Drawn at one size; scale it to fit.
struct BusFigure: View {
    let colour: Int
    let aboard: Int
    let seats: Int

    static let size = CGSize(width: 120, height: 64)

    var body: some View {
        let livery = Livery.of(colour)
        ZStack(alignment: .topLeading) {
            // Wheels
            ForEach([24.0, 94.0], id: \.self) { x in
                Circle().fill(Street.blind)
                    .overlay(Circle().fill(Color(white: 0.75)).padding(5))
                    .frame(width: 19, height: 19)
                    .offset(x: x - 9.5, y: 45)
            }
            UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 5, bottomTrailingRadius: 7, topTrailingRadius: 13)
                .fill(LinearGradient(colors: [livery.color.mix(with: .white, by: 0.18), livery.color, livery.color.mix(with: .black, by: 0.18)],
                                     startPoint: .top, endPoint: .bottom))
                .stroke(Color.black.opacity(0.35), lineWidth: 1)
                .frame(width: 120, height: 54)
            HStack(spacing: 3) {
                ForEach(0..<seats, id: \.self) { seat in window(taken: seat < aboard, livery) }
            }
            .frame(width: 92, height: 23)
            .offset(x: 6, y: 7)
            // The windscreen, at the front.
            UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 2, bottomTrailingRadius: 3, topTrailingRadius: 9)
                .fill(Color(red: 0.78, green: 0.90, blue: 0.96))
                .frame(width: 15, height: 27)
                .offset(x: 102, y: 7)
            Capsule().fill(.white.opacity(0.55)).frame(width: 34, height: 2.5).offset(x: 8, y: 40)
            Capsule().fill(.white.opacity(0.55)).frame(width: 34, height: 2.5).offset(x: 72, y: 40)
            Image(systemName: livery.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(livery.ink)
                .frame(width: 24, height: 20)
                .offset(x: 45, y: 32)
            Circle().fill(Color(red: 1, green: 0.95, blue: 0.7)).frame(width: 6, height: 6).offset(x: 111, y: 41)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    }

    private func window(taken: Bool, _ livery: Livery) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(taken ? Color(red: 1.0, green: 0.95, blue: 0.80) : Color(red: 0.24, green: 0.30, blue: 0.38))
            .overlay(alignment: .bottom) {
                if taken {
                    VStack(spacing: -1) {
                        Circle().fill(PersonFigure.skin[1]).frame(width: 9, height: 9)
                        UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5)
                            .fill(livery.color.mix(with: .black, by: 0.1))
                            .frame(width: 15, height: 7)
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

/// Someone in the queue, dressed head to toe in one colour, with its symbol
/// on their chest. Their hair and skin come from `id`, so they stay the same.
struct PersonFigure: View {
    let id: Int
    let colour: Int

    static let size = CGSize(width: 26, height: 42)
    static let skin: [Color] = [
        Color(red: 0.99, green: 0.86, blue: 0.75), Color(red: 0.91, green: 0.72, blue: 0.55),
        Color(red: 0.72, green: 0.50, blue: 0.34), Color(red: 0.45, green: 0.29, blue: 0.19),
    ]
    private static let hair: [Color] = [
        Color(red: 0.14, green: 0.10, blue: 0.09), Color(red: 0.42, green: 0.25, blue: 0.13),
        Color(red: 0.86, green: 0.68, blue: 0.36), Color(red: 0.66, green: 0.66, blue: 0.68), Color(red: 0.62, green: 0.27, blue: 0.12),
    ]

    var body: some View {
        let livery = Livery.of(colour)
        let mix = id &* 7 + 3
        let hatted = mix % 4 == 0
        let dark = livery.color.mix(with: .black, by: 0.28)
        ZStack(alignment: .top) {
            Ellipse().fill(.black.opacity(0.16)).frame(width: 22, height: 5).offset(y: 38)
            // Trousers
            HStack(spacing: 2) {
                Capsule().fill(dark).frame(width: 6, height: 15)
                Capsule().fill(dark).frame(width: 6, height: 15)
            }
            .offset(y: 26)
            // Coat
            UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 9)
                .fill(livery.color)
                .stroke(dark, lineWidth: 0.8)
                .frame(width: 22, height: 19)
                .offset(y: 13)
            Image(systemName: livery.symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(livery.ink)
                .frame(width: 14, height: 12)
                .offset(y: 17)
            // Head: hair (or a hat to match) behind the face
            Circle().fill(hatted ? dark : Self.hair[mix % Self.hair.count]).frame(width: 15, height: 15)
            Circle().fill(Self.skin[(id / 2 &* 5 + id) % Self.skin.count]).frame(width: 12, height: 12).offset(y: 3)
            if hatted { Capsule().fill(dark).frame(width: 18, height: 3.5).offset(y: 3) }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
    }
}

/// A line on a bus's destination blind: pale yellow on black.
struct BlindText: View {
    let text: String
    var size: CGFloat = 22

    var body: some View {
        Text(text)
            .font(Street.font(size))
            .foregroundStyle(Street.paint)
            .padding(.horizontal, size * 0.6)
            .padding(.vertical, size * 0.25)
            .background(Street.blind, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.18), lineWidth: 1))
    }
}

/// Paving slabs.
struct PavingBackground: View {
    var body: some View {
        Canvas { gc, size in
            gc.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Street.paving))
            let slab = CGSize(width: 64, height: 40)
            var joints = Path()
            var row = 0
            while CGFloat(row) * slab.height < size.height {
                let y = CGFloat(row) * slab.height
                joints.move(to: CGPoint(x: 0, y: y))
                joints.addLine(to: CGPoint(x: size.width, y: y))
                var x: CGFloat = row % 2 == 0 ? 0 : slab.width / 2
                while x < size.width {
                    joints.move(to: CGPoint(x: x, y: y))
                    joints.addLine(to: CGPoint(x: x, y: y + slab.height))
                    x += slab.width
                }
                row += 1
            }
            gc.stroke(joints, with: .color(Street.pavingDark.opacity(0.7)), lineWidth: 1)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// The high street: light, on paving, with a navigation bar to suit.
    func streetScreen(title: String) -> some View {
        background { PavingBackground() }
            .environment(\.colorScheme, .light)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(Street.font(20)).foregroundStyle(Street.ink)
                }
            }
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(Livery.of(0).color)
    }

    /// A timetable card.
    func streetCard(highlighted: Bool = false) -> some View {
        padding(14)
            .background(Street.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(highlighted ? Livery.of(0).color : Street.ink.opacity(0.18),
                                                              lineWidth: highlighted ? 2 : 1))
            .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
    }
}
