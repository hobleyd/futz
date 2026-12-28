package au.com.sharpblue.futz.games.sudoku

import au.com.sharpblue.futz.core.EngineCalling
import au.com.sharpblue.futz.core.ask
import au.com.sharpblue.futz.core.tell

/** Everything Sudoku asks of the engine, typed, so the store can be tested against a fake. */
interface SudokuService {
    suspend fun catalog(): SudokuCatalog
    suspend fun current(): SudokuGame?
    suspend fun example(rule: String): RuleExample
    /** With a `seed` (a match), the same seed deals the same puzzle on any phone. */
    suspend fun newGame(rule: String, seed: ULong? = null): SudokuGame
    suspend fun grade(puzzle: String): SudokuGrade
    suspend fun enter(puzzle: String): SudokuGame
    suspend fun move(move: SudokuMove, elapsed: Double): SudokuGame
    suspend fun hint(elapsed: Double): SudokuHintResult
    suspend fun abandon()
}

/** `SudokuService` over the Rust engine (`sudoku.*` in core/src/api/sudoku.rs). */
class EngineSudokuService(private val engine: EngineCalling) : SudokuService {
    override suspend fun catalog(): SudokuCatalog = engine.ask("sudoku.catalog")
    override suspend fun current(): SudokuGame? = engine.ask("sudoku.current")
    override suspend fun example(rule: String): RuleExample = engine.ask("sudoku.example", "technique" to rule)
    override suspend fun newGame(rule: String, seed: ULong?): SudokuGame = engine.ask("sudoku.new", "technique" to rule, "seed" to seed)
    override suspend fun grade(puzzle: String): SudokuGrade = engine.ask("sudoku.grade", "puzzle" to puzzle)
    override suspend fun enter(puzzle: String): SudokuGame = engine.ask("sudoku.enter", "puzzle" to puzzle)
    override suspend fun hint(elapsed: Double): SudokuHintResult = engine.ask("sudoku.hint", "elapsed" to elapsed)
    override suspend fun abandon() = engine.tell("sudoku.abandon")

    override suspend fun move(move: SudokuMove, elapsed: Double): SudokuGame {
        val time = "elapsed" to elapsed
        return when (move) {
            is SudokuMove.Place -> engine.ask("sudoku.place", "cell" to move.cell, "digit" to move.digit, time)
            is SudokuMove.Note -> engine.ask("sudoku.note", "cell" to move.cell, "digit" to move.digit, time)
            is SudokuMove.Erase -> engine.ask("sudoku.erase", "cell" to move.cell, time)
            SudokuMove.Undo -> engine.ask("sudoku.undo", time)
            SudokuMove.Restart -> engine.ask("sudoku.restart", time)
            SudokuMove.AutoNotes -> engine.ask("sudoku.auto_notes", time)
            SudokuMove.SaveTime -> engine.ask("sudoku.save_time", time)
        }
    }
}
