package au.com.sharpblue.futz

import au.com.sharpblue.futz.core.EngineError
import au.com.sharpblue.futz.games.anagram.*
import au.com.sharpblue.futz.games.arrows.*
import au.com.sharpblue.futz.games.bus.*
import au.com.sharpblue.futz.games.hexes.*
import au.com.sharpblue.futz.games.lab.*
import au.com.sharpblue.futz.games.sudoku.*

// Stand-ins for the engine: each records what it's asked, and answers from a
// script or by the real rule over something tiny.

/** Answers guesses from a script. */
class FakeAnagramService(var game: AnagramGame = sample()) : AnagramService {
    val guesses = mutableListOf<String>()
    /** The grid limits each new puzzle, and each next one, was asked for. */
    val limits = mutableListOf<GridLimits>()
    val nexts = mutableListOf<GridLimits>()
    /** The cells asked to show a letter of. */
    val shownCells = mutableListOf<Pair<Int, Int>>()
    /** The words the other player was said to find, and whether this phone won ties. */
    val opponentFinds = mutableListOf<Pair<String, Boolean>>()

    private fun AnagramGame.mine() = words.filter { it.found }.mapNotNull { it.word }
    private fun AnagramGame.theirs() = words.filter { it.taken }.mapNotNull { it.word }
    private fun AnagramGame.with(found: List<String>, revealed: Boolean) = sample(id, found, revealed, carried, puzzle, theirs(), versus)

    override suspend fun catalog() = AnagramCatalog(listOf(AnagramCatalog.Length(5, 0, 0)), true, 10, 3, 15)
    override suspend fun current() = game
    override suspend fun newGame(length: Int, grid: GridLimits, seed: ULong?) = game.also { limits += grid }
    override suspend fun enter(letters: String, grid: GridLimits): AnagramGame {
        limits += grid
        if (letters.length < 3) throw EngineError(null, "Type at least 3 letters.")
        return game
    }

    override suspend fun guess(word: String): AnagramGuessResult {
        guesses += word
        if (word !in WORDS) return AnagramGuessResult(AnagramGuess.NotAWord, game)
        game = game.with(game.mine() + word, game.revealed)
        return AnagramGuessResult(AnagramGuess.Found, game)
    }

    override suspend fun showLetter(row: Int, col: Int) = game.also { shownCells += row to col }
    override suspend fun next(grid: GridLimits): AnagramGame {
        nexts += grid
        game = sample("a${game.puzzle + 1}", carried = game.score, puzzle = game.puzzle + 1)
        return game
    }

    override suspend fun giveUp(): AnagramGame {
        game = game.with(game.mine(), true)
        return game
    }

    override suspend fun opponentFound(word: String, winsTies: Boolean): AnagramGame {
        opponentFinds += word to winsTies
        val mine = game.mine()
        if (word !in mine || !winsTies) game = sample(game.id, mine - word, taken = game.theirs() + word, versus = true)
        return game
    }

    override suspend fun abandon() = Unit
    override suspend fun define(word: String) = WordDefinition(word, listOf(WordDefinition.Sense("a meaning", emptyList())), emptyList())

    companion object {
        private val WORDS = listOf("ate", "eat", "tea")
        /** The crossword: EAT across, ATE down through its A, TEA left over. */
        val GRID = listOf("eat", "ate")

        /** `taken`: in a match (`versus`), the words the other player found. */
        fun sample(
            id: String = "a1", found: List<String> = emptyList(), revealed: Boolean = false, carried: Int = 0, puzzle: Int = 1,
            taken: List<String> = emptyList(), versus: Boolean = false,
        ): AnagramGame {
            val claimed = found + taken
            val completed = !revealed && claimed.containsAll(GRID)
            val finished = revealed || completed
            fun shown(w: String) = w.takeIf { w in claimed || finished }
            fun points(w: String) = if (w in GRID) 3 else 6
            val words = WORDS.map { AnagramGame.Word(3, shown(it), it in found, it in GRID, points(it), it in taken) }
            fun entry(w: String, col: Int, across: Boolean) = AnagramGame.Entry(0, col, across, 3, shown(w), w in found, w in taken)
            val entries = listOf(entry("eat", 0, true), entry("ate", 1, false))
            // The squares: EAT's three, and ATE's two below its A.
            val blanks = 5 - entries.filter { it.found || it.taken }.flatMap { it.cells }.toSet().size
            return AnagramGame(id, "tae", "dealt", if (finished) "eat" else null, words, found.size, WORDS.size, AnagramGame.Grid(3, 3, entries, emptyList()),
                GRID.count { it in claimed }, GRID.size, carried + words.filter { it.found }.sumOf { it.points } - if (revealed && !versus) blanks else 0,
                carried, puzzle, blanks, finished, completed, revealed, versus, taken.sumOf(::points))
        }
    }
}

/** Two arrows: 0 points right into 1, whose tail's round the edge on the next side, and which is free to go. */
class FakeArrowsService : ArrowsService {
    private var left = ARROWS
    private var misses = 0
    val taps = mutableListOf<Int>()
    var elapsed = 0.0
        private set

    private fun view() = ArrowsGame("cube1", LEVEL, left, 2, misses, left.isEmpty(), elapsed)

    override suspend fun catalog() = ArrowsCatalog(listOf(ArrowsCatalog.Entry(LEVEL, if (left.isEmpty()) 1 else 0, 0)), left.isNotEmpty())
    override suspend fun current() = if (left.isEmpty()) null else view()
    override suspend fun newGame(level: String) = if (level == "nope") throw EngineError(null, "no level called nope") else restart()
    override suspend fun saveTime(elapsed: Double): ArrowsGame {
        this.elapsed = elapsed
        return view()
    }

    override suspend fun tap(arrow: Int, elapsed: Double): ArrowsTapResult {
        this.elapsed = elapsed
        taps += arrow
        val hit = if (arrow == 0 && left.any { it.id == 1 }) 1 else null
        if (hit == null) left = left.filter { it.id != arrow } else misses += 1
        return ArrowsTapResult(ArrowSlide(arrow, if (hit == null) 2 else 1, hit), view())
    }

    override suspend fun restart(): ArrowsGame {
        left = ARROWS
        misses = 0
        elapsed = 0.0
        return view()
    }

    companion object {
        val LEVEL = ArrowsLevel("doodler", "Doodler", "", 4)
        val ARROWS = listOf(
            CubeArrow(0, listOf(listOf(0, 1, 1), listOf(0, 1, 0)), listOf(0, 1), 0),
            CubeArrow(1, listOf(listOf(0, 1, 3), listOf(0, 2, 3), listOf(1, 2, 0)), listOf(-1, 0), 1),
        )
    }
}

/** Answers each send with the next of the results it was given, and refuses once they run out. */
class FakeBusService(results: List<BusSendResult> = emptyList(), private val lanes: Int = 1) : BusService {
    private val results = ArrayDeque(results)
    val sent = mutableListOf<Int>()
    val started = mutableListOf<String>()
    var fail = false

    override suspend fun catalog() = BusCatalog(listOf(BusCatalog.Entry(LEARNER, 1, 1)), true)
    override suspend fun current() = game(lanes = List(lanes) { listOf(BusVehicle(it, 0, 0)) })
    override suspend fun newGame(start: String): BusGame {
        if (fail) throw EngineError(null, "no buses today")
        started += start
        return game("bus2")
    }

    override suspend fun send(bus: Int): BusSendResult {
        sent += bus
        return results.removeFirstOrNull() ?: BusSendResult(emptyList(), false, game())
    }

    var undone = 0
    /** Back to the game in progress, as it was loaded. */
    override suspend fun undo(): BusGame {
        undone += 1
        return current()
    }

    companion object {
        private val LEARNER = BusStart("learner", "Learner Driver", "", 1, 1, 1)

        /** One red bus in the depot, and four people in red, two in each queue. */
        fun game(id: String = "bus1", level: Int = 1, canUndo: Boolean = false, over: Boolean = false, lanes: List<List<BusVehicle>> = listOf(listOf(BusVehicle(0, 0, 0)))) =
            BusGame(id, LEARNER, level, 4, listOf(BusQueue(listOf(0, 0), 0), BusQueue(listOf(0, 0), 0)), lanes, listOf(null, null, null), (level - 1) * 4, canUndo, over)

        /** That bus sent, filled and gone. */
        val STEPS = listOf(BusStep(BusStep.Kind.Sent, 0, 0)) + listOf(0, 1, 0, 1).map { BusStep(BusStep.Kind.Boarded, 0, 0, it) } + BusStep(BusStep.Kind.Left, 0, 0)
    }
}

/**
 * A tiny board (a centre and its six neighbours) that moves by the real rule
 * (but makes no chain of merges afterwards). Empty centre; five a's on 1, b
 * then five a's on 2 (ten a's touch the centre once a run moves there), a
 * lone b on 3.
 */
class FakeHexesService : HexesService {
    private val start = listOf(listOf(), listOf(0, 0, 0, 0, 0), listOf(1, 0, 0, 0, 0, 0), listOf(1), listOf(), listOf(), listOf())
    private var stacks: List<List<Int>> = start
    private val history = ArrayDeque<List<List<Int>>>()
    /** Undos and the moves undone. */
    private var extraMoves = 0
    private var finished = false
    val moves = mutableListOf<Pair<Int, Int>>()

    private fun view(): HexesGame {
        val (left, total) = stacks.sumOf { it.size } to start.sumOf { it.size }
        val cleared = left == 0
        return HexesGame("hex1", HexesLevel("novice", "Novice", "", 2, 1, 3), CELLS, stacks, 10, total - left, total, history.size + extraMoves,
            !cleared && !finished && history.isNotEmpty(), cleared, cleared || finished, !cleared && !finished && stacks.all { it.isNotEmpty() })
    }

    override suspend fun catalog() = HexesCatalog(listOf(HexesCatalog.Entry(view().level, 0, cleared = 0)), true)
    override suspend fun current() = view()
    override suspend fun newGame(level: String, seed: ULong?) = if (level == "nope") throw EngineError(null, "no level called nope") else view()

    override suspend fun move(from: Int, to: Int): HexesMoveResult {
        moves += from to to
        val before = view()
        val (colour, run) = before.top(from) ?: return HexesMoveResult(game = before)
        if (from == to || stacks[to].isNotEmpty()) return HexesMoveResult(game = before)
        history += stacks
        val now = stacks.toMutableList()
        fun take(cell: Int, n: Int) {
            now[to] = now[to] + now[cell].takeLast(n)
            now[cell] = now[cell].dropLast(n)
        }
        take(from, run)
        val gathered = before.neighbours(to).filter { now[it].lastOrNull() == colour }.map { HexesGather(it, HexesGame.run(now[it])) }
        gathered.forEach { take(it.from, it.count) }
        val cleared = if (now[to].size >= 10) now[to].size else 0
        if (cleared > 0) now[to] = emptyList()
        stacks = now
        return HexesMoveResult(HexesMove(from, to, colour, run, gathered, cleared, emptyList()), view())
    }

    override suspend fun undo(): HexesGame {
        history.removeLastOrNull()?.let {
            stacks = it
            extraMoves += 2
        }
        return view()
    }

    override suspend fun restart(): HexesGame {
        stacks = start
        history.clear()
        extraMoves = 0
        return view()
    }

    override suspend fun finish(): HexesGame {
        finished = true
        return view()
    }

    override suspend fun abandon() = Unit

    private companion object {
        /** Cell 0 is the centre; 1–6 go round it, each touching the centre and the cells either side. */
        val CELLS = listOf(listOf(0, 0), listOf(1, 0), listOf(1, -1), listOf(0, -1), listOf(-1, 0), listOf(-1, 1), listOf(0, 1))
    }
}

/** A tiny rack that pours by the real rule: flask 0 is a b a b (bottom first), flask 1 b a b a, two spares. */
class FakeLabService : LabService {
    private val start = listOf(listOf(0, 1, 0, 1), listOf(1, 0, 1, 0), listOf(), listOf())
    private var flasks: List<List<Int>> = start
    private val history = ArrayDeque<List<List<Int>>>()
    private var hints = 0
    /** Hints, undos and the pours undone. */
    private var extraMoves = 0
    val pours = mutableListOf<Pair<Int, Int>>()

    private fun sealed(flask: List<Int>) = flask.size == 4 && flask.toSet().size == 1

    private fun view(): LabGame {
        val solved = flasks.all { it.isEmpty() || sealed(it) }
        return LabGame("lab1", LabLevel("apprentice", "Apprentice", "", 2, 4), flasks, 4, flasks.map(::sealed), history.size + extraMoves, hints,
            !solved && history.isNotEmpty(), solved, false)
    }

    override suspend fun catalog() = LabCatalog(listOf(LabCatalog.Entry(view().level, 0, 0)), true)
    override suspend fun current() = view()
    override suspend fun newGame(level: String, seed: ULong?) = if (level == "nope") throw EngineError(null, "no level called nope") else view()

    override suspend fun pour(from: Int, to: Int): LabPourResult {
        pours += from to to
        val top = flasks[from].lastOrNull() ?: return LabPourResult(0, view())
        if (flasks[to].size == 4 || (flasks[to].lastOrNull() ?: top) != top || sealed(flasks[from])) return LabPourResult(0, view())
        val n = minOf(flasks[from].takeLastWhile { it == top }.size, 4 - flasks[to].size)
        history += flasks
        flasks = flasks.mapIndexed { i, flask -> if (i == from) flask.dropLast(n) else if (i == to) flask + List(n) { top } else flask }
        return LabPourResult(n, view())
    }

    override suspend fun undo(): LabGame {
        history.removeLastOrNull()?.let {
            flasks = it
            extraMoves += 2
        }
        return view()
    }

    override suspend fun restart(): LabGame {
        flasks = start
        history.clear()
        extraMoves = 0
        return view()
    }

    override suspend fun hint(): LabHintResult {
        hints += 1
        extraMoves += 1
        return LabHintResult(LabHint("pour", 0, 2), view())
    }

    override suspend fun abandon() = Unit
}

/** Records what it's asked and answers from a script. */
class FakeSudokuService(var game: SudokuGame = sample(), private val hintToGive: SudokuHint = hint()) : SudokuService {
    val moves = mutableListOf<SudokuMove>()
    var hintCalls = 0
    /** The game a move answers with; by default the game unchanged. */
    var afterMove: ((SudokuMove) -> SudokuGame)? = null
    var failNext: String? = null

    private fun maybeFail() {
        val message = failNext ?: return
        failNext = null
        throw EngineError(null, message)
    }

    override suspend fun catalog() = SudokuCatalog(emptyList(), true)
    override suspend fun current() = game
    override suspend fun example(rule: String) = throw EngineError(null, "no examples in the fake")
    override suspend fun newGame(rule: String, seed: ULong?): SudokuGame {
        maybeFail()
        return game
    }

    override suspend fun grade(puzzle: String) = SudokuGrade(null, false, emptyList(), 0)
    override suspend fun enter(puzzle: String) = game
    override suspend fun move(move: SudokuMove, elapsed: Double): SudokuGame {
        maybeFail()
        moves += move
        return afterMove?.invoke(move) ?: game
    }

    override suspend fun hint(elapsed: Double): SudokuHintResult {
        hintCalls += 1
        return SudokuHintResult(hintToGive, game)
    }

    override suspend fun abandon() = Unit

    companion object {
        fun cell(value: Int = 0, given: Boolean = false, notes: List<Int> = emptyList(), conflict: Boolean = false) = SudokuCell(value, given, notes, conflict)

        /** A game whose first cell is given and the rest empty, but for `cells`. */
        fun sample(solved: Boolean = false, elapsed: Double = 0.0, cells: Map<Int, SudokuCell> = emptyMap()) = SudokuGame(
            "g1", ".".repeat(81), null, emptyList(), "bank", List(81) { cells[it] ?: if (it == 0) cell(5, given = true) else cell() }, elapsed, 0, solved, false, false, List(9) { 9 })

        fun hint(digits: String? = "It's about the 7s.") = SudokuHint("technique", null, "Next rule: X-Wing", "…", "Look at row 1 and row 4.", listOf(9, 36),
            if (digits == null) emptyList() else listOf(7), digits)
    }
}
