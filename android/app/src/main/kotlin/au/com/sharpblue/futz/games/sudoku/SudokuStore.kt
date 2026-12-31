package au.com.sharpblue.futz.games.sudoku

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.GameStore
import au.com.sharpblue.futz.core.now

/**
 * Sudoku's screens' state and logic: the catalog of rules, the game in play,
 * what's selected, notes mode, the clock and the current hint. The rules of
 * the game live in the engine; this only asks it and shows what it says.
 */
class SudokuStore(val service: SudokuService, private val clock: () -> Double = ::now) : GameStore() {
    var catalog by mutableStateOf<SudokuCatalog?>(null)
        private set
    var game by mutableStateOf<SudokuGame?>(null)
        private set
    var selected by mutableStateOf<Int?>(null)
    /** Digits go in as pencil marks rather than answers. */
    var notesMode by mutableStateOf(false)
    /** The last note that clashed with a digit its cell sees, to blow up. */
    var blast by mutableStateOf<NoteBlast?>(null)
        private set
    var hint by mutableStateOf<SudokuHint?>(null)
        private set
    /** How much of `hint` is showing: 1 the rule, 2 where, 3 which digits. */
    var hintLevel by mutableIntStateOf(0)
        private set

    /** Seconds played before `runningSince`. */
    private var clockBase = 0.0
    private var runningSince: Double? = null

    // MARK: Loading

    suspend fun load() {
        trying {
            catalog = service.catalog()
            val current = service.current()
            if (game?.id != current?.id) deal(current, running = false)
        }
    }

    /** The puzzle in progress, if there is one that isn't solved. */
    val inProgress: SudokuGame? get() = game?.takeIf { !it.solved }

    /** Deals a puzzle needing `rule` (from `seed`, in a match). False (with `error` set) if it couldn't. */
    suspend fun start(rule: String, seed: ULong? = null) = replaceGame { service.newGame(rule, seed) }

    /** Starts playing a typed-in puzzle. */
    suspend fun enter(puzzle: String) = replaceGame { service.enter(puzzle) }

    private suspend fun replaceGame(make: suspend () -> SudokuGame): Boolean = whileBusy {
        deal(make(), running = true)
        true
    } ?: false

    suspend fun abandon() {
        trying {
            service.abandon()
            deal(null, running = false)
            catalog = service.catalog()
        }
    }

    private fun deal(new: SudokuGame?, running: Boolean) {
        game = new
        selected = null
        notesMode = false
        blast = null
        clearHint()
        clockBase = new?.elapsed ?: 0.0
        runningSince = if (running && new?.solved == false) clock() else null
    }

    // MARK: Clock

    fun elapsed(): Double = clockBase + (runningSince?.let { clock() - it } ?: 0.0)

    /** Starts the clock when the game comes on screen. */
    fun resumeClock() {
        if (inProgress != null && runningSince == null) runningSince = clock()
    }

    /** Stops the clock (the game left the screen) and saves the time. */
    suspend fun pauseClock() {
        if (runningSince == null) return
        clockBase = elapsed()
        runningSince = null
        runCatching { service.move(SudokuMove.SaveTime, clockBase) }
    }

    // MARK: Play

    fun select(cell: Int) {
        selected = if (selected == cell) null else cell
    }

    /** The selected cell, if it's the player's to fill. */
    private val open: Int? get() = selected?.takeIf { game?.cells?.get(it)?.given == false }

    /** A digit from the pad: into the selected cell, as an answer or a note. */
    suspend fun digit(d: Int) {
        val cell = open ?: return
        apply(if (notesMode) SudokuMove.Note(cell, d) else SudokuMove.Place(cell, d))
    }

    suspend fun erase() {
        apply(SudokuMove.Erase(open ?: return))
    }
    suspend fun undo() = apply(SudokuMove.Undo)
    suspend fun restart() = apply(SudokuMove.Restart)
    suspend fun autoNotes() = apply(SudokuMove.AutoNotes)

    suspend fun apply(move: SudokuMove) {
        val before = inProgress ?: return
        trying {
            val next = service.move(move, elapsed())
            game = next
            clearHint()
            // The engine won't take a note that clashes.
            if (move is SudokuMove.Note && before.cells[move.cell].value == 0 &&
                move.digit !in before.cells[move.cell].notes && move.digit !in next.cells[move.cell].notes) blast = NoteBlast(move.cell, move.digit)
            if (next.solved) {
                clockBase = next.elapsed
                runningSince = null
                selected = null
                catalog = runCatching { service.catalog() }.getOrNull()
            }
        }
    }

    // MARK: Hints

    /**
     * The hint button: a new hint, or if one is showing, a little more of it.
     * Once it's all showing, nothing: until a move, a new one would say the
     * same and count as another hint.
     */
    suspend fun askHint() {
        if (hint != null) return revealMore()
        if (inProgress == null) return
        trying {
            val result = service.hint(elapsed())
            game = result.game
            hint = result.hint
            hintLevel = 1
        }
    }

    fun revealMore() {
        if (hintLevel < (hint?.levels ?: 0)) hintLevel += 1
    }

    fun clearHint() {
        hint = null
        hintLevel = 0
    }

    /** Cells the hint points at, once it's been asked where. */
    val hintCells: Set<Int> get() = if (hintLevel >= 2) hint?.cells.orEmpty().toSet() else emptySet()

    /** The digit in the selected cell, which the board highlights everywhere. */
    val focusDigit: Int? get() = selected?.let { game?.cells?.get(it)?.value }?.takeIf { it != 0 }
}
