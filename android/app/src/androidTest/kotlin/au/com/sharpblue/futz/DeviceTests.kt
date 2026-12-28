package au.com.sharpblue.futz

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import au.com.sharpblue.futz.games.sudoku.PuzzleScanner
import au.com.sharpblue.futz.match.NsdFinder
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

/** Reading a photo of a printed puzzle, with the phone's own text recognition. */
@RunWith(AndroidJUnit4::class)
class PuzzleScannerPhotoTest {
    /** Every cell, at a few angles and in a newspaper's sort of type. */
    @Test fun readsPrintedPuzzles() = runBlocking {
        val puzzles = listOf(
            "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79",
            "..69..5.19.4.6.2...7...3.9.6...5...92..4.9..75...8...6.4.6...8...3.7.9.56.5..81..",
        )
        val wrong = mutableListOf<String>()
        for ((p, puzzle) in puzzles.withIndex()) for (type in listOf(Typeface.SANS_SERIF, Typeface.SERIF)) for (angle in listOf(-3f, 0f, 2f)) {
            val result = PuzzleScanner.scan(page(puzzle, angle, type))
            val name = "puzzle $p, ${if (type == Typeface.SERIF) "serif" else "sans"} at $angle"
            assertTrue(name, result.foundGrid)
            puzzle.forEachIndexed { i, c ->
                val digit = c.digitToIntOrNull() ?: 0
                if (result.values[i] != digit) wrong += "$name: r${i / 9 + 1}c${i % 9 + 1} is $digit, read ${result.values[i]}"
            }
        }
        assertTrue(wrong.joinToString("\n"), wrong.isEmpty())
    }

    @Test fun aPageWithoutAPuzzleHasNoGrid() = runBlocking {
        assertFalse(PuzzleScanner.scan(Bitmap.createBitmap(800, 1000, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.WHITE) }).foundGrid)
    }

    /** A puzzle printed on a page, with a heading and a margin, photographed at a slight angle. */
    private fun page(puzzle: String, angle: Float, type: Typeface): Bitmap = Bitmap.createBitmap(1200, 1500, Bitmap.Config.ARGB_8888).also { page ->
        val ink = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK; typeface = type; textSize = 48f }
        Canvas(page).run {
            drawColor(Color.rgb(237, 237, 237))
            drawText("SUDOKU No. 412 — Medium", 160f, 160f, ink)
            translate(600f, 830f)
            rotate(angle)
            translate(-450f, -450f)
            drawRect(0f, 0f, 900f, 900f, Paint().apply { color = Color.WHITE })
            for (k in 0..9) {
                ink.strokeWidth = if (k % 3 == 0) 6f else 1.5f
                drawLine(k * 100f, 0f, k * 100f, 900f, ink)
                drawLine(0f, k * 100f, 900f, k * 100f, ink)
            }
            ink.textSize = 64f
            ink.textAlign = Paint.Align.CENTER
            puzzle.forEachIndexed { i, c -> if (c != '.') drawText("$c", i % 9 * 100 + 50f, i / 9 * 100 + 73f, ink) }
        }
    }
}

/** Phones finding each other through Android's own Bonjour: two finders on one phone. */
@RunWith(AndroidJUnit4::class)
class NsdFinderTest {
    @Test fun findsAPhoneTillItsBusy() = runBlocking {
        val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        withContext(Dispatchers.Main) {
            val (ada, bea) = NsdFinder(context, scope) to NsdFinder(context, scope)
            val name = "Ada’s phone~0badf00d"
            var nearby = emptyList<String>()
            suspend fun until(what: String, test: () -> Boolean) {
                repeat(300) { if (test()) return else delay(100) }
                fail("never: $what ($nearby)")
            }
            try {
                ada.advertise(name, 45678, false)
                bea.browse({ nearby = it }) { fail("couldn't look") }
                until("found") { name in nearby }
                val places = bea.locate(name)
                assertTrue("$places", places.isNotEmpty() && places.all { it.port == 45678 })
                ada.advertise(name, 45678, true)
                until("busy") { name !in nearby }
                assertTrue("still there to reconnect to", bea.locate(name).isNotEmpty())
                ada.advertise(name, 45679, false)
                until("back") { name in nearby }
                assertEquals("at its new port", 45679, bea.locate(name).first().port)
                ada.hide()
                until("gone") { name !in nearby }
            } finally {
                ada.hide()
                bea.stopBrowsing()
                delay(500)
                scope.cancel()
            }
        }
    }
}
