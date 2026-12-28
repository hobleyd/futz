package au.com.sharpblue.futz.games.sudoku

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.net.Uri
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.IOException
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Reads a Sudoku's givens from a photo: finds the grid, straightens it, and
 * reads the digit in each cell. It's a first draft for the person to check
 * against the paper, not something to trust blindly.
 */
object PuzzleScanner {
    class Result(
        /** 81 cells, 0 where nothing was read. */
        val values: List<Int>,
        /** The straightened grid (or the whole photo if no grid was found), to compare the board against. */
        val grid: Bitmap,
        val foundGrid: Boolean,
    ) {
        val clues: Int get() = values.count { it != 0 }
    }

    /** A character that was read, with where it sits on the straightened grid (0 to 1, from the top left). */
    data class Glyph(val char: Char, val x: Float, val y: Float, val height: Float)

    suspend fun scan(context: Context, photo: Uri): Result = withContext(Dispatchers.Default) {
        val bitmap = try {
            // The right way up, and scaled down: a phone's photo is far bigger than reading it needs.
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, photo)) { decoder, info, _ ->
                val scale = min(1f, 2000f / max(info.size.width, info.size.height))
                decoder.setTargetSize(max(1, (info.size.width * scale).roundToInt()), max(1, (info.size.height * scale).roundToInt()))
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
        } catch (_: IOException) {
            throw IllegalArgumentException("Couldn't read that photo.")
        }
        scan(bitmap)
    }

    suspend fun scan(photo: Bitmap): Result = withContext(Dispatchers.Default) {
        val straight = straighten(photo)
        val grid = straight ?: photo
        val values = place(glyphs(grid)).toMutableList()
        // It misses some digits standing alone, and which ones depends on
        // their size. So wherever there's ink but nothing was read, look
        // again on a copy with the grid lines gone, at up to three sizes.
        val ink = InkMap(grid)
        for (unit in listOf(140, 100, 60)) {
            val unread = values.indices.filter { values[it] == 0 && ink.hasInk(it) }
            if (unread.isEmpty()) break
            val again = place(glyphs(withoutLines(grid, unit)))
            for (i in unread) values[i] = again[i]
        }
        Result(values, grid, straight != null)
    }

    /** The largest squarish grid in the photo, corrected for perspective; null if there isn't one (it's cropped to the grid already, say). */
    private fun straighten(photo: Bitmap): Bitmap? {
        val scale = min(1f, 900f / max(photo.width, photo.height))
        val (w, h) = (photo.width * scale).toInt() to (photo.height * scale).toInt()
        if (w < 90 || h < 90) return null
        val corners = GridFinder(grey(photo, w, h), w, h).corners() ?: return null
        val from = FloatArray(8) { corners[it] * if (it % 2 == 0) photo.width / w.toFloat() else photo.height / h.toFloat() }
        fun side(a: Int, b: Int) = hypot(from[a * 2] - from[b * 2], from[a * 2 + 1] - from[b * 2 + 1])
        val size = maxOf(side(0, 1), side(1, 2), side(2, 3), side(3, 0)).coerceIn(450f, 2000f)
        val turn = Matrix()
        if (!turn.setPolyToPoly(from, 0, floatArrayOf(0f, 0f, size, 0f, size, size, 0f, size), 0, 4)) return null
        return drawn(size.toInt(), size.toInt()) { drawBitmap(photo, turn, smooth) }
    }

    /** Every character read on the grid. */
    private fun glyphs(grid: Bitmap): List<Glyph> {
        val reader = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        val text = reader.use { Tasks.await(it.process(InputImage.fromBitmap(grid, 0))) }
        val (w, h) = grid.width.toFloat() to grid.height.toFloat()
        return text.textBlocks.asSequence().flatMap { it.lines }.flatMap { it.elements }.flatMap { it.symbols }.mapNotNull { symbol ->
            val box = symbol.boundingBox ?: return@mapNotNull null
            symbol.text.firstOrNull()?.let { Glyph(if (abs(symbol.angle) > 90) turnedOver(it) else it, box.exactCenterX() / w, box.exactCenterY() / h, box.height() / h) }
        }.toList()
    }

    /**
     * What a character read upside down really is. A 6 or 9 makes sense
     * either way up, so now and then one's taken to be upside down. The
     * grid's upright, so that's wrong.
     */
    fun turnedOver(c: Char): Char = when (c) {
        '6', 'b' -> '9'
        '9', 'g', 'q' -> '6'
        else -> c
    }

    /** The grid redrawn with cells `unit` across, each cropped inside its lines and set on white. */
    private fun withoutLines(grid: Bitmap, unit: Int): Bitmap = drawn(unit * 9, unit * 9) {
        val (w, h) = grid.width / 9f to grid.height / 9f
        for (i in 0 until 81) {
            val (col, row) = i % 9 to i / 9
            val crop = Rect(((col + 0.12f) * w).toInt(), ((row + 0.12f) * h).toInt(), ((col + 0.88f) * w).toInt(), ((row + 0.88f) * h).toInt())
            drawBitmap(grid, crop, RectF((col + 0.1f) * unit, (row + 0.1f) * unit, (col + 0.9f) * unit, (row + 0.9f) * unit), smooth)
        }
    }

    private val smooth get() = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)

    private inline fun drawn(width: Int, height: Int, draw: Canvas.() -> Unit): Bitmap =
        Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also { Canvas(it).apply { drawColor(Color.WHITE); draw() } }

    /** How light each pixel is, 0 to 255, with the image drawn `w` by `h`. */
    private fun grey(image: Bitmap, w: Int, h: Int): IntArray {
        // Halved till it's near the size, as drawing it far smaller in one go skips pixels.
        var small = image
        while (small.width > w * 2 && small.height > h * 2) small = Bitmap.createScaledBitmap(small, small.width / 2, small.height / 2, true)
        val pixels = IntArray(w * h)
        drawn(w, h) { drawBitmap(small, null, Rect(0, 0, w, h), smooth) }.getPixels(pixels, 0, w, 0, 0, w, h)
        for (i in pixels.indices) pixels[i] = pixels[i].let { (Color.red(it) * 30 + Color.green(it) * 59 + Color.blue(it) * 11) / 100 }
        return pixels
    }

    // MARK: Placing what was read

    /**
     * Puts each digit read into the cell its center falls in. Letters that
     * are often misreadings of digits count as those digits, except a thin
     * stroke next to a grid line, which is more likely the line itself.
     */
    fun place(glyphs: List<Glyph>): List<Int> {
        val values = MutableList(81) { 0 }
        for (g in glyphs) {
            // A character taller than a cell and a half isn't a cell's digit.
            if (g.height >= 1.5f / 9 || g.x !in 0f..1f || g.y !in 0f..1f) continue
            val (fx, fy) = g.x * 9 to g.y * 9
            val (col, row) = min(8, fx.toInt()) to min(8, fy.toInt())
            val nearEdge = min(fx - col, col + 1 - fx) < 0.18f
            val i = row * 9 + col
            if (values[i] == 0) values[i] = digit(g.char, nearEdge) ?: 0
        }
        return values
    }

    private fun digit(c: Char, nearEdge: Boolean): Int? = when (c) {
        in '1'..'9' -> c - '0'
        'I', 'l', '|', 'i' -> if (nearEdge) null else 1
        'Z', 'z' -> 2
        'S', 's' -> 5
        'b' -> 6
        'B' -> 8
        'g', 'q' -> 9
        else -> null
    }

    /** The grid in grey, small, to tell which cells have something written in them. */
    private class InkMap(image: Bitmap) {
        private val unit = 40
        private val pixels = grey(image, unit * 9, unit * 9)
        // Most of a Sudoku is blank paper, so the median is the paper.
        private val threshold = pixels.sortedArray()[pixels.size / 2] * 0.6

        /** Dark pixels in the middle of the cell, clear of its grid lines. */
        fun hasInk(cell: Int): Boolean {
            val (x0, y0) = cell % 9 * unit + unit / 4 to cell / 9 * unit + unit / 4
            var dark = 0
            for (y in y0 until y0 + unit / 2) for (x in x0 until x0 + unit / 2) if (pixels[y * unit * 9 + x] < threshold) dark += 1
            return dark / (unit * unit / 4.0) > 0.04
        }
    }
}

/**
 * Finds a Sudoku's grid in a photo (its pixels' lightness, 0 to 255): its
 * lines are all joined up, so it's the biggest squarish shape of dark pixels
 * that touch, with dark all the way round its edge.
 */
class GridFinder(private val grey: IntArray, private val w: Int, private val h: Int) {
    /** The grid's corners as x, y pairs, clockwise from the top left; null if there's no grid. */
    fun corners(): FloatArray? {
        val dark = darkerThanAround()
        val shape = IntArray(w * h)
        val queue = IntArray(w * h)
        var best: FloatArray? = null
        var bestArea = 0f
        var number = 0
        for (start in dark.indices) {
            if (!dark[start] || shape[start] != 0) continue
            number += 1
            shape[start] = number
            var (head, tail) = 0 to 1
            queue[0] = start
            // The corners are the pixels furthest out along each diagonal.
            val far = intArrayOf(start, start, start, start)
            val reach = IntArray(4) { Int.MIN_VALUE }
            while (head < tail) {
                val at = queue[head++]
                val (x, y) = at % w to at / w
                for ((i, out) in intArrayOf(-x - y, x - y, x + y, y - x).withIndex()) if (out > reach[i]) {
                    reach[i] = out
                    far[i] = at
                }
                for (ny in max(0, y - 1)..min(h - 1, y + 1)) for (nx in max(0, x - 1)..min(w - 1, x + 1)) {
                    val next = ny * w + nx
                    if (dark[next] && shape[next] == 0) {
                        shape[next] = number
                        queue[tail++] = next
                    }
                }
            }
            val corners = FloatArray(8) { (if (it % 2 == 0) far[it / 2] % w else far[it / 2] / w).toFloat() }
            val area = area(corners)
            if (area > bestArea && isSquarish(corners) && edged(corners, shape, number)) {
                best = corners
                bestArea = area
            }
        }
        return best
    }

    /** Which pixels are darker than those around them, which copes with a shadow across the page. */
    private fun darkerThanAround(): BooleanArray {
        val sums = LongArray((w + 1) * (h + 1))
        for (y in 0 until h) {
            var row = 0L
            for (x in 0 until w) {
                row += grey[y * w + x]
                sums[(y + 1) * (w + 1) + x + 1] = sums[y * (w + 1) + x + 1] + row
            }
        }
        val r = max(w, h) / 40
        return BooleanArray(w * h) {
            val (x, y) = it % w to it / w
            val (x0, y0, x1, y1) = listOf(max(0, x - r), max(0, y - r), min(w, x + r + 1), min(h, y + r + 1))
            val sum = sums[y1 * (w + 1) + x1] - sums[y0 * (w + 1) + x1] - sums[y1 * (w + 1) + x0] + sums[y0 * (w + 1) + x0]
            grey[it] * (x1 - x0).toLong() * (y1 - y0) < sum * 0.88
        }
    }

    private fun area(c: FloatArray): Float =
        (0..3).sumOf { val n = (it + 1) % 4; (c[it * 2] * c[n * 2 + 1] - c[n * 2] * c[it * 2 + 1]).toDouble() }.toFloat() / 2

    private fun sides(c: FloatArray) = (0..3).map { val n = (it + 1) % 4; hypot(c[it * 2] - c[n * 2], c[it * 2 + 1] - c[n * 2 + 1]) }

    /** A 3×3 box is a third of the grid's width, so it can't be big enough when the photo's mostly grid. */
    private fun isSquarish(c: FloatArray): Boolean = sides(c).let { it.min() > 0.4f * min(w, h) && it.min() / it.max() > 0.7f }

    /** Whether the shape runs along nearly all of each side, allowing for the page being curved a little. */
    private fun edged(c: FloatArray, shape: IntArray, number: Int): Boolean {
        val give = max(3, min(w, h) / 60)
        return (0..3).all { side ->
            val n = (side + 1) % 4
            val (dx, dy) = c[n * 2] - c[side * 2] to c[n * 2 + 1] - c[side * 2 + 1]
            val across = kotlin.math.abs(dx) > kotlin.math.abs(dy)
            val steps = 60
            (0..steps).count { i ->
                val x = (c[side * 2] + dx * i / steps).toInt()
                val y = (c[side * 2 + 1] + dy * i / steps).toInt()
                (-give..give).any { off ->
                    val (px, py) = if (across) x to y + off else x + off to y
                    px in 0 until w && py in 0 until h && shape[py * w + px] == number
                }
            } > steps * 0.85
        }
    }
}
