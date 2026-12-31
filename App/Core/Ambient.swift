import SwiftUI

/// Moves a background along: embers, stars, bubbles. It's on all the time
/// you're playing, so it draws only as often as it has to, or the phone gets
/// hot. It holds still off the screen, with Reduce Motion or Low Power Mode
/// on, and while the phone's hot anyway.
struct Ambient<Content: View>: View {
    /// Times drawn a second.
    let rate: Double
    /// Given the time, in seconds.
    @ViewBuilder let content: (Double) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var onScreen = true
    @State private var resting = Self.shouldRest
    /// When it last held still, to stay there.
    @State private var stopped = Date.now.timeIntervalSinceReferenceDate

    private static var shouldRest: Bool {
        let info = ProcessInfo.processInfo
        return info.isLowPowerModeEnabled || info.thermalState == .serious || info.thermalState == .critical
    }

    var body: some View {
        Group {
            if reduceMotion {
                content(0)
            } else if resting || !onScreen {
                content(stopped)
            } else {
                TimelineView(AmbientSchedule(rate: rate)) { context in
                    content(context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .onAppear { onScreen = true }
        .onDisappear { stop { onScreen = false } }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in check() }
        .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification).receive(on: RunLoop.main)) { _ in check() }
    }

    private func check() {
        let rest = Self.shouldRest
        if rest != resting { stop { resting = rest } }
    }

    private func stop(_ change: () -> Void) {
        stopped = Date.now.timeIntervalSinceReferenceDate
        change()
    }
}

/// So many times a second, and at the same moments for everything with the
/// same rate: a rack of flasks bubbling is drawn all at once, not each in turn.
struct AmbientSchedule: TimelineSchedule {
    let rate: Double

    func entries(from start: Date, mode: Mode) -> UnfoldFirstSequence<Date> {
        let step = 1 / rate
        let first = (start.timeIntervalSinceReferenceDate / step).rounded(.down) * step
        return sequence(first: Date(timeIntervalSinceReferenceDate: first)) { $0.addingTimeInterval(step) }
    }
}
