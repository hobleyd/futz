package au.com.sharpblue.futz

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import au.com.sharpblue.futz.core.Engine
import au.com.sharpblue.futz.core.EngineError
import au.com.sharpblue.futz.games.anagram.*
import au.com.sharpblue.futz.games.arrows.*
import au.com.sharpblue.futz.games.blocks.EngineBlocksService
import au.com.sharpblue.futz.games.bus.*
import au.com.sharpblue.futz.games.hexes.EngineHexesService
import au.com.sharpblue.futz.games.lab.EngineLabService
import au.com.sharpblue.futz.games.sudoku.*
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/** Where the dictionary is on this computer, if it is (it isn't in git). */
fun testDictionary(): String? = System.getProperty("futz.dictionary")?.takeIf { File(it).exists() }

/** The typed services against the real Rust engine: every call decodes, so the Kotlin models and the engine's JSON agree. */
class EngineContractTest {
    @get:Rule val folder = TemporaryFolder()
    private fun engine(name: String = "saves") = Engine(folder.root.resolve(name))
    private fun anagrams(name: String = "saves") = EngineAnagramService(engine(name)) { testDictionary() }

    @Test fun `every sudoku rule is there, with puzzles and an example`() = runBlocking {
        val sudoku = EngineSudokuService(engine())
        val catalog = sudoku.catalog()
        val rules = catalog.tiers.flatMap { it.rules }
        assertFalse(catalog.inProgress)
        assertEquals(19, rules.size)
        assertEquals("Full House", rules[0].technique.name)
        assertTrue("every rule has puzzles", rules.all { it.available > 0 })
        assertNull(sudoku.current())
        for (rule in rules) {
            val example = sudoku.example(rule.id)
            assertEquals(rule.id, example.technique.id)
            assertEquals(81, example.cells.size)
            assertTrue(rule.id, example.step.placements.isNotEmpty() || example.step.eliminations.isNotEmpty())
            assertTrue(example.caption.isNotEmpty())
        }
    }

    @Test fun `playing sudoku and hinting`() = runBlocking {
        val sudoku = EngineSudokuService(engine())
        val game = sudoku.newGame("pointing")
        assertEquals("pointing", game.technique?.id)
        val cell = game.cells.indexOfFirst { it.value == 0 }
        val free = sudoku.move(SudokuMove.AutoNotes, 4.0).cells[cell].notes
        sudoku.move(SudokuMove.Undo, 4.0)
        val clashed = sudoku.move(SudokuMove.Note(cell, (1..9).first { it !in free }), 5.0)
        assertEquals("a note that clashes doesn't go in", emptyList<Int>(), clashed.cells[cell].notes)
        assertFalse(clashed.canUndo)
        val noted = sudoku.move(SudokuMove.Note(cell, free.first()), 5.0)
        assertEquals(listOf(free.first()), noted.cells[cell].notes)
        assertTrue(noted.canUndo)
        assertEquals(emptyList<Int>(), sudoku.move(SudokuMove.Undo, 6.0).cells[cell].notes)
        assertTrue(sudoku.move(SudokuMove.AutoNotes, 7.0).cells[cell].notes.isNotEmpty())
        sudoku.move(SudokuMove.Place(cell, 1), 7.0)
        assertEquals(0, sudoku.move(SudokuMove.Erase(cell), 7.0).cells[cell].value)
        assertFalse(sudoku.move(SudokuMove.Restart, 7.0).canRestart)
        val hint = sudoku.hint(8.0)
        assertEquals("technique", hint.hint.kind)
        assertNotNull(hint.hint.technique)
        assertEquals(1, hint.game.hints)
        assertEquals(8.0, hint.game.elapsed, 0.0)
        assertEquals(game.id, sudoku.move(SudokuMove.SaveTime, 9.0).id)
        assertEquals(9.0, sudoku.current()!!.elapsed, 0.0)
        sudoku.abandon()
        assertNull(sudoku.current())
    }

    @Test fun `grading a typed-in puzzle`() = runBlocking {
        val sudoku = EngineSudokuService(engine())
        val easy = "003020600900305001001806400008102900700000008006708200002609500800203009005010300"
        val grade = sudoku.grade(easy)
        assertTrue(grade.solvedByRules)
        assertEquals(32, grade.clues)
        try {
            sudoku.grade("123")
            fail("a short puzzle should be refused")
        } catch (e: EngineError) {
            assertTrue(e.message!!.contains("81"))
        }
        assertEquals("entered", sudoku.enter(easy).source)
    }

    /** Two phones in a match, each its own engine: the same seed deals the same puzzle, and a word one finds is the other's no longer. */
    @Test fun `an anagram match between two engines`() = runBlocking {
        assumeTrue(testDictionary() != null)
        val (host, guest, peek) = listOf("host", "guest", "peek").map(::anagrams)
        val grid = GridLimits(11, 8)
        val mine = host.newGame(6, grid, 1234uL)
        val theirs = guest.newGame(6, grid, 1234uL)
        assertEquals(mine.letters, theirs.letters)
        assertEquals(mine.grid, theirs.grid)
        assertTrue(mine.versus)
        // A third phone with the same seed gives up, to see the words.
        peek.newGame(6, grid, 1234uL)
        val word = peek.giveUp().grid.entries[0].word!!
        val found = host.guess(word)
        assertEquals(AnagramGuess.Found, found.result)
        assertEquals(word.length, found.game.score)
        val heard = guest.opponentFound(word, winsTies = false)
        assertEquals(word.length, heard.opponentScore)
        assertEquals(0, heard.score)
        assertTrue(heard.grid.entries.first { it.word == word }.taken)
        assertEquals(AnagramGuess.Taken, guest.guess(word).result)
        assertEquals("ending a match costs nothing", 0, guest.giveUp().score)
    }

    @Test fun `an anagram puzzle`() = runBlocking {
        assumeTrue(testDictionary() != null)
        val anagrams = anagrams()
        val catalog = anagrams.catalog()
        assertEquals((4..10).toList(), catalog.lengths.map { it.length })
        assertTrue(catalog.dictionarySize > 280_000)
        val game = anagrams.newGame(6, GridLimits(10, 6))
        assertEquals(6, game.letters.length)
        assertEquals(game.total, game.words.size)
        assertTrue(game.grid.cols <= 10 && game.grid.rows <= 6)
        assertEquals(game.gridTotal, game.grid.entries.size)
        assertTrue(game.words.all { it.word == null })
        assertEquals(game.id, anagrams.current()?.id)

        val first = game.grid.entries[0]
        assertEquals("the longest word first", 6, first.length)
        val shown = anagrams.showLetter(first.row, first.col)
        assertEquals(-game.grid.cost(first.row, first.col), shown.score)
        assertEquals(1, shown.grid.shown.size)
        val next = anagrams.showLetter(first.row, first.col + 1)
        assertEquals("only blank squares are charged", shown.score - shown.grid.cost(first.row, first.col + 1), next.score)
        assertEquals(AnagramGuess.NotTheLetters, anagrams.guess("qqq").result)
        assertTrue("not till the crossword's complete", runCatching { anagrams.next(GridLimits.phone) }.isFailure)
        val over = anagrams.giveUp()
        assertTrue(over.finished && !over.completed)
        assertEquals(next.score - over.blanks, over.score)
        assertNotNull(over.sourceWord)

        assertEquals("entered", anagrams.enter("cat", GridLimits.phone).source)
        val hit = anagrams.guess("act")
        assertEquals(AnagramGuess.Found, hit.result)
        assertEquals("act and cat cross, so act's in the grid", 3, hit.game.score)
        assertFalse(anagrams.define("cat").isEmpty)
    }

    @Test fun `a build without a dictionary says so`() = runBlocking {
        val error = runCatching { EngineAnagramService(engine()) { null }.catalog() }.exceptionOrNull()
        assertEquals("This build of Futz has no dictionary.", error?.message)
    }

    @Test fun `a mad lab rack`() = runBlocking {
        val lab = EngineLabService(engine())
        assertEquals(listOf(4, 6, 8, 10, 12, 14), lab.catalog().levels.map { it.level.colours })
        var game = lab.newGame("apprentice")
        assertEquals(6, game.flasks.size)
        assertEquals(game.id, lab.current()?.id)
        repeat(200) {
            if (game.solved) return@repeat
            val hint = lab.hint().hint
            assertEquals("pour", hint.kind)
            val out = lab.pour(hint.from!!, hint.to!!)
            assertTrue(out.poured > 0)
            game = out.game
        }
        assertTrue(game.solved)
        val entry = lab.catalog().levels[0]
        assertEquals(1, entry.solved)
        assertEquals(game.moves, entry.bestMoves)
        lab.newGame("chemist")
        assertEquals(0, lab.undo().moves)
        lab.abandon()
        assertNull(lab.current())
    }

    @Test fun `a game of blocks`() = runBlocking {
        val blocks = EngineBlocksService(engine())
        assertNull(blocks.catalog().best)
        val game = blocks.newGame()
        assertEquals(8, game.size)
        assertEquals(3, game.hand.filterNotNull().size)
        assertTrue(game.board.all { it == null })
        val shape = game.hand[0]!!.shape
        assertFalse("every piece is wider or taller than the corner cell", blocks.place(0, 7, 7).placement.placed)
        val hit = blocks.place(0, 0, 0)
        assertTrue(hit.placement.placed)
        assertEquals("a point a block", shape.cells.size, hit.game.score)
        assertNull(hit.game.hand[0])
        for ((r, c) in shape.cells) assertEquals(shape.kind, hit.game.board[r * 8 + c])
        assertEquals(hit.game.id, blocks.current()?.id)
    }

    @Test fun `a game of bus stop`() = runBlocking {
        val bus = EngineBusService(engine())
        assertNull(bus.current())
        var game = bus.newGame("village")
        assertEquals(5, game.level)
        assertEquals(game.lanes.sumOf { it.size } * game.seats, game.queues.sumOf { it.people.size })
        assertTrue(bus.send(game.lanes.firstNotNullOf { it.firstOrNull() }.id).game.canUndo)
        assertEquals(game, bus.undo())
        // Played to the end, the scene the steps make is always the engine's.
        while (!game.over) {
            val out = bus.send(game.lanes.firstNotNullOf { it.firstOrNull() }.id)
            assertEquals(BusStep.Kind.Sent, out.steps[0].kind)
            val scene = out.steps.fold(BusScene(game), BusScene::after)
            if (out.cleared) {
                assertEquals(0, scene.busesLeft)
                assertEquals(game.level + 1, out.game.level)
            } else {
                val after = BusScene(out.game)
                assertEquals(after.buses, scene.buses.filter { it.place != BusScene.Bus.Place.Gone })
                for (queue in 0..1) assertEquals(after.waiting(queue), scene.waiting(queue))
            }
            assertEquals(out.game.carried, scene.carried)
            game = out.game
        }
        val starts = bus.catalog().starts
        assertEquals(listOf(1, 5, 9, 13, 17), starts.map { it.start.level })
        assertEquals(listOf(0, 1, 0, 0, 0), starts.map { it.played })
        assertEquals(game.level, starts[1].best)
    }

    @Test fun `a cube of arrows`() = runBlocking {
        val arrows = EngineArrowsService(engine())
        assertNull(arrows.current())
        val dealt = arrows.newGame("doodler")
        assertEquals(dealt.total, dealt.arrows.size)
        assertTrue((0 until 6).all { dealt.left(it) > 0 })
        // The app joins the faces where the engine does.
        val view = CubeView(CubeFace.all[0].facing, Size(390f, 500f), dealt.level.size)
        var bends = 0
        for (arrow in dealt.arrows) for ((a, b) in arrow.cells.zipWithNext()) {
            if (a[0] == b[0]) continue
            val (from, to) = CubeFace.all[a[0]] to CubeFace.all[b[0]]
            val edge = view.project(Offset(a[2] + 0.5f, a[1] + 0.5f) + from.way(to) / 2f, a[0])
            val same = view.project(Offset(b[2] + 0.5f, b[1] + 0.5f) + to.way(from) / 2f, b[0])
            assertTrue((edge - same).getDistance() < 0.01f)
            bends += 1
        }
        assertTrue(bends > 0)
        var game = dealt
        while (!game.solved) for (arrow in game.arrows) {
            val out = arrows.tap(arrow.id, 9.0)
            assertEquals(out.slide.hit != null, arrow in out.game.arrows)
            assertEquals(game.taps + 1, out.game.taps)
            game = out.game
        }
        val catalog = arrows.catalog()
        assertEquals(5, catalog.levels.size)
        assertEquals(1, catalog.levels[0].cleared)
        assertEquals(game.misses, catalog.levels[0].fewestMisses)
        assertEquals(9.0, game.elapsed)
        assertEquals(9.0, catalog.levels[0].bestSeconds)
        val next = arrows.newGame("architect")
        assertEquals(2.0, arrows.saveTime(2.0).elapsed)
        arrows.tap(next.arrows[0].id, 3.0)
        assertEquals(next, arrows.restart())
    }

    @Test fun `a board of hexes`() = runBlocking {
        val hexes = EngineHexesService(engine())
        assertEquals(listOf(4, 6, 8, 10, 10), hexes.catalog().levels.map { it.level.colours })
        val game = hexes.newGame("novice")
        assertEquals(19, game.cells.size)
        // 40 are dealt, but now and then ten match and fly off as the board settles.
        assertTrue("${game.total}", game.total in listOf(20, 30, 40))
        assertEquals(game.total, game.stacks.sumOf { it.size })
        assertEquals("the centre", 6, game.neighbours(9).size)
        val from = game.stacks.indexOfFirst { it.isNotEmpty() }
        val to = game.stacks.indexOfFirst { it.isEmpty() }
        val out = hexes.move(from, to)
        assertEquals(game.top(from)?.second, out.move?.moved)
        assertEquals(out.game.score, out.move?.points)
        val undone = hexes.undo()
        assertEquals(game.stacks, undone.stacks)
        assertEquals("the undo counts too", 2, undone.moves)
        assertNull(hexes.move(to, from).move)
        assertTrue(hexes.finish().over)
        assertEquals(1, hexes.catalog().levels[0].played)
        assertNull(hexes.current())
    }
}
