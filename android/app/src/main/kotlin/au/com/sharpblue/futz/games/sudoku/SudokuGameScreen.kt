package au.com.sharpblue.futz.games.sudoku

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesLink
import kotlinx.coroutines.delay

/** Playing a puzzle: the board, the hint card, the controls and the pad. */
@Composable
fun SudokuGameScreen(store: SudokuStore, onBack: () -> Unit, onAnother: (String) -> Unit = {}) {
    val matched = inMatch
    var shownRule by remember { mutableStateOf<RuleInfo?>(null) }
    var givingUp by remember { mutableStateOf(false) }
    // The clock runs while the game's on screen.
    LifecycleResumeEffect(store) {
        store.resumeClock()
        onPauseOrDispose { go { store.pauseClock() } }
    }
    val view = LocalView.current
    OnChange(store.blast) { _, new ->
        if (new != null) {
            view.buzz(Buzz.Error)
            @Suppress("DEPRECATION")
            view.announceForAccessibility("${new.digit} clashes, so the note's gone")
        }
    }
    val playing = store.inProgress != null
    val menu = buildList {
        store.game?.technique?.let { rule -> add(MenuItem("About ${rule.name}", Sym.book) { shownRule = rule }) }
        add(MenuItem("Fill in all notes", Sym.grid, playing) { go { store.autoNotes() } })
        if (!matched) add(MenuItem("Give up", Sym.flag, playing) { givingUp = true })
    }
    BlackboardScreen({ Title(store) }, onBack, menu) {
        val game = store.game
        if (game == null) Nothing("No puzzle", Sym.grid)
        else RoomReader { room ->
            @Composable
            fun Board(modifier: Modifier) = BoardView(game.cells, store.selected, modifier, store.focusDigit, store.hintCells, store.blast) { store.select(it) }
            if (room.wide) {
                Row(Modifier.fillMaxSize().padding(end = 12.dp), Arrangement.spacedBy(12.dp)) {
                    Box(Modifier.weight(1f).fillMaxHeight().padding(8.dp), Alignment.Center) { Board(Modifier) }
                    Panel(store, game, true, Modifier.width(minOf(400f, room.width * 0.42f).dp).fillMaxHeight().padding(vertical = 12.dp), { shownRule = it }, onAnother, onBack)
                }
            } else {
                Column(Modifier.fillMaxSize(), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
                    // Always with space under it for the controls.
                    Board(Modifier.width(minOf(room.width - 16, room.height - 260).coerceAtLeast(120f).dp))
                    Panel(store, game, false, Modifier.weight(1f).fillMaxWidth(), { shownRule = it }, onAnother, onBack)
                }
            }
        }
    }
    shownRule?.let { RuleSheet(it, store.service) { shownRule = null } }
    if (givingUp) Confirm("Give up on this puzzle?", "Give up", onDismiss = { givingUp = false }) {
        go {
            store.abandon()
            onBack()
        }
    }
}

@Composable
private fun Title(store: SudokuStore) {
    Chalked(store.game?.technique?.name ?: "Beyond the rules", 18, weight = FontWeight.Bold, maxLines = 1)
    val time by produceState(store.elapsed(), store.game) {
        while (true) {
            value = store.elapsed()
            delay(1000 - (value * 1000).toLong() % 1000)
        }
    }
    val hints = store.game?.hints ?: 0
    Chalked(formatDuration(time) + if (hints > 0) "  · ${count(hints, "hint")}" else "", 13, Chalk.white.a(0.7f), FontWeight.Light)
}

/** Everything but the board: under it, or beside it on a wide screen. */
@Composable
private fun Panel(
    store: SudokuStore, game: SudokuGame, wide: Boolean, modifier: Modifier,
    onRule: (RuleInfo) -> Unit, onAnother: (String) -> Unit, onDone: () -> Unit,
) = Column(modifier, Arrangement.spacedBy(12.dp)) {
    val matched = inMatch
    if (game.solved) {
        TheEnd()
        SolvedCard(game, if (matched) null else game.technique?.let { { onAnother(it.id) } }, if (matched) null else onDone)
        return@Column
    }
    Box(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 10.dp)) {
        // What was last hinted, to fade out with.
        var last by remember { mutableStateOf<SudokuHint?>(null) }
        store.hint?.let { last = it }
        androidx.compose.animation.AnimatedVisibility(store.hint != null, enter = fadeIn() + slideInVertically { it / 3 }, exit = fadeOut() + slideOutVertically { it / 3 }) {
            last?.let { hint ->
                HintCard(hint, store.hintLevel, store::revealMore, { hint.technique?.let(onRule) }, store::clearHint)
            }
        }
    }
    Row(Modifier.padding(horizontal = 16.dp)) {
        ChalkControl("Undo", Sym.undo, game.canUndo) { go { store.undo() } }
        ChalkControl("Restart", Sym.restart, game.canRestart) { go { store.restart() } }
        ChalkControl("Erase", Sym.eraser, store.selected != null) { go { store.erase() } }
        ChalkControl(if (store.notesMode) "Notes On" else "Notes", Sym.pencil, tint = if (store.notesMode) Chalk.yellow else Chalk.white) { store.notesMode = !store.notesMode }
        ChalkControl("Hint", Sym.bulb, tint = if (store.hint != null) Chalk.yellow else Chalk.white) { go { store.askHint() } }
    }
    Box(Modifier.padding(horizontal = 8.dp)) { NumberPad(game.remaining, store.notesMode, wide) { d -> go { store.digit(d) } } }
    ChalkTray()
    Spacer(Modifier.height(0.dp))
}

/** A hint, revealed a level at a time: the rule, then where, then which digits. */
@Composable
private fun HintCard(hint: SudokuHint, level: Int, onMore: () -> Unit, onRule: () -> Unit, onClose: () -> Unit) {
    val mistake = hint.kind == "mistake" || hint.kind == "wrong_note"
    @Composable
    fun Pen(text: String, size: Int = 16, bold: Boolean = false, modifier: Modifier = Modifier, underline: Boolean = false) =
        Txt(text, size, modifier, Chalk.ink, Fonts.pen, if (bold) FontWeight.Bold else FontWeight.Light, underline = underline)
    @Composable
    fun Found(icon: ImageVector, text: String) = Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Ic(icon, 18)
        Pen(text, bold = true)
    }
    Box(Modifier.animateContentSize()) {
        StickyNote(if (mistake) Chalk.pinkNote else Chalk.note, if (mistake) 1f else -1.2f) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Ic(if (mistake) Sym.warning else if (hint.kind == "stuck") Sym.question else Sym.bulb, 20)
                Pen(hint.title, 19, true, Modifier.weight(1f))
                Box(Modifier.press(onClick = onClose).padding(6.dp)) { Ic(Sym.close, 18, Chalk.ink.a(0.6f), label = "Close hint") }
            }
            Pen(hint.message)
            if (level >= 2 && hint.location.isNotEmpty()) Found(Sym.scope, hint.location)
            hint.digitsText?.takeIf { level >= 3 }?.let { Found(Sym.number, it) }
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
                if (level < hint.levels) {
                    Pen(if (level == 1) "Where?" else "Which digit?", bold = true,
                        modifier = Modifier.press(onClick = onMore).border(1.2.dp, Chalk.ink.a(0.7f), CircleShape).padding(horizontal = 12.dp, vertical = 5.dp))
                }
                if (hint.technique != null) Pen("How it works", modifier = Modifier.press(onClick = onRule).padding(vertical = 5.dp), underline = true)
            }
        }
    }
}

@Composable
private fun SolvedCard(game: SudokuGame, onAnother: (() -> Unit)?, onDone: (() -> Unit)?) =
    Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp), Arrangement.spacedBy(10.dp)) {
        Row(Modifier.clearAndSetSemantics { contentDescription = "Solved" }, Arrangement.spacedBy(8.dp), Alignment.Bottom) {
            // Underlined twice, with feeling.
            Chalked("Q.E.D.", 40, Chalk.yellow, FontWeight.Bold, Modifier.drawBehind {
                inDp {
                    val y = size.height / density - 4
                    val w = size.width / density
                    val line = Path().apply {
                        moveTo(0f, y + 2); quadraticTo(w / 2, y + 6, w, y)
                        moveTo(w * 0.05f, y + 8); quadraticTo(w / 2, y + 12, w * 0.93f, y + 7)
                    }
                    drawPath(line, Chalk.yellow.a(0.8f), style = Stroke(2f, cap = StrokeCap.Round))
                }
            })
            Txt("∎", 30, color = Chalk.white)
        }
        Chalked("${formatDuration(game.elapsed)} · ${if (game.hints == 0) "no hints" else count(game.hints, "hint")}", 16, Chalk.white.a(0.8f), modifier = Modifier.padding(top = 6.dp))
        if (game.uses.isNotEmpty()) {
            Chalked("Rules this proof needed", 15, Chalk.blue, FontWeight.Bold)
            RuleUses(game.uses)
        }
        Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(8.dp)) {
            if (onAnother != null) game.technique?.let { ChalkButton("Another ${it.name}", Modifier.weight(1f, fill = false), onClick = onAnother) }
            onDone?.let { ChalkButton("Done", prominent = false, onClick = it) }
        }
        PastGamesLink(PastGame.Sudoku)
    }

/** "Hidden Single ×24 · Pointing ×3 · X-Wing ×1". */
@Composable
fun RuleUses(uses: List<RuleUse>) = Chalked(uses.joinToString("  ·  ") { "${it.technique.name} ×${it.count}" }, 14, Chalk.white.a(0.75f), FontWeight.Light)
