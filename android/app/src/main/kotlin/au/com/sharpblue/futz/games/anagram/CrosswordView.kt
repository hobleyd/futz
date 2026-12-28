package au.com.sharpblue.futz.games.anagram

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.scaleIn
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.Fixed
import au.com.sharpblue.futz.core.a

/**
 * What's in a cell: its letter once a word through it is shown, and whether
 * that's because it was found.
 */
private data class CrosswordCell(
    val letter: Char? = null, val found: Boolean = false,
    /** The words through it that are shown, the one just found first. */
    val words: List<String> = emptyList(),
    val lit: Boolean = false,
    /** Shown for points, not found. */
    val bought: Boolean = false,
    /** In a match, found by the other player. */
    val taken: Boolean = false,
    /** What showing its letter would cost. */
    val cost: Int = 0,
)

private fun cells(grid: AnagramGame.Grid, highlight: String?): Map<Int, CrosswordCell> {
    val cells = HashMap<Int, CrosswordCell>()
    val known = grid.knownSquares
    for (entry in grid.entries) {
        val blanks = grid.blanks(entry, known)
        entry.cells.forEachIndexed { k, (row, col) ->
            val key = row * grid.cols + col
            var cell = cells[key] ?: CrosswordCell()
            cell = cell.copy(cost = cell.cost + blanks)
            entry.word?.let { word ->
                val found = cell.found || entry.found
                // A square both players' words cross is theirs only if
                // nothing of this player's goes through it.
                cell = cell.copy(letter = word[k].uppercaseChar(), found = found, taken = (cell.taken || entry.taken) && !found,
                    words = if (word == highlight) listOf(word) + cell.words else cell.words + word, lit = cell.lit || word == highlight)
            }
            cells[key] = cell
        }
    }
    for (shown in grid.shown) {
        val key = shown.row * grid.cols + shown.col
        val cell = cells[key]?.takeIf { it.letter == null } ?: continue
        cells[key] = cell.copy(letter = shown.letter.uppercase().first(), bought = true)
    }
    return cells
}

/**
 * The puzzle's crossword: a tile per letter, blank until a word through it is
 * found (or shown). Scales to fit the space it's given. Tap a letter of a word
 * you've found for its definition, or, while `picking`, a blank square to see
 * its letter. `highlight` is the word just found, to light up.
 */
@Composable
fun CrosswordView(
    grid: AnagramGame.Grid, highlight: String?, picking: Boolean, largest: Float, modifier: Modifier = Modifier,
    onDefine: (String) -> Unit, onPick: (Int, Int) -> Unit,
) = BoxWithConstraints(modifier.fillMaxWidth(), Alignment.TopCenter) {
    val size = minOf(maxWidth.value / maxOf(grid.cols, 1), maxHeight.value / maxOf(grid.rows, 1), largest)
    val cells = remember(grid, highlight) { cells(grid, highlight) }
    Box(Modifier.size((size * grid.cols).dp, (size * grid.rows).dp).clearAndSetSemantics {
        val words = grid.entries.mapNotNull { it.word?.uppercase() }
        contentDescription = "Crossword, ${grid.entries.count { it.found }} of ${grid.entries.size} words found" +
            if (words.isEmpty()) "" else ": ${words.joinToString()}"
    }) {
        for ((at, cell) in cells) key(at) {
            val (row, col) = at / grid.cols to at % grid.cols
            val canPick = picking && cell.letter == null
            CellTile(cell, size, canPick, Modifier.offset((col * size).dp, (row * size).dp)
                .clickable(null, null, canPick || (!picking && cell.words.isNotEmpty())) {
                    if (canPick) onPick(row, col) else cell.words.firstOrNull()?.let(onDefine)
                })
        }
    }
}

@Composable
private fun CellTile(cell: CrosswordCell, size: Float, canPick: Boolean, modifier: Modifier) {
    val fill by animateColorAsState(
        if (cell.lit) Library.brightGilt.a(0.55f) else if (canPick) Library.brightGilt.a(0.22f) else Library.paper, tween(250), label = "fill")
    Box(modifier.size(size.dp).padding(maxOf(1f, size * 0.05f).dp).drawBehind {
        val corner = CornerRadius(size * 0.12f * density)
        drawRoundRect(fill, cornerRadius = corner)
        if (canPick) {
            val dashes = PathEffect.dashPathEffect(floatArrayOf(3 * density, 2 * density))
            drawRoundRect(Library.gilt, cornerRadius = corner, style = Stroke(1.25f * density, pathEffect = dashes))
        } else {
            drawRoundRect(Library.faded.a(0.45f), cornerRadius = corner, style = Stroke(0.75f * density))
        }
    }, Alignment.Center) {
        Fixed {
            val letter = cell.letter
            if (letter == null) {
                if (canPick) Serif("−${cell.cost}", size * 0.34f, Library.mahogany.a(0.75f), bold = true, maxLines = 1, shrink = 0.6f)
            } else {
                // One that was there when the screen opened doesn't pop in.
                val opened = LocalSettled.current
                val shown = remember { MutableTransitionState(!opened).apply { targetState = true } }
                val color: Color = if (cell.bought) Library.gilt else if (cell.found) Library.ink else if (cell.taken) Library.rival else Library.stamp
                AnimatedVisibility(shown, enter = scaleIn(spring(0.6f, 400f), 0.4f) + fadeIn()) {
                    Serif("$letter", size * 0.62f, color, bold = true, italic = cell.bought)
                }
            }
        }
    }
}

/** Whether the crossword's been on screen a moment, so a letter that appears is new. */
val LocalSettled = compositionLocalOf { false }
