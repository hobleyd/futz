package au.com.sharpblue.futz.games.sudoku

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*

/** How a cell is drawn: what's behind it, its digit, and its pencil marks. */
class CellLook(
    val background: Color = Color.Transparent, val value: Int = 0, val color: Color = Chalk.white, val weight: FontWeight = FontWeight.Bold,
    val notes: List<Note> = emptyList(),
) {
    class Note(val digit: Int, val color: Color, val weight: FontWeight, val struck: Boolean = false)
}

/** 81 cells and the lines round them, as big as fits. */
@Composable
fun ChalkBoard(modifier: Modifier = Modifier, noteSize: Float = 0.74f, look: (Int) -> CellLook) {
    val measurer = rememberTextMeasurer(64)
    Canvas(modifier.aspectRatio(1f)) {
        val unit = size.width / 9
        for (i in 0 until 81) {
            val cell = look(i)
            val at = Offset(i % 9 * unit, i / 9 * unit)
            if (cell.background.alpha > 0) drawRect(cell.background, at, Size(unit, unit))
            if (cell.value != 0) {
                text(measurer, "${cell.value}", at + Offset(unit / 2, unit / 2), unit * 0.62f, cell.color, Fonts.blackboard, cell.weight)
            }
            val third = unit / 3
            for (note in cell.notes) {
                val center = at + Offset(((note.digit - 1) % 3 + 0.5f) * third, ((note.digit - 1) / 3 + 0.5f) * third)
                text(measurer, "${note.digit}", center, third * noteSize, note.color, Fonts.blackboard, note.weight)
                if (note.struck) drawLine(note.color, center - Offset(third * 0.4f, 0f), center + Offset(third * 0.4f, 0f), 1.3f * density)
            }
        }
        chalkStroke(chalkGrid(thick = false), Chalk.white.a(0.45f), 0.6f * density)
        chalkStroke(chalkGrid(thick = true), width = 2.2f * density)
    }
}

/**
 * A board to play on: digits, pencil marks, and highlights for the selected
 * cell, its row, column and box, every cell with the same digit, clashes, and
 * whatever a hint points at. Used for play and for typing a puzzle in.
 */
@Composable
fun BoardView(cells: List<SudokuCell>, selected: Int?, modifier: Modifier = Modifier, focusDigit: Int? = null, hintCells: Set<Int> = emptySet(), onTap: (Int) -> Unit) {
    fun behind(i: Int): Color = when {
        selected == i -> Chalk.yellow.a(0.3f)
        i in hintCells -> Chalk.orange.a(0.3f)
        focusDigit != null && cells[i].value == focusDigit -> Chalk.blue.a(0.2f)
        selected != null && sees(selected, i) -> Chalk.white.a(0.07f)
        else -> Color.Transparent
    }
    Box(modifier.aspectRatio(1f)) {
        ChalkBoard { i ->
            val c = cells[i]
            // Givens in white chalk; yours in blue.
            val color = if (c.conflict) Chalk.red else if (c.given) Chalk.white else Chalk.blue
            CellLook(behind(i), c.value, color, if (c.given) FontWeight.Bold else FontWeight.Normal,
                if (c.value != 0) emptyList() else c.notes.map { d ->
                    if (d == focusDigit) CellLook.Note(d, Chalk.yellow, FontWeight.Bold) else CellLook.Note(d, Chalk.white.a(0.6f), FontWeight.Light)
                })
        }
        Column(Modifier.matchParentSize()) {
            for (row in 0 until 9) Row(Modifier.weight(1f)) {
                for (col in 0 until 9) {
                    val i = row * 9 + col
                    Box(Modifier.weight(1f).fillMaxHeight().clickable(null, null) { onTap(i) }.semantics {
                        contentDescription = label(i, cells[i])
                        this.selected = selected == i
                        role = Role.Button
                    })
                }
            }
        }
    }
}

private fun label(i: Int, c: SudokuCell): String {
    val place = "Row ${i / 9 + 1}, column ${i % 9 + 1}"
    return when {
        c.value != 0 -> "$place, ${c.value}${if (c.given) ", given" else ""}${if (c.conflict) ", clashes" else ""}"
        c.notes.isNotEmpty() -> "$place, notes ${c.notes.joinToString(" ")}"
        else -> "$place, empty"
    }
}

/**
 * Digits 1–9 in a row (or three rows of three, if `square`), each showing how
 * many are left to place. A key sinks and brightens while it's held, as if
 * rubbed, with a tap you can feel.
 */
@Composable
fun NumberPad(remaining: List<Int>? = null, notesMode: Boolean = false, square: Boolean = false, onDigit: (Int) -> Unit) {
    val view = LocalView.current
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        for (keys in (1..9).chunked(if (square) 3 else 9)) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (d in keys) {
                val left = remaining?.get(d - 1)
                val shape = RoundedCornerShape(10.dp)
                val source = remember { MutableInteractionSource() }
                val pressed by source.collectIsPressedAsState()
                Column(Modifier.weight(1f).height(if (square) 76.dp else 58.dp)
                    .graphicsLayer { (if (pressed) 0.9f else 1f).let { scaleX = it; scaleY = it } }
                    .alpha(if (left == 0) 0.35f else 1f)
                    .background(Chalk.white.a(if (pressed) 0.22f else 0.07f), shape).border(1.dp, Chalk.white.a(0.28f), shape)
                    .clickable(source, null) { view.buzz(Buzz.Light); onDigit(d) }
                    .clearAndSetSemantics {
                        contentDescription = (if (notesMode) "Note $d" else "$d") + (left?.let { ", $it left" } ?: "")
                        role = Role.Button
                        this.onClickOf { onDigit(d) }
                    }, Arrangement.Center, Alignment.CenterHorizontally) {
                    Chalked("$d", if (notesMode) 21 else 28, if (notesMode) Chalk.yellow else Chalk.white, if (notesMode) FontWeight.Light else FontWeight.Bold)
                    left?.let { Chalked(if (it > 0) "$it" else "✓", 11, Chalk.white.a(0.6f), FontWeight.Light) }
                }
            }
        }
    }
}

private fun androidx.compose.ui.semantics.SemanticsPropertyReceiver.onClickOf(action: () -> Unit) {
    this[androidx.compose.ui.semantics.SemanticsActions.OnClick] = androidx.compose.ui.semantics.AccessibilityAction(null) { action(); true }
}
