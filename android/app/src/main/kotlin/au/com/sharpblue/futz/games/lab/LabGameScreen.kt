package au.com.sharpblue.futz.games.lab

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.*
import androidx.compose.animation.fadeIn
import androidx.compose.animation.slideInVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesLink
import kotlinx.coroutines.delay
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

private enum class PourStep { Waiting, Tipping, Pouring, Done }

/**
 * Playing a rack: tap a flask to pick it up, tap another to pour into it. The
 * flask flies over and tips; the stream falls; the levels change.
 */
@Composable
fun LabGameScreen(store: LabStore, onBack: () -> Unit) {
    val matched = inMatch
    val still = LocalReduceMotion.current
    /** How far through showing a pour the screen is. */
    var stage by remember { mutableStateOf(store.lastPour to PourStep.Done) }
    val pour = store.lastPour
    val step = if (pour == null) PourStep.Done else if (stage.first === pour) stage.second else PourStep.Waiting
    /** How far over to the other flask it is: 0 in its place, 1 tipped above the target. */
    val tip = remember { Animatable(0f) }
    val flash = remember { Animatable(0f) }
    var restarting by remember { mutableStateOf(false) }
    var abandoning by remember { mutableStateOf(false) }

    LaunchedEffect(pour) {
        if (pour == null || stage.first === pour) return@LaunchedEffect
        if (still) {
            stage = pour to PourStep.Done
            return@LaunchedEffect
        }
        tip.snapTo(0f)
        stage = pour to PourStep.Tipping
        tip.animateTo(1f, tween(240, easing = FastOutSlowInEasing))
        stage = pour to PourStep.Pouring
        delay(340)
        stage = pour to PourStep.Done
        val solved = store.game?.solved == true
        tip.animateTo(0f, spring(0.8f, 500f))
        if (solved) {
            flash.animateTo(0.55f, tween(80))
            flash.animateTo(0f, tween(500))
        }
    }
    Feel(store.lastPour, Buzz.Light)
    Feel(store.refused, Buzz.Error)
    Feel(store.selected, Buzz.Selection)
    Feel(store.game?.solved, Buzz.Success) { _, solved -> solved == true }

    val game = store.game
    LabScreen({
        LabNote(game?.level?.name ?: "Mad Lab", 18)
        game?.let { Txt(count(it.moves, "move") + if (it.hints > 0) " · ${count(it.hints, "hint")}" else "", 12, color = Lab.quiet) }
    }, onBack, buildList {
        add(MenuItem("Restart", Sym.restart, game?.canUndo == true) { restarting = true })
        if (!matched) add(MenuItem("Abandon experiment", Sym.bin, store.inProgress != null) { abandoning = true })
    }) {
        if (game == null) Nothing("No experiment", Sym.testtube)
        else Column(Modifier.fillMaxSize().padding(bottom = 8.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 6.dp)) {
                Rack(store, game, RackLayout(game.flasks.size, maxWidth.value, maxHeight.value), pour, step) { tip.value }
            }
            AnimatedVisibility(game.solved && step == PourStep.Done, Modifier.padding(horizontal = 16.dp).widthIn(max = 520.dp), enter = slideInVertically { it } + fadeIn()) {
                TheEnd()
                SolvedCard(game, !matched, { go { store.start(game.level.id) } }, onBack)
            }
            if (!game.solved) {
                Box(Modifier.heightIn(min = 64.dp).padding(horizontal = 16.dp).widthIn(max = 600.dp), Alignment.Center) { Notice(store, game) }
                Row(Modifier.padding(horizontal = 16.dp).widthIn(max = 600.dp), Arrangement.spacedBy(12.dp)) {
                    val fill = Color.Black.a(0.4f)
                    ControlTile("Undo", Sym.undo, game.canUndo, Lab.glow, fill) { go { store.undo() } }
                    ControlTile("Restart", Sym.restart, game.canUndo, Lab.glow, fill) { restarting = true }
                    ControlTile("Hint", Sym.bulb, store.hint == null, Lab.glow, fill) { go { store.askHint() } }
                }
            }
        }
        if (flash.value > 0) Box(Modifier.matchParentSize().background(Color.White.a(flash.value)))
        BusyOverlay(store.busy)
    }
    if (restarting) Confirm("Start this rack again?", "Restart", "Every pour goes back in its flask.", { restarting = false }) { go { store.restart() } }
    if (abandoning) Confirm("Abandon this experiment?", "Abandon", onDismiss = { abandoning = false }) {
        go {
            store.abandon()
            onBack()
        }
    }
}

/** What the flasks show: until the stream starts, as they were before the pour. */
private fun shownFlasks(game: LabGame, pour: LabStore.Pour?, step: PourStep): List<List<Int>> {
    if (pour == null || step == PourStep.Pouring || step == PourStep.Done || (game.flasks.getOrNull(pour.to)?.size ?: 0) < pour.count) return game.flasks
    return game.flasks.mapIndexed { i, layers ->
        when (i) {
            pour.from -> layers + game.flasks[pour.to].takeLast(pour.count)
            pour.to -> layers.dropLast(pour.count)
            else -> layers
        }
    }
}

@Composable
private fun Rack(store: LabStore, game: LabGame, layout: RackLayout, pour: LabStore.Pour?, step: PourStep, tip: () -> Float) {
    val hint = store.hint?.takeIf { it.kind == "pour" }
    val flask = layout.flask
    Canvas(Modifier.fillMaxSize()) {
        inDp { for (row in 0 until layout.rows) shelf(layout, layout.rowCenter(row) + flask.height * 0.08f) }
    }
    val flasks = shownFlasks(game, pour, step)
    for (i in flasks.indices) key(i) {
        val at = layout.center(i)
        val flying = pour != null && pour.from == i
        val picked = store.selected == i
        val lift by animateFloatAsState(if (picked) -18f else 0f, spring(0.65f, 450f), label = "lift")
        val shake = remember { Animatable(0f) }
        LaunchedEffect(store.refused) {
            if (store.refused?.flask != i) return@LaunchedEffect
            shake.snapTo(0f)
            shake.animateTo(1f, tween(350, easing = LinearEasing))
        }
        FlaskView(flasks[i], game.capacity, picked, hint?.from == i, Modifier.zIndex(if (flying) 10f else 0f).size(flask.width.dp, flask.height.dp).graphicsLayer {
            val over = if (flying) tip() else 0f
            var center = at
            if (pour != null && over != 0f) {
                // Its mouth, which it turns about, goes to just above the target's.
                center = lerp(at, layout.mouth(pour) + Offset(0f, flask.height / 2), over)
                rotationZ = layout.way(pour) * 68 * over
                transformOrigin = TransformOrigin(0.5f, 0f)
            }
            translationX = (center.x - flask.width / 2 + 6 * sin(shake.value * PI.toFloat() * 4)) * density
            translationY = (center.y - flask.height / 2 + lift) * density
        })
    }
    // Where to tap: a whole slot each, so a thumb can't miss.
    for (i in flasks.indices) {
        val at = layout.center(i)
        Box(Modifier.zIndex(20f).offset((at.x - layout.slot.width / 2).dp, (at.y - layout.slot.height / 2).dp).size(layout.slot.width.dp, layout.slot.height.dp)
            .clickable(null, null) { go { store.tap(i) } }.semantics {
                contentDescription = describe(i, game, store.selected == i)
                role = Role.Button
            })
    }
    if (pour != null && step == PourStep.Pouring) Canvas(Modifier.fillMaxSize().zIndex(9f)) {
        val color = Reagent.of(pour.reagent).color
        inDp {
            val stream = Size(maxOf(3f, flask.width * 0.14f), flask.height * 0.85f)
            val from = layout.mouth(pour)
            drawRoundRect(vertical(color, color.a(0.85f)), Offset(from.x - stream.width / 2, from.y), stream, CornerRadius(stream.width / 2))
            drawRoundRect(Color.White.a(0.25f), Offset(from.x - 0.5f, from.y), Size(1f, stream.height), CornerRadius(0.5f))
        }
    }
    hint?.to?.let { to ->
        val bob = if (LocalReduceMotion.current) null else rememberInfiniteTransition("hint")
            .animateFloat(-4f, 4f, infiniteRepeatable(tween(600), RepeatMode.Reverse), "bob")
        Box(Modifier.zIndex(21f).size(28.dp).graphicsLayer {
            translationX = (layout.center(to).x - 14) * density
            translationY = (layout.center(to).y - flask.height / 2 - 36 + (bob?.value ?: 0f)) * density
        }) { Ic(Sym.arrowDown, 32, Lab.yellow) }
    }
}

private fun describe(i: Int, game: LabGame, picked: Boolean): String {
    val layers = game.flasks[i]
    val contents = if (layers.isEmpty()) "empty" else layers.reversed().joinToString { Reagent.of(it).name }
    return "Flask ${i + 1}: $contents${if (game.complete[i]) ". Sealed" else ""}${if (picked) ". Picked up" else ""}"
}

/** A wooden test-tube rack: a back rail and a shelf. */
private fun DrawScope.shelf(layout: RackLayout, center: Float) {
    val (w, h) = layout.width - 8 to layout.flask.height
    drawRoundRect(rgb(0.25, 0.17, 0.11).a(0.85f), Offset(12f, center - h * 0.18f - 3.5f), Size(w - 16, 7f), CornerRadius(3f))
    val top = center + h * 0.46f - 6
    drawRoundRect(Brush.verticalGradient(listOf(Color.Black.a(0.5f), Color.Transparent), top + 8, top + 22), Offset(6f, top + 8), Size(w - 4, 14f), CornerRadius(6f))
    drawRoundRect(Brush.verticalGradient(listOf(rgb(0.55, 0.38, 0.24), rgb(0.33, 0.22, 0.13)), top, top + 12), Offset(4f, top), Size(w, 12f), CornerRadius(4f))
}

/** Where each flask stands: one row of up to seven, otherwise two, each row centred, on a shelf. In dp. */
class RackLayout(private val count: Int, val width: Float, private val height: Float) {
    val rows = if (count <= 7) 1 else 2
    private val perRow = (count + rows - 1) / rows
    val slot = Size(width / perRow, height / rows)
    // Bigger where there's room, on a tablet.
    val flask: Size = min(slot.width * 0.66f, if (width > 560) 96f else 64f).let { wide ->
        val tall = min(wide * 4.4f, slot.height * 0.8f)
        Size(min(wide, tall / 3.2f), tall)
    }

    /** Rows sit together in the middle, a flask and a bit apart (room to lift one, and for the hint's arrow). */
    fun rowCenter(row: Int): Float = height / 2 + (row - (rows - 1) / 2f) * min(slot.height, flask.height * 1.3f) + flask.height * 0.05f

    fun center(i: Int): Offset {
        val row = i / perRow
        val inRow = if (row == rows - 1) count - perRow * (rows - 1) else perRow
        return Offset((width - slot.width * inRow) / 2 + slot.width * (i % perRow + 0.5f), rowCenter(row))
    }

    /** Which way the source tips: towards the target. */
    fun way(pour: LabStore.Pour): Float = if (center(pour.to).x >= center(pour.from).x) 1f else -1f

    /** Where the tipped flask's mouth hangs: just above the target's. */
    fun mouth(pour: LabStore.Pour): Offset = center(pour.to) - Offset(way(pour) * flask.width * 0.12f, flask.height / 2 + flask.width * 0.5f)
}

/** The hint, or that the rack's stuck, or how to play. */
@Composable
private fun Notice(store: LabStore, game: LabGame) {
    val hint = store.hint
    when {
        hint?.kind == "pour" -> {
            val name = hint.from?.let { game.flasks[it].lastOrNull() }?.let { Reagent.of(it).name } ?: "reagent"
            NoticeCard(Sym.bulb, Lab.yellow, "Pour the $name from the glowing flask into the one under the arrow.")
        }
        hint?.kind == "undo" -> {
            val n = hint.undo ?: 1
            NoticeCard(Sym.warning, Lab.orange, "Dead end: no way to finish from here. Take back ${count(n, "pour")}.", "Undo $n") {
                go { repeat(n) { store.undo() } }
            }
        }
        hint != null -> NoticeCard(Sym.question, Color.LightGray, "Even the lab computer is stumped. Try undoing a few pours.")
        game.stuck -> NoticeCard(Sym.warning, Lab.orange, "Nothing left to pour. Undo, or start the rack again.")
        game.moves == 0 && store.selected == null ->
            Txt("Tap a flask to pick it up, then tap where to pour it. A reagent only goes on top of its own kind, or into an empty flask.", 13, color = Lab.quiet, align = TextAlign.Center)
    }
}

@Composable
private fun NoticeCard(icon: ImageVector, tint: Color, text: String, action: String? = null, onAction: () -> Unit = {}) =
    Row(Modifier.fillMaxWidth().panel(Color.Black.a(0.45f), tint.a(0.5f), 14.dp, padding = 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Ic(icon, 24, tint)
        Txt(text, 15, Modifier.weight(1f))
        action?.let { FilledButton(it, tint, Color.Black, onClick = onAction) }
    }

@Composable
private fun SolvedCard(game: LabGame, actions: Boolean, onAnother: () -> Unit, onDone: () -> Unit) =
    Column(Modifier.fillMaxWidth().panel(Color.Black.a(0.5f), Lab.glow.a(0.5f), 18.dp, padding = 16.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Ic(Sym.bolt, 26, Lab.yellow)
            LabNote("It's alive!", 32)
            Ic(Sym.bolt, 26, Lab.yellow)
        }
        Txt("Sorted in ${count(game.moves, "move")} · ${if (game.hints == 0) "no hints" else count(game.hints, "hint")}", 15, color = Lab.quiet)
        if (actions) Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(8.dp)) {
            FilledButton("Another Experiment", Lab.glow.a(0.85f), Color.Black, onClick = onAnother)
            TintedButton("Done", Lab.glow, onClick = onDone)
        }
        PastGamesLink(PastGame.Lab)
    }
