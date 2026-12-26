import SwiftUI

@main
struct FutzApp: App {
    @State private var navigator = Navigator()
    @State private var sudoku = SudokuStore(service: EngineSudokuService.shared)
    @State private var anagram = AnagramStore(service: EngineAnagramService.shared)
    @State private var lab = LabStore(service: EngineLabService.shared)
    @State private var blocks = BlocksStore(service: EngineBlocksService.shared)
    @State private var hexes = HexesStore(service: EngineHexesService.shared)
    @State private var bus = BusStore(service: EngineBusService.shared)
    @State private var arrows = ArrowsStore(service: EngineArrowsService.shared)
    @State private var match = MatchCoordinator(engine: MatchCoordinator.matchEngine())

    var body: some Scene {
        WindowGroup {
            HomeView(navigator: navigator, sudoku: sudoku, anagram: anagram, lab: lab, blocks: blocks, hexes: hexes, bus: bus, arrows: arrows, match: match)
        }
    }
}
