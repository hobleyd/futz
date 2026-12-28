package au.com.sharpblue.futz

import au.com.sharpblue.futz.core.Celebration
import au.com.sharpblue.futz.core.Display
import au.com.sharpblue.futz.core.Engine
import au.com.sharpblue.futz.core.Record
import au.com.sharpblue.futz.games.lab.EngineLabService
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class CelebrationTest {
    @get:Rule val folder = TemporaryFolder()

    private val record = Record("New high score", "2 points, up from 1 point.", 0.5)

    @Test fun `fireworks wait for the end to be shown`() {
        Celebration.beat(record)
        assertNull("the last move's still playing out", Celebration.showing)
        Celebration.endShown()
        assertSame(record, Celebration.showing)
        Celebration.done(record)
        assertNull(Celebration.showing)
        // The end's up already: at once.
        Celebration.beat(record)
        assertSame(record, Celebration.showing)
        Celebration.done(record)
        Celebration.endGone()
        // Left before the end: wherever you've gone.
        Celebration.beat(record)
        assertNull(Celebration.showing)
        Celebration.leftGame()
        assertSame(record, Celebration.showing)
        Celebration.done(record)
        Celebration.endShown()
        assertNull("only once", Celebration.showing)
        Celebration.endGone()
    }

    @Test fun `a bigger win gets a bigger display`() {
        val displays = listOf(0.01, 0.3, 0.7, 1.0).map { Display(it, 7) }
        for ((a, b) in displays.zipWithNext()) {
            assertTrue(b.shells.size > a.shells.size)
            assertTrue(b.duration > a.duration)
        }
        assertTrue("a small one's still a few", displays[0].shells.size >= 3)
        assertTrue("and the biggest isn't in the way for long", displays[3].duration < 12)
    }

    /** The real engine, playing the same rack twice by its hints, the first time with some it didn't need. */
    @Test fun `the engine says when a best is beaten`() = runBlocking {
        val told = mutableListOf<Record>()
        val lab = EngineLabService(Engine(folder.root, told::add))
        for (wasted in listOf(6, 0)) {
            assertTrue(told.isEmpty())
            lab.newGame("apprentice", 5uL)
            repeat(wasted) { lab.hint() }
            var solved = false
            while (!solved) {
                val hint = lab.hint().hint
                solved = lab.pour(hint.from!!, hint.to!!).game.solved
            }
        }
        assertEquals("Your fewest moves yet", told.single().title)
        assertTrue(told.single().size > 0)
    }
}
