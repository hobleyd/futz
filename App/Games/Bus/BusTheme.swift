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

/// A bus from above, facing right: a glass roof over each seat, showing
/// who's aboard, and its symbol up by the driver. Drawn at one size; scale
/// and turn it to fit.
struct BusFigure: View {
    let colour: Int
    let aboard: Int
    let seats: Int
    /// Which way it'll be turned, so the symbol can be kept upright.
    var heading = 0.0
    var braking = false
    var indicating = false

    static let size = CGSize(width: 116, height: 48)
    /// From the front axle to the back.
    static let wheelbase: CGFloat = 66

    var body: some View {
        let livery = Livery.of(colour)
        let edge = livery.color.mix(with: .black, by: 0.4)
        ZStack {
            // Mirrors, out in front.
            ForEach([-1.0, 1.0], id: \.self) { side in
                Capsule().fill(Street.blind).frame(width: 5, height: 9).offset(x: 48, y: side * 25)
            }
            UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6, bottomTrailingRadius: 13, topTrailingRadius: 13)
                .fill(LinearGradient(colors: [livery.color.mix(with: .white, by: 0.16), livery.color, livery.color.mix(with: .black, by: 0.14)],
                                     startPoint: .top, endPoint: .bottom))
                .stroke(edge, lineWidth: 1.2)
            // The windscreen
            UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 9, topTrailingRadius: 9)
                .fill(LinearGradient(colors: [Color(red: 0.80, green: 0.92, blue: 0.98), Color(red: 0.45, green: 0.60, blue: 0.72)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 11, height: 38)
                .offset(x: 48)
            HStack(spacing: 2.5) {
                ForEach(0..<seats, id: \.self) { seat in roof(taken: seat < aboard, seat: seat, livery) }
            }
            .frame(width: 70, height: 32)
            .offset(x: -18)
            Image(systemName: livery.symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(livery.ink)
                .frame(width: 24, height: 24)
                .rotationEffect(.radians(-heading))
                .offset(x: 29.5)
            lights
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private var lights: some View {
        ForEach([-1.0, 1.0], id: \.self) { side in
            Capsule().fill(Color(red: 1, green: 0.96, blue: 0.75)).frame(width: 4, height: 8).offset(x: 55, y: side * 14)
            Capsule().fill(braking ? Color(red: 1, green: 0.18, blue: 0.12) : Color(red: 0.45, green: 0.05, blue: 0.05))
                .frame(width: 4, height: 9)
                .shadow(color: braking ? .red : .clear, radius: 5)
                .offset(x: -56, y: side * 14)
            if indicating {
                ForEach([-1.0, 1.0], id: \.self) { end in
                    Circle().fill(Color(red: 1, green: 0.68, blue: 0.1)).frame(width: 7, height: 7).offset(x: end * 52, y: side * 21)
                }
            }
        }
    }

    private func roof(taken: Bool, seat: Int, _ livery: Livery) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(taken ? Color(red: 1.0, green: 0.95, blue: 0.80) : Color(red: 0.20, green: 0.25, blue: 0.32))
            .overlay {
                if taken {
                    // Shoulders and the top of a head
                    ZStack {
                        Capsule().fill(livery.color).stroke(livery.color.mix(with: .black, by: 0.35), lineWidth: 0.8).frame(width: 9, height: 23)
                        Circle().fill(PersonFigure.hair[(seat * 2 + colour) % PersonFigure.hair.count]).frame(width: 12, height: 12)
                    }
                    .transition(.scale.combined(with: .opacity))
                }
            }
    }
}

/// Someone in the queue, dressed head to toe in one colour, with its symbol
/// on their chest. Their hair and skin come from `id`, so they stay the same.
struct PersonFigure: View {
    let id: Int
    let colour: Int
    /// Mid-step: which foot's up, and how far, -1 to 1. Both are down at 0.
    var swing = 0.0

    static let size = CGSize(width: 26, height: 42)
    static let skin: [Color] = [
        Color(red: 0.99, green: 0.86, blue: 0.75), Color(red: 0.91, green: 0.72, blue: 0.55),
        Color(red: 0.72, green: 0.50, blue: 0.34), Color(red: 0.45, green: 0.29, blue: 0.19),
    ]
    static let hair: [Color] = [
        Color(red: 0.14, green: 0.10, blue: 0.09), Color(red: 0.42, green: 0.25, blue: 0.13),
        Color(red: 0.86, green: 0.68, blue: 0.36), Color(red: 0.66, green: 0.66, blue: 0.68), Color(red: 0.62, green: 0.27, blue: 0.12),
    ]

    var body: some View {
        let dark = Livery.of(colour).color.mix(with: .black, by: 0.28)
        ZStack(alignment: .top) {
            Ellipse().fill(.black.opacity(0.16)).frame(width: 22, height: 5).offset(y: 38)
            // Trousers
            HStack(spacing: 2) {
                Capsule().fill(dark).frame(width: 6, height: 15).offset(y: -4 * max(0, swing))
                Capsule().fill(dark).frame(width: 6, height: 15).offset(y: -4 * max(0, -swing))
            }
            .offset(y: 26)
            // Up on each step, and leaning over the foot that's down.
            PersonTop(id: id, colour: colour)
                .rotationEffect(.degrees(3 * swing), anchor: .bottom)
                .offset(y: -1.5 * abs(swing))
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
    }
}

/// From the coat up. On its own so that it isn't worked out again for every
/// frame of a walk.
private struct PersonTop: View {
    let id: Int
    let colour: Int

    var body: some View {
        let livery = Livery.of(colour)
        let mix = id &* 7 + 3
        let hatted = mix % 4 == 0
        let dark = livery.color.mix(with: .black, by: 0.28)
        ZStack(alignment: .top) {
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
            Circle().fill(hatted ? dark : PersonFigure.hair[mix % PersonFigure.hair.count]).frame(width: 15, height: 15)
            Circle().fill(PersonFigure.skin[(id / 2 &* 5 + id) % PersonFigure.skin.count]).frame(width: 12, height: 12).offset(y: 3)
            if hatted { Capsule().fill(dark).frame(width: 18, height: 3.5).offset(y: 3) }
        }
        .frame(width: PersonFigure.size.width, height: PersonFigure.size.height, alignment: .top)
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
