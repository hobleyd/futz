package au.com.sharpblue.futz.games.sudoku

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import kotlinx.coroutines.CancellationException

/** One rule explained, opened from the rule list. */
@Composable
fun RuleScreen(rule: RuleInfo, service: SudokuService, onBack: () -> Unit) =
    BlackboardScreen({ Chalked(rule.name, 18, weight = FontWeight.Bold, maxLines = 1) }, onBack) { ScrollingPage { RuleView(rule, service) } }

/** A rule explained in a sheet, for looking it up mid-puzzle without leaving it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RuleSheet(rule: RuleInfo, service: SudokuService, onDismiss: () -> Unit) =
    ModalBottomSheet(onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = Chalk.slate, contentColor = Chalk.white) {
        Chalked(rule.name, 20, weight = FontWeight.Bold, modifier = Modifier.align(Alignment.CenterHorizontally))
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState())) { RuleView(rule, service) }
    }

/** What to look for, a worked example on a board, and how it works. */
@Composable
private fun RuleView(rule: RuleInfo, service: SudokuService) {
    var example by remember(rule.id) { mutableStateOf<RuleExample?>(null) }
    var failed by remember(rule.id) { mutableStateOf(false) }
    LaunchedEffect(rule.id) {
        try {
            example = service.example(rule.id)
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            failed = true
        }
    }
    Comfortable(620.dp) {
        Column(Modifier.fillMaxWidth().padding(16.dp), Arrangement.spacedBy(16.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Chalked(rule.tierName.uppercase(), 13, Chalk.yellow, FontWeight.Bold, tracking = 1.5)
                Chalked(rule.summary, 21, weight = FontWeight.Bold)
            }
            val shown = example
            if (shown != null) {
                ExampleBoard(shown, Modifier.clearAndSetSemantics { contentDescription = "Example board. ${shown.caption}" })
                ExampleLegend(shown.step)
                Chalked(shown.caption, 15, Chalk.white.a(0.65f), FontWeight.Light, Modifier.clearAndSetSemantics {})
            } else if (!failed) {
                Box(Modifier.fillMaxWidth().aspectRatio(1f), Alignment.Center) { CircularProgressIndicator(color = Chalk.yellow) }
            }
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Chalked("How it works", 18, Chalk.yellow, FontWeight.Bold)
                Chalked(rule.explanation, 16, Chalk.white.a(0.92f))
            }
        }
    }
}

/**
 * The example's board: the houses the rule looks in shaded, the pattern's
 * cells in orange, digits it places in green, and candidates it crosses off
 * struck through in red. Givens of the digit the pattern is about are tinted
 * too, as they're often why it can only go where it does.
 */
@Composable
private fun ExampleBoard(example: RuleExample, modifier: Modifier) {
    val step = example.step
    val pattern = step.cells.toSet()
    val placed = step.placements.associate { it[0] to it[1] }
    val crossed = step.eliminations.toSet()
    val houses = step.houses.flatMap(::cellsOf).toSet()
    ChalkBoard(modifier, noteSize = 0.78f) { i ->
        val c = example.cells[i]
        val behind = when {
            i in pattern || i in placed -> Chalk.orange.a(0.3f)
            crossed.any { it[0] == i } -> Chalk.red.a(0.14f)
            c.value != 0 && c.value in step.digits -> Chalk.blue.a(0.22f)
            i in houses -> Chalk.white.a(0.08f)
            else -> Color.Transparent
        }
        val digit = placed[i]
        when {
            digit != null -> CellLook(behind, digit, Chalk.green)
            c.value != 0 -> CellLook(behind, c.value)
            else -> CellLook(behind, notes = c.notes.map { d ->
                when {
                    listOf(i, d) in crossed -> CellLook.Note(d, Chalk.red, FontWeight.Bold, struck = true)
                    i in pattern && d in step.digits -> CellLook.Note(d, Chalk.yellow, FontWeight.Bold)
                    else -> CellLook.Note(d, Chalk.white.a(0.6f), FontWeight.Light)
                }
            })
        }
    }
}

/** The cells of house `h`: rows 0–8, columns 9–17, boxes 18–26. */
private fun cellsOf(h: Int): List<Int> = (0 until 9).map {
    when {
        h < 9 -> h * 9 + it
        h < 18 -> it * 9 + h - 9
        else -> ((h - 18) / 3 * 3 + it / 3) * 9 + (h - 18) % 3 * 3 + it % 3
    }
}

/** What the board's marks mean, listing only those the example uses. */
@Composable
private fun ExampleLegend(step: RuleExample.Step) = Row(Modifier.clearAndSetSemantics {}, Arrangement.spacedBy(14.dp)) {
    @Composable
    fun item(text: String, mark: @Composable () -> Unit) = Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
        mark()
        Txt(text, 12, color = Chalk.white.a(0.65f))
    }
    item("The pattern") { Box(Modifier.size(14.dp).background(Chalk.orange.a(0.3f), RoundedCornerShape(3.dp))) }
    if (step.placements.isNotEmpty()) item("Goes here") { Chalked("4", 14, Chalk.green, FontWeight.Bold) }
    if (step.eliminations.isNotEmpty()) item("Crossed off") {
        Txt("4", 14, color = Chalk.red, family = Fonts.blackboard, weight = FontWeight.Bold, struck = true)
    }
}
