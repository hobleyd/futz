import SwiftUI

/// How much space a screen has, whatever it's on: an iPhone, or an iPad
/// either way up or sharing its screen.
struct Room: Equatable {
    let size: CGSize

    /// Space to make things bigger than on a phone.
    var roomy: Bool { min(size.width, size.height) >= 560 }
    /// Wider than it's tall, with space for the controls beside the board.
    var wide: Bool { size.width >= 760 && size.width > size.height * 1.05 }

    /// Side by side if it's wide, else one above the other. The same views
    /// either way, so turning the iPad doesn't lose their state.
    func layout(spacing: CGFloat) -> AnyLayout {
        wide ? AnyLayout(HStackLayout(spacing: spacing)) : AnyLayout(VStackLayout(spacing: spacing))
    }
}

/// Gives a game's screen the `Room` it has.
struct RoomReader<Content: View>: View {
    @ViewBuilder let content: (Room) -> Content

    var body: some View {
        GeometryReader { geo in
            content(Room(size: geo.size))
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

extension View {
    /// No wider than reads (or taps) comfortably, in the middle of the screen.
    /// A phone's narrower than any of these, so nothing changes there.
    func comfortableWidth(_ width: CGFloat = 680) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }
}
