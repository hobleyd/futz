package au.com.sharpblue.futz.match

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import au.com.sharpblue.futz.core.a
import au.com.sharpblue.futz.core.hexagon
import au.com.sharpblue.futz.games.blocks.BlocksGame
import au.com.sharpblue.futz.games.blocks.ToyBox
import au.com.sharpblue.futz.games.hexes.Gem
import au.com.sharpblue.futz.games.hexes.HexesGame
import au.com.sharpblue.futz.games.lab.Lab
import au.com.sharpblue.futz.games.lab.LabGame
import au.com.sharpblue.futz.games.lab.Reagent
import au.com.sharpblue.futz.games.sudoku.Chalk
import au.com.sharpblue.futz.games.sudoku.SudokuGame
import kotlinx.serialization.Serializable
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * The other player's board, as much as the match bar shows in miniature.
 * Sudoku sends where the digits are, not what they are: seeing which squares
 * the other player has filled is fair, copying their answers isn't.
 */
@Serializable(with = MatchBoard.Kinds::class)
sealed interface MatchBoard {
    /** Each square: 0 empty, 1 given, 2 filled in, 3 filled in and clashing. */
    @Serializable data class Sudoku(val cells: List<Int>) : MatchBoard
    /** Each flask's layers, bottom first, and which are sealed. */
    @Serializable data class Flasks(val flasks: List<List<Int>>, val capacity: Int, val sealed: List<Boolean>) : MatchBoard
    /** Each cell's place (`[q, r]`, axial) and its tiles, bottom first. */
    @Serializable data class Hexes(val cells: List<List<Int>>, val stacks: List<List<Int>>) : MatchBoard
    /** The tray, row by row: each square's kind of block, or null. */
    @Serializable data class Blocks(val size: Int, val board: List<Int?>) : MatchBoard

    object Kinds : SwiftEnum<MatchBoard>("MatchBoard", {
        listOf(
            Case("sudoku", Sudoku::class, Sudoku.serializer()),
            Case("lab", Flasks::class, Flasks.serializer()),
            Case("hexes", Hexes::class, Hexes.serializer()),
            Case("blocks", Blocks::class, Blocks.serializer()),
        )
    })

    companion object {
        fun of(game: SudokuGame) = Sudoku(game.cells.map { if (it.given) 1 else if (it.value == 0) 0 else if (it.conflict) 3 else 2 })
        fun of(game: LabGame) = Flasks(game.flasks, game.capacity, game.complete)
        fun of(game: HexesGame) = Hexes(game.cells, game.stacks)
        fun of(game: BlocksGame) = Blocks(game.size, game.board)
    }
}

private fun flaskRows(count: Int) = if (count > 7) 2 else 1

/** How far a honeycomb goes, a cell's width apart. */
private class HexExtent(private val cells: List<List<Int>>) {
    private fun x(c: List<Int>) = c[0] + c[1] / 2f
    private fun y(c: List<Int>) = c[1] * sqrt(3f) / 2
    private val left = cells.minOf(::x)
    private val top = cells.minOf(::y)
    val width = cells.maxOf(::x) - left + 1
    val height = cells.maxOf(::y) - top + 2 / sqrt(3f)

    /** A cell's middle, from the top left. */
    fun center(i: Int) = Offset(x(cells[i]) - left + 0.5f, y(cells[i]) - top + 1 / sqrt(3f))
}

/** Width over height, to lay it out. */
private val MatchBoard.aspect: Float get() = when (this) {
    is MatchBoard.Sudoku, is MatchBoard.Blocks -> 1f
    is MatchBoard.Flasks -> flaskRows(flasks.size).let { rows -> max(1, (flasks.size + rows - 1) / rows) * 0.42f / (rows * 1.25f) }
    is MatchBoard.Hexes -> if (cells.isEmpty()) 1f else HexExtent(cells).let { it.width / it.height }
}

/** A board drawn small: no symbols or digits, just the colours, in each game's own palette. */
@Composable
fun MiniBoard(board: MatchBoard, modifier: Modifier = Modifier) = Box(modifier, Alignment.Center) {
    Canvas(Modifier.aspectRatio(board.aspect)) {
        when (board) {
            is MatchBoard.Sudoku -> sudoku(board)
            is MatchBoard.Flasks -> flasks(board)
            is MatchBoard.Hexes -> hexes(board)
            is MatchBoard.Blocks -> blocks(board)
        }
    }
}

private fun DrawScope.sudoku(board: MatchBoard.Sudoku) {
    val side = min(size.width, size.height) / 9
    board.cells.forEachIndexed { i, cell ->
        val color = when (cell) {
            1 -> Chalk.white.a(0.4f)
            2 -> Chalk.yellow
            3 -> Color.Red
            else -> Color.White.a(0.06f)
        }
        drawRoundRect(color, Offset((i % 9 + 0.08f) * side, (i / 9 + 0.08f) * side), Size(side * 0.84f, side * 0.84f), CornerRadius(side * 0.15f))
    }
    for (k in 1..2) {
        val at = k * 3 * side
        drawLine(Color.White.a(0.5f), Offset(at, 0f), Offset(at, side * 9), density)
        drawLine(Color.White.a(0.5f), Offset(0f, at), Offset(side * 9, at), density)
    }
}

private fun DrawScope.flasks(board: MatchBoard.Flasks) {
    val rows = flaskRows(board.flasks.size)
    val perRow = max(1, (board.flasks.size + rows - 1) / rows)
    val slot = Size(size.width / perRow, size.height / rows)
    val tube = Size(slot.width * 0.7f, slot.height * 0.88f)
    val layer = tube.height / max(1, board.capacity)
    board.flasks.forEachIndexed { i, flask ->
        val at = Offset(i % perRow * slot.width + (slot.width - tube.width) / 2, i / perRow * slot.height + (slot.height - tube.height) / 2)
        val glass = Path().apply { addRoundRect(RoundRect(Rect(at, tube), CornerRadius(tube.width / 2))) }
        clipPath(glass) {
            flask.forEachIndexed { k, reagent ->
                drawRect(Reagent.of(reagent).color, Offset(at.x, at.y + tube.height - (k + 1) * layer), Size(tube.width, layer + 0.5f))
            }
        }
        val done = board.sealed.getOrNull(i) == true
        drawPath(glass, if (done) Lab.glow else Color.White.a(0.45f), style = Stroke((if (done) 1.5f else 0.75f) * density))
    }
}

private fun DrawScope.hexes(board: MatchBoard.Hexes) {
    if (board.cells.isEmpty()) return
    val extent = HexExtent(board.cells)
    // A cell's width, so the board fits.
    val unit = min(size.width / extent.width, size.height / extent.height)
    val corner = Offset((size.width - extent.width * unit) / 2, (size.height - extent.height * unit) / 2)
    for (i in board.cells.indices) {
        val hex = hexagon(corner + extent.center(i) * unit, Size(unit, unit * 2 / sqrt(3f)) * 0.9f)
        val stack = board.stacks.getOrNull(i).orEmpty()
        // Taller stacks, brighter: a cell's height at a glance.
        if (stack.isNotEmpty()) drawPath(hex, Gem.of(stack.last()).color.a(0.55f + 0.45f * min(1f, stack.size / 6f)))
        else drawPath(hex, Color.White.a(0.25f), style = Stroke(0.75f * density))
    }
}

private fun DrawScope.blocks(board: MatchBoard.Blocks) {
    val n = max(1, board.size)
    val side = min(size.width, size.height) / n
    drawRoundRect(ToyBox.mapleDark.a(0.5f), size = Size(side * n, side * n), cornerRadius = CornerRadius(side * 0.3f))
    board.board.forEachIndexed { i, kind ->
        if (kind != null) drawRoundRect(ToyBox.paint(kind), Offset((i % n + 0.06f) * side, (i / n + 0.06f) * side), Size(side * 0.88f, side * 0.88f), CornerRadius(side * 0.2f))
    }
}
