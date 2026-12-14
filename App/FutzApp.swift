import SwiftUI

@main
struct FutzApp: App {
    @State private var navigator = Navigator()
    @State private var sudoku = SudokuStore(service: EngineSudokuService.shared)

    var body: some Scene {
        WindowGroup {
            HomeView(navigator: navigator, sudoku: sudoku)
        }
    }
}
