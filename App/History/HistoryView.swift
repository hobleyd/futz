import Charts
import SwiftUI

/// On a game's front page: its past results.
struct PastGamesRow: View {
    let game: PastGame

    var body: some View {
        let look = game.look
        NavigationLink(value: Route.history(game)) {
            HStack(spacing: 12) {
                Image(systemName: "chart.xyaxis.line").font(.title3).foregroundStyle(look.accent)
                Text("Past games").font(look.font(17)).foregroundStyle(look.ink)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(look.faint)
            }
            .contentShape(Rectangle())
            .historyCard(game)
        }
        .buttonStyle(.plain)
    }
}

/// On what a game shows when it's over: its past results, this one
/// highlighted. Not in a match, which doesn't count.
struct PastGamesLink: View {
    let game: PastGame
    @Environment(\.inMatch) private var inMatch

    var body: some View {
        if !inMatch {
            NavigationLink(value: Route.history(game)) {
                HStack(spacing: 8) {
                    Image(systemName: "chart.xyaxis.line").foregroundStyle(game.look.accent)
                    Text("Past games").font(game.look.font(16)).foregroundStyle(game.look.ink)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// How each go at a game went, on a graph, with the latest picked out.
struct HistoryView: View {
    let game: PastGame
    let service: HistoryService
    @State private var history: History?
    @State private var failed: String?
    /// The level and measure picked, if not the ones it opens on.
    @State private var levelID: String?
    @State private var measure: String?

    private var look: HistoryLook { game.look }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) { content }
                .padding()
                .comfortableWidth()
        }
        .historyScreen(game, title: "Past games")
        .task {
            do {
                history = try await service.results(game)
            } catch {
                failed = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let history {
            if let level = history.levels.first(where: { $0.id == levelID ?? history.latest }) ?? history.levels.first {
                results(history, level)
            } else {
                nothing
            }
        } else if let failed {
            Text(failed).font(.subheadline).foregroundStyle(look.faint)
        } else {
            ProgressView().padding()
        }
    }

    private var nothing: some View {
        VStack(spacing: 6) {
            Image(systemName: "chart.xyaxis.line").font(.largeTitle).foregroundStyle(look.faint)
            Text("Nothing here yet").font(look.font(18)).foregroundStyle(look.ink)
            Text("Finish a game and it goes on the graph.").font(.subheadline).foregroundStyle(look.faint)
        }
        .frame(maxWidth: .infinity)
        .historyPage(game)
    }

    @ViewBuilder
    private func results(_ history: History, _ level: History.Level) -> some View {
        if history.levels.count > 1 { levelMenu(history.levels, level) }
        if let graph = level.graphs.first(where: { $0.name == measure }) ?? level.graphs.first {
            if level.graphs.count > 1 { measures(level.graphs, graph) }
            // Afresh for each graph, on its latest.
            GraphCard(graph: graph, look: look)
                .historyPage(game)
                .id("\(level.id) \(graph.name)")
            AttemptList(graph: graph, look: look)
                .historyPage(game)
        }
    }

    private func levelMenu(_ levels: [History.Level], _ level: History.Level) -> some View {
        Menu {
            Picker("Level", selection: Binding(get: { level.id }, set: { levelID = $0 })) {
                ForEach(levels) { Text($0.name).tag($0.id) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(level.name).font(look.font(20)).foregroundStyle(look.ink)
                Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(look.accent)
            }
            .padding(8)
            .contentShape(Rectangle())
        }
    }

    private func measures(_ graphs: [History.Graph], _ graph: History.Graph) -> some View {
        Picker("Measure", selection: Binding(get: { graph.name }, set: { measure = $0 })) {
            ForEach(graphs, id: \.name) { Text($0.name).tag($0.name) }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 260)
    }
}

/// The graph, what its marks are, and the result picked on it.
private struct GraphCard: View {
    let graph: History.Graph
    let look: HistoryLook
    /// The number of the result picked, if it isn't the latest.
    @State private var picked: Int?

    private var latest: History.Attempt? { graph.results.last }
    private var shown: History.Attempt? { graph.results.first { $0.number == picked } ?? latest }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            figures
            VStack(spacing: 4) {
                chart.frame(height: 200)
                ends
            }
            if let shown {
                VStack(alignment: .leading, spacing: 2) {
                    Text(shown == latest ? "Latest: \(shown.text)" : "Game \(shown.number): \(shown.text)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(look.ink)
                    Text(shown.date).font(.footnote).foregroundStyle(look.faint)
                }
                .accessibilityElement(children: .combine)
            }
            Text(note).font(.footnote).foregroundStyle(look.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The figures, which say what the marks on the graph are, too

    private var figures: some View {
        HStack(alignment: .top) {
            figure("Latest", latest?.text ?? "") { Circle().fill(look.accent).frame(width: 10, height: 10) }
            figure("Best", graph.best.text) {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 5))
                    path.addLine(to: CGPoint(x: 14, y: 5))
                }
                .stroke(look.ink.opacity(0.7), style: Self.dashes)
                .frame(width: 14, height: 10)
            }
            figure("Played", "\(graph.count)") { EmptyView() }
        }
    }

    private func figure(_ name: String, _ value: String, @ViewBuilder key: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                key()
                Text(name).font(.caption.weight(.semibold)).foregroundStyle(look.faint)
            }
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(look.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var note: String {
        var parts: [String] = []
        if graph.count > graph.results.count { parts.append("The last \(graph.results.count) of \(graph.count) games.") }
        parts.append(graph.lowerIsBetter ? "Lower is better." : "Higher is better.")
        if graph.results.count > 1 { parts.append("Touch and drag along the graph to see each one.") }
        return parts.joined(separator: " ")
    }

    // MARK: The graph

    private static let dashes = StrokeStyle(lineWidth: 1.5, dash: [4, 3])

    private var chart: some View {
        Chart {
            bestLine
            line
            dots
            pick
            end
        }
        .chartXScale(domain: across)
        .chartYScale(domain: up)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: graph.marks.map(\.value)) { mark in
                AxisGridLine().foregroundStyle(look.faint.opacity(0.25))
                AxisValueLabel {
                    Text(label(mark.index)).font(.caption2.monospacedDigit()).foregroundStyle(look.faint)
                }
            }
        }
        .chartLegend(.hidden)
        .chartXSelection(value: selection)
    }

    private func label(_ index: Int) -> String {
        graph.marks.indices.contains(index) ? graph.marks[index].text : ""
    }

    /// Half a game's space at each end.
    private var across: ClosedRange<Double> {
        let first = Double(graph.results.first?.number ?? 0)
        let last = Double(graph.results.last?.number ?? 0)
        return (first - 0.5)...(last + 0.5)
    }

    private var up: ClosedRange<Double> {
        let low = graph.marks.first?.value ?? 0
        let high = graph.marks.last?.value ?? 1
        return low...max(low, high)
    }

    /// Stays on the last one touched once the finger's lifted.
    private var selection: Binding<Double?> {
        Binding(get: { picked.map(Double.init) }, set: { x in
            if let x { picked = graph.nearest(x)?.number }
        })
    }

    private func dot(_ attempt: History.Attempt) -> PointMark {
        PointMark(x: .value("Game", Double(attempt.number)), y: .value(graph.name, attempt.value))
    }

    private var bestLine: some ChartContent {
        RuleMark(y: .value("Best", graph.best.value))
            .lineStyle(Self.dashes)
            .foregroundStyle(look.ink.opacity(0.7))
    }

    private var line: some ChartContent {
        ForEach(graph.results) { attempt in
            LineMark(x: .value("Game", Double(attempt.number)), y: .value(graph.name, attempt.value))
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .foregroundStyle(look.faint.opacity(0.7))
        }
    }

    /// Smaller when there are more, so each can still be seen.
    private var dots: some ChartContent {
        ForEach(graph.results.dropLast()) { attempt in
            dot(attempt)
                .symbolSize(graph.results.count <= 25 ? 50 : 20)
                .foregroundStyle(look.faint)
        }
    }

    @ChartContentBuilder
    private var pick: some ChartContent {
        if let shown, shown != latest {
            RuleMark(x: .value("Game", Double(shown.number)))
                .lineStyle(StrokeStyle(lineWidth: 1))
                .foregroundStyle(look.ink.opacity(0.4))
            dot(shown)
                .symbolSize(110)
                .foregroundStyle(look.ink)
        }
    }

    @ChartContentBuilder
    private var end: some ChartContent {
        if let latest {
            dot(latest).symbol {
                ZStack {
                    Circle().fill(look.accent.opacity(0.25)).frame(width: 26, height: 26)
                    Circle().fill(look.ground).frame(width: 18, height: 18)
                    Circle().fill(look.accent).frame(width: 14, height: 14)
                }
            }
        }
    }

    /// The numbers of the first game shown and the last, under them.
    private var ends: some View {
        HStack {
            if graph.results.count > 1, let first = graph.results.first { Text("Game \(first.number)") }
            Spacer()
            if let latest { Text("Game \(latest.number)") }
            if graph.results.count == 1 { Spacer() }
        }
        .font(.caption2.monospacedDigit())
        .foregroundStyle(look.faint)
        .padding(.leading, 24)
        .accessibilityHidden(true)
    }
}

/// The same in words, latest first.
private struct AttemptList: View {
    let graph: History.Graph
    let look: HistoryLook

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(graph.results.reversed()) { attempt in
                row(attempt, isLatest: attempt == graph.results.last)
            }
        }
    }

    private func row(_ attempt: History.Attempt, isLatest: Bool) -> some View {
        VStack(spacing: 0) {
            if !isLatest { Rectangle().fill(look.faint.opacity(0.2)).frame(height: 1) }
            HStack(spacing: 8) {
                Circle().fill(isLatest ? look.accent : .clear).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 1) {
                    Text(isLatest ? "Game \(attempt.number), the latest" : "Game \(attempt.number)")
                        .font(.subheadline.weight(isLatest ? .bold : .regular))
                        .foregroundStyle(look.ink)
                    Text(attempt.date).font(.caption).foregroundStyle(look.faint)
                }
                Spacer(minLength: 0)
                if attempt.value == graph.best.value {
                    Image(systemName: "star.fill").font(.caption).foregroundStyle(look.ink).accessibilityLabel("Best")
                }
                Text(attempt.text)
                    .font(.subheadline.weight(isLatest ? .bold : .semibold).monospacedDigit())
                    .foregroundStyle(look.ink)
            }
            .padding(.vertical, 9)
        }
        .accessibilityElement(children: .combine)
    }
}
