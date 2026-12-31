import SwiftUI

/// A test tube of reagents: glass with a rim, the layers (bottom first) with
/// each one's symbol, and, once it's full of one reagent, a cork and bubbles.
struct FlaskView: View {
    let layers: [Int]
    let capacity: Int
    let complete: Bool
    /// Picked up: it glows.
    var selected = false
    /// The hint's flask to pour from.
    var hinted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let rim = w * 0.16
            let glass = max(2, w * 0.07)
            let inner = w - glass * 2
            let layerHeight = (h - rim - w * 0.32 - glass) / CGFloat(capacity)

            ZStack(alignment: .top) {
                // The glass, behind the liquid.
                FlaskBody()
                    .fill(LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.03), .white.opacity(0.08)],
                                         startPoint: .leading, endPoint: .trailing))
                    .padding(.top, rim * 0.5)

                liquid(layerHeight: layerHeight, width: inner)
                    .frame(width: inner, height: h - rim * 0.5 - glass, alignment: .bottom)
                    .clipShape(FlaskBody())
                    .padding(.top, rim * 0.5)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, glass)

                // A streak of light down the glass.
                Capsule()
                    .fill(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                    .frame(width: max(1.5, w * 0.07), height: h * 0.62)
                    .offset(x: -w * 0.24, y: rim + h * 0.04)

                FlaskBody()
                    .stroke(outline, lineWidth: selected || hinted ? 2.2 : 1.4)
                    .padding(.top, rim * 0.5)

                // The rim.
                Capsule()
                    .fill(.white.opacity(0.22))
                    .overlay(Capsule().stroke(outline, lineWidth: 1.2))
                    .frame(width: w + 4, height: rim)

                if complete {
                    Cork(width: w * 0.74, height: rim * 2.4)
                        .offset(y: -rim * 1.1)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .shadow(color: glow, radius: selected || complete || hinted ? 12 : 0)
            // Over the glow, not in it: a glow is slow to draw, and would be drawn
            // again each time a bubble moved.
            .overlay(alignment: .top) {
                if complete && !reduceMotion, let top = layers.last {
                    Bubbles(color: Reagent.of(top).color)
                        .frame(width: inner, height: layerHeight * CGFloat(capacity))
                        .clipShape(FlaskBody())
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, glass)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private var outline: Color {
        if selected { return .labGlow }
        if hinted { return .yellow }
        return .white.opacity(0.55)
    }

    private var glow: Color {
        if selected { return Color.labGlow.opacity(0.7) }
        if hinted { return Color.yellow.opacity(0.6) }
        if complete, let top = layers.last { return Reagent.of(top).color.opacity(0.55) }
        return .clear
    }

    private func liquid(layerHeight: CGFloat, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(layers.enumerated()).reversed(), id: \.offset) { i, reagent in
                LayerView(reagent: Reagent.of(reagent), isTop: i == layers.count - 1, width: width, height: layerHeight,
                          joinsBelow: i > 0 && layers[i - 1] == reagent)
                    .transition(.modifier(active: Fill(amount: 0), identity: Fill(amount: 1)))
            }
        }
        // Light through a round tube: dark at the edges.
        .overlay {
            LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0),
                                   .init(color: .clear, location: 0.3),
                                   .init(color: .white.opacity(0.18), location: 0.42),
                                   .init(color: .clear, location: 0.6),
                                   .init(color: .black.opacity(0.4), location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .allowsHitTesting(false)
        }
    }
}

/// A layer filling from the bottom (or draining back down).
private struct Fill: ViewModifier {
    let amount: CGFloat
    func body(content: Content) -> some View {
        content.scaleEffect(x: 1, y: max(amount, 0.001), anchor: .bottom).opacity(amount < 0.05 ? 0 : 1)
    }
}

private struct LayerView: View {
    let reagent: Reagent
    let isTop: Bool
    let width: CGFloat
    let height: CGFloat
    /// The layer below is the same reagent: no line between them.
    let joinsBelow: Bool

    var body: some View {
        Rectangle()
            .fill(reagent.color)
            .overlay(alignment: .top) {
                if isTop {
                    // The meniscus.
                    Rectangle().fill(.white.opacity(0.4)).frame(height: 1.5)
                }
            }
            .overlay(alignment: .bottom) {
                if !joinsBelow {
                    Rectangle().fill(.black.opacity(0.25)).frame(height: 0.75)
                }
            }
            .overlay {
                Image(systemName: reagent.symbol)
                    .font(.system(size: min(width * 0.42, height * 0.42), weight: .bold))
                    .foregroundStyle(reagent.ink)
            }
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

/// A tube's outline: straight sides and a round bottom.
struct FlaskBody: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width / 2, rect.height / 2)
        return UnevenRoundedRectangle(topLeadingRadius: 1.5, bottomLeadingRadius: r, bottomTrailingRadius: r,
                                      topTrailingRadius: 1.5, style: .continuous)
            .path(in: rect)
    }
}

private struct Cork: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 4)
            .fill(LinearGradient(colors: [Color(red: 0.78, green: 0.55, blue: 0.32), Color(red: 0.55, green: 0.35, blue: 0.18)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay {
                // Cork's speckle.
                HStack(spacing: width * 0.18) {
                    ForEach(0..<3, id: \.self) { _ in Circle().fill(.black.opacity(0.18)).frame(width: 2, height: 2) }
                }
            }
            .frame(width: width, height: height)
            .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
    }
}

/// Bubbles rising through a finished flask.
private struct Bubbles: View {
    let color: Color

    var body: some View {
        Ambient(rate: 15) { t in
            Canvas { context, size in
                for k in 0..<7 {
                    let seed = Double(k) * 0.618
                    let phase = (t * (0.22 + seed.truncatingRemainder(dividingBy: 0.15)) + seed).truncatingRemainder(dividingBy: 1)
                    let x = size.width * (0.5 + 0.3 * sin(t * 1.7 + Double(k) * 2.1))
                    let y = size.height * (1 - phase)
                    let r = 1.2 + 1.6 * (seed * 7).truncatingRemainder(dividingBy: 1)
                    context.opacity = (1 - phase) * 0.8
                    context.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                                   with: .color(.white.opacity(0.85)), lineWidth: 0.8)
                }
            }
        }
    }
}
