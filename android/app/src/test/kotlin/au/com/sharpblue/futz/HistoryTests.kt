package au.com.sharpblue.futz

import au.com.sharpblue.futz.core.Engine
import au.com.sharpblue.futz.games.lab.EngineLabService
import au.com.sharpblue.futz.history.*
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class HistoryTests {
    @get:Rule val folder = TemporaryFolder()

    private fun graph(vararg values: Int) = History.Graph("Moves", true, values.size, History.Mark(values.min().toDouble(), ""),
        listOf(10, 20, 30).map { History.Mark(it.toDouble(), "$it") }, values.mapIndexed { i, v -> History.Result(i + 1, v.toDouble(), "$v moves", 0) })

    @Test fun `the real engine has every game's past results`() = runBlocking {
        val engine = Engine(folder.root.resolve("saves"))
        val history = EngineHistoryService(engine)
        for (game in PastGame.entries) assertEquals(game.id, History(null, emptyList()), history.results(game))

        val lab = EngineLabService(engine)
        val level = lab.catalog().levels.first().level
        repeat(2) {
            var game = lab.newGame(level.id)
            while (!game.solved) game = lab.hint().hint.let { lab.pour(it.from!!, it.to!!) }.game
        }
        val past = history.results(PastGame.Lab)
        assertEquals(level.id, past.latest)
        assertEquals(level.name, past.levels.single().name)
        val moves = past.levels.single().graphs.single()
        assertEquals("Moves", moves.name)
        assertTrue(moves.lowerIsBetter)
        assertEquals(listOf(1, 2), moves.results.map { it.number })
        assertEquals(moves.best.value, moves.results.minOf { it.value }, 0.0)
        assertTrue(moves.results.all { moves.height(it.value) in 0f..1f })
    }

    @Test fun `results go across in order, and a tap finds the nearest`() {
        val five = graph(10, 15, 20, 30, 25)
        assertEquals(listOf(0f, 0.25f, 0.5f, 0.75f, 1f), five.results.indices.map(five::along))
        assertEquals(listOf(0f, 0.25f, 0.5f, 1f, 0.75f), five.results.map { five.height(it.value) })
        assertEquals(listOf(0, 1, 3, 4), listOf(0f, 0.3f, 0.7f, 1f).map(five::nearest))
        val one = graph(12)
        assertEquals(0.5f, one.along(0))
        assertEquals(0, one.nearest(1f))
    }

    @Test fun `a place along the graph is found again from where it's drawn`() {
        val plot = GraphPlot(1000f, 600f, 60f, 2f)
        for (along in listOf(0f, 0.4f, 1f)) assertEquals(along, plot.along(plot.x(along)), 0.001f)
        assertEquals(0f, plot.along(-50f))
        assertEquals(1f, plot.along(5000f))
    }
}
