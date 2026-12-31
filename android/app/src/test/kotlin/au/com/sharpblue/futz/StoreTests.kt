package au.com.sharpblue.futz

import au.com.sharpblue.futz.core.now
import au.com.sharpblue.futz.games.anagram.*
import au.com.sharpblue.futz.games.arrows.ArrowsStore
import au.com.sharpblue.futz.games.bus.*
import au.com.sharpblue.futz.games.hexes.*
import au.com.sharpblue.futz.games.lab.LabStore
import au.com.sharpblue.futz.games.sudoku.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class AnagramStoreTest {
    private suspend fun store(fake: FakeAnagramService = FakeAnagramService()) = AnagramStore(fake).also { it.load() } to fake
    private suspend fun match() = store(FakeAnagramService(FakeAnagramService.sample(versus = true)))
    private fun AnagramStore.word(word: String) = game!!.words.first { it.word == word }

    @Test fun `load picks up the puzzle in progress`() = runBlocking {
        val (store) = store()
        assertEquals("a1", store.inProgress?.id)
        assertEquals(listOf("T", "A", "E"), store.letters.map { it.toString() })
        assertEquals(listOf(0, 1, 2), store.order)
    }

    @Test fun `a found word is shown and lit up`() = runBlocking {
        val (store, fake) = store()
        store.guess("TEA")
        assertEquals("sent lower-case", listOf("tea"), fake.guesses)
        assertEquals(AnagramGuess.Found, store.feedback?.result)
        assertEquals("tea", store.lastFound)
        assertEquals(1, store.game?.found)
    }

    @Test fun `short traces and repeats don't go to the engine`() = runBlocking {
        val (store, fake) = store()
        store.guess("T")
        assertNull("a tap is nothing", store.feedback)
        store.guess("TA")
        assertEquals(AnagramGuess.TooShort, store.feedback?.result)
        store.guess("EAT")
        store.guess("EAT")
        assertEquals(AnagramGuess.AlreadyFound, store.feedback?.result)
        assertEquals(listOf("eat"), fake.guesses)
        store.guess("TEA")
        store.guess("EAT")
        assertEquals("a repeat doesn't move the highlight", "tea", store.lastFound)
    }

    @Test fun `a word not in the dictionary`() = runBlocking {
        val (store) = store()
        store.guess("AET")
        assertEquals(AnagramGuess.NotAWord, store.feedback?.result)
        assertNull(store.lastFound)
    }

    @Test fun `completing the crossword goes on to the next puzzle`() = runBlocking {
        val (store, fake) = store()
        store.gridLimits = GridLimits(11, 7)
        store.guess("TEA")
        assertEquals("off the grid: double", 6, store.game?.score)
        assertEquals("tea", store.lastExtra)
        store.guess("EAT")
        assertEquals("eat's in the crossword", "tea", store.lastExtra)
        assertEquals(false, store.game?.finished)
        store.guess("ATE")
        assertEquals(true, store.game?.completed)
        assertTrue("the completed crossword stays to be looked over", fake.nexts.isEmpty())
        store.nextPuzzle()
        assertEquals("a crossword that fits", listOf(GridLimits(11, 7)), fake.nexts)
        assertEquals("a2", store.inProgress?.id)
        assertEquals(2, store.game?.puzzle)
        assertEquals("the score carried over", 12, store.game?.score)
        assertEquals(0, store.game?.found)
        assertNull(store.lastExtra)
    }

    @Test fun `a puzzle left completed waits for the next when loaded`() = runBlocking {
        val (store, fake) = store(FakeAnagramService(FakeAnagramService.sample(found = FakeAnagramService.GRID)))
        assertTrue(fake.nexts.isEmpty())
        assertEquals(true, store.game?.completed)
        store.nextPuzzle()
        assertEquals(1, fake.nexts.size)
        assertEquals(6, store.game?.carried)
        assertEquals(false, store.game?.finished)
    }

    @Test fun `showing a letter asks the engine`() = runBlocking {
        val (store, fake) = store()
        store.showLetter(2, 1)
        assertEquals(listOf(2 to 1), fake.shownCells)
        store.giveUp()
        store.showLetter(1, 1)
        assertEquals("not once it's over", 1, fake.shownCells.size)
    }

    @Test fun `a new puzzle asks for a crossword that fits`() = runBlocking {
        val (store, fake) = store()
        store.gridLimits = GridLimits(11, 7)
        store.start(5)
        store.enter("rack")
        assertEquals(List(2) { GridLimits(11, 7) }, fake.limits)
    }

    @Test fun `giving up shows every word for a point a blank square`() = runBlocking {
        val (store, fake) = store()
        store.guess("EAT")
        assertEquals(2, store.game?.blanks)
        store.giveUp()
        assertEquals(true, store.game?.revealed)
        assertEquals(3 - 2, store.game?.score)
        assertTrue(store.game!!.words.all { it.word != null })
        assertNull("the game's over", store.inProgress)
        store.guess("ATE")
        assertEquals("nothing more once it's over", listOf("eat"), fake.guesses)
        assertTrue(fake.nexts.isEmpty())
    }

    @Test fun `shuffle moves the letters`() = runBlocking {
        val (store) = store()
        store.shuffle()
        assertNotEquals(listOf(0, 1, 2), store.order)
        assertEquals(listOf(0, 1, 2), store.order.sorted())
    }

    @Test fun `bad letters report an error`() = runBlocking {
        val (store) = store()
        assertFalse(store.enter("ab"))
        assertNotNull(store.error)
    }

    @Test fun `a word found in a match is sent to the other phone`() = runBlocking {
        val (store) = match()
        val sent = mutableListOf<String>()
        store.onFound = { sent += it }
        store.guess("EAT")
        store.guess("QQQ")
        assertEquals(listOf("eat"), sent)
    }

    @Test fun `a word the other player found is theirs`() = runBlocking {
        val (store, fake) = match()
        store.opponentFound("tea", winsTies = true)
        assertEquals(listOf("tea" to true), fake.opponentFinds)
        assertEquals(AnagramGuess.Taken, store.feedback?.result)
        assertEquals(true, store.feedback?.byOpponent)
        assertEquals(6, store.game?.opponentScore)
        assertTrue(store.word("tea").taken)

        store.guess("TEA")
        assertEquals(AnagramGuess.Taken, store.feedback?.result)
        assertEquals(false, store.feedback?.byOpponent)
        assertTrue("known to be theirs: not asked", fake.guesses.isEmpty())
    }

    @Test fun `a tie goes to the host`() = runBlocking {
        val (host) = match()
        host.guess("EAT")
        host.opponentFound("eat", winsTies = true)
        assertTrue("the host keeps it", host.word("eat").found)

        val (guest) = match()
        guest.guess("EAT")
        assertEquals("eat", guest.lastFound)
        guest.opponentFound("eat", winsTies = false)
        assertTrue("the guest gives it up", guest.word("eat").taken)
        assertNull(guest.lastFound)
        assertEquals(0, guest.game?.score)
    }

    @Test fun `ending a match tells the other phone only if it was this one`() = runBlocking {
        var ended = 0
        val (store) = match()
        store.onEndMatch = { ended += 1 }
        store.giveUp()
        assertEquals(1, ended)
        assertEquals(true, store.game?.revealed)
        assertEquals("no points off in a match", 0, store.game?.score)

        val (other) = match()
        other.onEndMatch = { ended += 1 }
        other.giveUp(fromOpponent = true)
        assertEquals(true, other.game?.revealed)
        assertEquals(1, ended)
    }

    @Test fun `a match starts from the seed and the shared grid`() = runBlocking {
        val (store, fake) = store()
        store.start(6, 9uL, GridLimits(10, 7))
        assertEquals(listOf(GridLimits(10, 7)), fake.limits)
    }
}

class SudokuStoreTest {
    private var time = 1000.0
    private suspend fun store(fake: FakeSudokuService = FakeSudokuService()) = SudokuStore(fake) { time }.also { it.load() } to fake

    @Test fun `load picks up the game in progress`() = runBlocking {
        val (store) = store()
        assertEquals("g1", store.inProgress?.id)
        assertNotNull(store.catalog)
    }

    @Test fun `digits go in as answers or notes`() = runBlocking {
        val (store, fake) = store()
        store.digit(3)
        assertTrue("nothing selected", fake.moves.isEmpty())
        store.select(10)
        store.digit(3)
        store.notesMode = true
        store.digit(4)
        assertEquals(listOf(SudokuMove.Place(10, 3), SudokuMove.Note(10, 4)), fake.moves)
    }

    @Test fun `a note the engine refuses blows up`() = runBlocking {
        val (store, fake) = store()
        store.select(10)
        store.notesMode = true
        fake.afterMove = { FakeSudokuService.sample(cells = mapOf(10 to FakeSudokuService.cell(notes = listOf(3)))) }
        store.digit(3)
        assertNull("it went in", store.blast)
        fake.afterMove = { FakeSudokuService.sample() }
        store.digit(3)
        assertNull("it was taken out", store.blast)
        store.digit(5)
        val first = store.blast
        assertEquals(10 to 5, first?.let { it.cell to it.digit })
        store.digit(5)
        assertTrue("again, another explosion", store.blast !== first)
    }

    @Test fun `given cells are left alone`() = runBlocking {
        val (store, fake) = store()
        store.select(0)
        store.digit(1)
        store.erase()
        assertTrue(fake.moves.isEmpty())
    }

    @Test fun `restart is offered once there is something to clear`() = runBlocking {
        assertFalse("only givens", FakeSudokuService.sample().canRestart)
        val game = FakeSudokuService.sample(cells = mapOf(10 to FakeSudokuService.cell(notes = listOf(3))))
        assertTrue(game.canRestart)
        val (store, fake) = store(FakeSudokuService(game))
        store.restart()
        assertEquals(listOf(SudokuMove.Restart), fake.moves)
    }

    @Test fun `selecting the same cell again deselects`() = runBlocking {
        val (store) = store()
        store.select(4)
        store.select(4)
        assertNull(store.selected)
    }

    @Test fun `a hint reveals a level at a time`() = runBlocking {
        val (store, fake) = store()
        store.askHint()
        assertEquals(1, store.hintLevel)
        assertTrue("where isn't shown until asked", store.hintCells.isEmpty())
        store.askHint()
        assertEquals(2, store.hintLevel)
        assertEquals(listOf(9, 36), store.hintCells.sorted())
        store.askHint()
        assertEquals(3, store.hintLevel)
        store.askHint()
        assertEquals("past the last level, nothing more", 3, store.hintLevel)
        assertEquals("revealing more doesn't ask the engine", 1, fake.hintCalls)
        store.clearHint()
        store.askHint()
        assertEquals("closed, the next is fresh", 2, fake.hintCalls)
        assertEquals(1, store.hintLevel)
    }

    @Test fun `a hint without digits stops at where`() = runBlocking {
        val (store) = store(FakeSudokuService(hintToGive = FakeSudokuService.hint(digits = null)))
        store.askHint()
        store.revealMore()
        store.revealMore()
        assertEquals(2, store.hintLevel)
    }

    @Test fun `a move clears the hint`() = runBlocking {
        val (store) = store()
        store.askHint()
        store.select(10)
        store.digit(2)
        assertNull(store.hint)
        assertTrue(store.hintCells.isEmpty())
    }

    @Test fun `solving stops the clock`() = runBlocking {
        val fake = FakeSudokuService()
        fake.afterMove = { FakeSudokuService.sample(solved = true, elapsed = 95.0) }
        val (store) = store(fake)
        store.resumeClock()
        store.select(10)
        store.digit(2)
        assertNull(store.inProgress)
        time += 60
        assertEquals(95.0, store.elapsed(), 0.0)
    }

    @Test fun `the clock counts only while running`() = runBlocking {
        val (store, fake) = store(FakeSudokuService(FakeSudokuService.sample(elapsed = 30.0)))
        time += 100
        assertEquals("not running until on screen", 30.0, store.elapsed(), 0.0)
        store.resumeClock()
        time += 10
        assertEquals(40.0, store.elapsed(), 0.001)
        store.pauseClock()
        assertEquals(SudokuMove.SaveTime, fake.moves.last())
    }

    @Test fun `failures surface as an error`() = runBlocking {
        val (store, fake) = store()
        fake.failNext = "No puzzles needing Jellyfish yet."
        assertFalse(store.start("jellyfish"))
        assertEquals("No puzzles needing Jellyfish yet.", store.error)
    }
}

class LabStoreTest {
    private suspend fun store() = FakeLabService().let { fake -> LabStore(fake).also { it.load() } to fake }

    @Test fun `tap picks up then pours`() = runBlocking {
        val (store, fake) = store()
        assertEquals("lab1", store.inProgress?.id)
        store.tap(0)
        assertEquals(0, store.selected)
        store.tap(2)
        assertNull(store.selected)
        assertEquals(listOf(0 to 2), fake.pours)
        assertEquals(listOf(1), store.game?.flasks?.get(2))
        assertEquals(0 to 2, store.lastPour?.let { it.from to it.to })
        assertEquals("the reagent that was on top", 1, store.lastPour?.reagent)
        assertEquals(1, store.game?.moves)
    }

    @Test fun `tapping the same flask puts it down`() = runBlocking {
        val (store, fake) = store()
        store.tap(1)
        store.tap(1)
        assertNull(store.selected)
        assertTrue(fake.pours.isEmpty())
    }

    @Test fun `an empty flask can't be picked up`() = runBlocking {
        val (store) = store()
        store.tap(3)
        assertNull(store.selected)
        assertEquals(3, store.refused?.flask)
    }

    @Test fun `a refused pour picks up the other flask`() = runBlocking {
        val (store) = store()
        store.tap(0)
        store.tap(1) // b onto a: no
        assertEquals(1, store.refused?.flask)
        assertEquals("the flask tapped is picked up instead", 1, store.selected)
        assertNull(store.lastPour)
    }

    @Test fun `undo and restart`() = runBlocking {
        val (store) = store()
        store.tap(0)
        store.tap(2)
        store.undo()
        assertEquals(emptyList<Int>(), store.game?.flasks?.get(2))
        assertNull(store.lastPour)
        for (flask in listOf(0, 2, 1, 3)) store.tap(flask)
        store.restart()
        assertEquals(0, store.game?.moves)
    }

    @Test fun `a hint counts and goes on a pour`() = runBlocking {
        val (store) = store()
        store.askHint()
        assertEquals("pour", store.hint?.kind)
        assertEquals(1, store.game?.hints)
        store.tap(0)
        store.tap(2)
        assertNull("a pour clears the hint", store.hint)
    }

    @Test fun `solving the rack`() = runBlocking {
        // a b a b / b a b a / – / –: eight pours sort it.
        val (store) = store()
        for ((from, to) in listOf(0 to 2, 1 to 3, 0 to 3, 1 to 2, 0 to 2, 1 to 3, 0 to 3, 1 to 2)) {
            if (store.game?.solved == true) break
            store.tap(from)
            store.tap(to)
        }
        assertEquals(true, store.game?.solved)
        assertNull(store.inProgress)
        store.tap(2)
        assertNull("nothing to pick up once it's solved", store.selected)
    }

    @Test fun `a bad level reports an error`() = runBlocking {
        val (store) = store()
        assertFalse(store.start("nope"))
        assertNotNull(store.error)
    }
}

class HexesStoreTest {
    private suspend fun store() = FakeHexesService().let { fake -> HexesStore(fake).also { it.load() } to fake }

    @Test fun `tap picks up then moves onto an empty cell`() = runBlocking {
        val (store, fake) = store()
        assertEquals("hex1", store.inProgress?.id)
        store.tap(3)
        assertEquals(3, store.selected)
        store.tap(4)
        assertNull(store.selected)
        assertEquals(listOf(3 to 4), fake.moves)
        assertEquals("and 3's neighbours have no b on top", listOf(1), store.game?.stacks?.get(4))
        assertEquals(3, store.lastMove?.move?.from)
        assertEquals("the board before, for the animation", listOf(1), store.lastMove?.before?.get(3))
        assertEquals(1, store.game?.moves)
    }

    @Test fun `tapping a stack again puts it down, and another picks that up instead`() = runBlocking {
        val (store, fake) = store()
        store.tap(1)
        store.tap(1)
        assertNull(store.selected)
        store.tap(1)
        store.tap(2)
        assertEquals(2, store.selected)
        assertTrue("a stack can't go onto a stack", fake.moves.isEmpty())
    }

    @Test fun `an empty cell can't be picked up`() = runBlocking {
        val (store) = store()
        store.tap(0)
        assertNull(store.selected)
        assertEquals(0, store.refused?.cell)
    }

    @Test fun `ten of a colour fly away`() = runBlocking {
        val (store) = store()
        store.tap(1)
        store.tap(0) // 1's five a's to the centre; 2's five pile on: ten
        assertEquals(listOf(HexesGather(2, 5)), store.lastMove?.move?.gathered)
        assertEquals(10, store.lastMove?.move?.cleared)
        assertEquals(10, store.game?.score)
        assertEquals(listOf(1), store.game?.stacks?.get(2))
        store.tap(2)
        store.tap(0) // the two b's: not ten
        assertEquals(listOf(1, 1), store.game?.stacks?.get(0))
        assertEquals(false, store.game?.cleared)
        assertNotNull(store.inProgress)
    }

    @Test fun `undo, restart and finish`() = runBlocking {
        val (store) = store()
        store.tap(3)
        store.tap(4)
        store.undo()
        assertEquals(listOf(1), store.game?.stacks?.get(3))
        assertNull(store.lastMove)
        store.tap(3)
        store.tap(4)
        store.restart()
        assertEquals(0, store.game?.moves)
        store.finish()
        assertEquals(true, store.game?.over)
        assertNull(store.inProgress)
        store.tap(1)
        assertNull("nothing to pick up once it's over", store.selected)
    }

    @Test fun `a bad level reports an error`() = runBlocking {
        val (store) = store()
        assertFalse(store.start("nope"))
        assertNotNull(store.error)
    }
}

class ArrowsStoreTest {
    private var time = 0.0
    private suspend fun CoroutineScope.store(pace: Double = 0.0) = FakeArrowsService().let { fake -> ArrowsStore(fake, this, pace) { time }.also { it.load() } to fake }

    @Test fun `a blocked arrow stays and counts a miss`() = runBlocking {
        val (store, fake) = store(1.0)
        store.tap(0)
        store.tap(0)
        assertEquals("a double tap is one miss", listOf(0), fake.taps)
        assertEquals(1, store.game?.misses)
        assertEquals(2, store.game?.arrows?.size)
        assertEquals("shown hitting the other", 1, store.slides.first().hit)
    }

    @Test fun `clearing the cube`() = runBlocking {
        val (store) = store()
        store.tap(1)
        assertEquals(listOf(0), store.game?.arrows?.map { it.id })
        assertFalse(store.finished)
        store.tap(1) // already gone
        store.tap(0)
        assertTrue(store.finished)
        assertNull(store.inProgress)
        assertNull(store.error)
        assertEquals(1, store.catalog?.levels?.get(0)?.cleared)
        store.load()
        assertTrue("still on screen", store.finished)
    }

    @Test fun `it isn't finished till the last arrow's gone`() = runBlocking {
        val (store) = store(0.2)
        store.tap(1)
        store.tap(0)
        assertEquals(true, store.game?.solved)
        assertFalse(store.finished)
        repeat(100) { if (!store.finished) delay(20) }
        assertTrue(store.finished)
    }

    @Test fun `the clock runs only on screen, and stops when it's cleared`() = runBlocking {
        val (store, fake) = store()
        time += 100
        assertEquals("not on screen yet", 0.0, store.elapsed(), 0.0)
        store.resumeClock()
        time += 10
        store.pauseClock()
        assertEquals("saved", 10.0, fake.elapsed, 0.001)
        time += 100
        store.resumeClock()
        time += 5
        store.tap(1)
        store.tap(0)
        assertEquals(15.0, fake.elapsed, 0.001)
        store.resumeClock()
        time += 60
        assertEquals("it's over", 15.0, store.elapsed(), 0.001)
        store.start("doodler")
        time += 3
        assertEquals("a new one starts at once", 3.0, store.elapsed(), 0.001)
    }

    @Test fun `restart and errors`() = runBlocking {
        val (store) = store()
        store.tap(0)
        store.tap(1)
        store.restart()
        assertEquals(0, store.game?.taps)
        assertFalse(store.start("nope"))
        assertNotNull(store.error)
    }
}

class BusStoreTest {
    private suspend fun CoroutineScope.store(results: List<BusSendResult> = emptyList(), pace: Double = 0.0, lanes: Int = 1) =
        FakeBusService(results, lanes).let { fake -> BusStore(fake, this, pace).also { it.load() } to fake }

    private val clears = BusSendResult(FakeBusService.STEPS, true, FakeBusService.game(level = 2))
    private val BusStore.places get() = scene!!.buses.map { it.place }

    @Test fun `load picks up the game in progress`() = runBlocking {
        val (store) = store()
        assertEquals("bus1", store.inProgress?.id)
        assertEquals(1, store.scene?.busesLeft)
        assertEquals(1, store.best)
    }

    @Test fun `the scene follows the steps`() {
        val steps = FakeBusService.STEPS
        var scene = BusScene(FakeBusService.game()).after(steps[0])
        assertEquals(BusScene.Bus.Place.Stop(0), scene.buses[0].place)
        scene = scene.after(steps[1])
        assertEquals(listOf(0), scene.waiting(0))
        assertEquals(listOf(0, 0), scene.waiting(1))
        assertEquals(1, scene.buses[0].aboard)
        scene = steps.drop(2).fold(scene, BusScene::after)
        assertEquals(0, scene.busesLeft)
        assertTrue(scene.people.isEmpty())
        assertEquals(4, scene.carried)
    }

    @Test fun `clearing a level goes on to the next`() = runBlocking {
        val (store, fake) = store(listOf(clears))
        store.send(0)
        store.settled()
        assertEquals(listOf(0), fake.sent)
        assertEquals(BusScene(FakeBusService.game(level = 2)), store.scene)
        assertNull(store.cleared)
        assertFalse(store.ended)
    }

    @Test fun `a tap while the last level is still on screen does nothing`() = runBlocking {
        val (store, fake) = store(listOf(clears), 1.0)
        store.send(0)
        assertEquals("still playing out", 1, store.scene?.level)
        store.send(0)
        assertEquals(listOf(0), fake.sent)
    }

    /** Two buses in the depot, both red; the second's sent while the first loads. */
    private fun twoBuses(secondTo: Int): List<BusSendResult> {
        val game = FakeBusService.game(lanes = listOf(listOf(BusVehicle(0, 0, 0)), listOf(BusVehicle(1, 0, 0))))
        return listOf(BusSendResult(FakeBusService.STEPS, false, game), BusSendResult(listOf(BusStep(BusStep.Kind.Sent, 1, secondTo)), false, game))
    }

    @Test fun `a second bus sets off while the first is still loading`() = runBlocking {
        val (store) = store(twoBuses(1), 1.0, 2)
        store.send(0)
        store.send(1)
        assertEquals(listOf(BusScene.Bus.Place.Stop(0), BusScene.Bus.Place.Stop(1)), store.places)
        assertEquals("nobody's boarded yet", 0, store.scene?.carried)
        store.settled()
        assertEquals(listOf(BusScene.Bus.Place.Gone, BusScene.Bus.Place.Stop(1)), store.places)
    }

    @Test fun `a bus waits for its last passenger`() = runBlocking {
        val (store) = store(twoBuses(1), 1.0, 2)
        store.send(0)
        while (store.scene!!.carried < 4) delay(5)
        val on = now()
        while (store.scene!!.busesLeft == 2) delay(5)
        assertTrue("left ${now() - on} s after", now() - on > WalkTiming.BOARD - 0.05)
    }

    @Test fun `a bus sent to a stop still busy on screen waits for it`() = runBlocking {
        val (store) = store(twoBuses(0), 1.0, 2)
        store.send(0)
        store.send(1)
        assertEquals(listOf(BusScene.Bus.Place.Stop(0), BusScene.Bus.Place.Waiting(0, 1)), store.places)
        store.settled()
        assertEquals(listOf(BusScene.Bus.Place.Gone, BusScene.Bus.Place.Stop(0)), store.places)
    }

    @Test fun `a bus that can't go is refused`() = runBlocking {
        val (store) = store()
        val before = store.scene
        store.send(7)
        assertEquals(7, store.refused?.bus)
        assertEquals(before, store.scene)
    }

    @Test fun `game over is shown once the scene has caught up`() = runBlocking {
        val (store, fake) = store(listOf(BusSendResult(listOf(FakeBusService.STEPS[0]), false, FakeBusService.game(over = true))))
        store.send(0)
        store.settled()
        assertTrue(store.ended)
        assertFalse("level 1 was reached before", store.newBest)
        assertNull(store.inProgress)
        store.send(0)
        assertEquals("nothing more can be sent", listOf(0), fake.sent)
    }

    @Test fun `starting again drops what was playing`() = runBlocking {
        val (store) = store(listOf(clears), 1.0)
        store.send(0)
        store.start("learner")
        delay(1400)
        assertEquals(BusScene(FakeBusService.game("bus2")), store.scene)
    }

    @Test fun `undo drops what the bus was doing`() = runBlocking {
        val sent = BusSendResult(FakeBusService.STEPS, false, FakeBusService.game(canUndo = true, lanes = listOf(emptyList())))
        val (store, fake) = store(listOf(sent), 1.0)
        val before = store.scene
        store.undo()
        assertEquals("nothing to take back", 0, fake.undone)
        store.send(0)
        assertNotEquals(before, store.scene)
        store.undo()
        assertEquals(1, fake.undone)
        assertEquals(1, store.undos)
        assertEquals(before, store.scene)
        delay(1400)
        assertEquals("nobody boards a bus that's been taken back", before, store.scene)
    }

    @Test fun `a game starts where asked, or reports an error`() = runBlocking {
        val (store, fake) = store()
        assertTrue(store.start("rush_hour"))
        assertEquals(listOf("rush_hour"), fake.started)
        fake.fail = true
        assertFalse(store.start("learner"))
        assertNotNull(store.error)
    }
}
