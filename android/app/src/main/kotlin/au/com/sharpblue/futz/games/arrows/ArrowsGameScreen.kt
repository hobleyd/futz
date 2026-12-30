package au.com.sharpblue.futz.games.arrows

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.scaleIn
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesLink
import kotlinx.coroutines.delay

/** Playing a cube: turn it, tap the arrows off it, and jump to a side from the row below. */
@Composable
fun ArrowsGameScreen(store: ArrowsStore, onBack: () -> Unit) {
    val still = LocalReduceMotion.current
    var motion by remember { mutableStateOf(CubeMotion.still(CubeFace.all[0].facing)) }
    var restarting by remember { mutableStateOf(false) }
    // The clock runs while the cube's on screen.
    LifecycleResumeEffect(store) {
        store.resumeClock()
        onPauseOrDispose { go { store.pauseClock() } }
    }
    val game = store.game
    Feel(game?.arrows?.size, Buzz.Light) { old, new -> (new ?: 0) < (old ?: 0) }
    Feel(game?.misses, Buzz.Error) { old, new -> (new ?: 0) > (old ?: 0) }
    Feel(store.finished, Buzz.Success) { _, finished -> finished }

    BlueprintScreen(game?.level?.name ?: "Arrows", onBack, action = {
        val can = store.inProgress != null && (game?.taps ?: 0) > 0
        IconButton({ restarting = true }, enabled = can) { Icon(Sym.restart, "Restart", tint = DrawingOffice.line.a(if (can) 1f else 0.35f)) }
    }) {
        if (game == null) return@BlueprintScreen Nothing("No cube", Sym.cube)
        Column(Modifier.fillMaxSize().padding(vertical = 8.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
            Status(store, game)
            Box(Modifier.weight(1f).fillMaxWidth()) {
                ArrowCube(game, store.slides, motion, { motion = it }, Modifier.fillMaxSize()) { go { store.tap(it) } }
                androidx.compose.animation.AnimatedVisibility(store.finished, Modifier.align(Alignment.Center), enter = scaleIn(spring(0.8f, 250f), 0.9f) + fadeIn()) {
                    TheEnd()
                    Cleared(game, store.busy, onBack) { go { if (store.start(game.level.id)) motion = CubeMotion.still(CubeFace.all[0].facing) } }
                }
            }
            Row(Modifier.padding(horizontal = 16.dp).widthIn(max = 600.dp), Arrangement.spacedBy(8.dp)) {
                for (face in CubeFace.all.indices) Side(face, game.left(face)) {
                    val (from, to) = motion.turn(now()) to CubeFace.all[face].facing
                    motion = if (still) CubeMotion.still(to) else CubeMotion.turning(from, to, now())
                }
            }
        }
    }
    if (restarting) Confirm("Start this cube again?", "Restart", "Every arrow goes back, and the misses and time start again.", { restarting = false }) { go { store.restart() } }
}

@Composable
private fun Status(store: ArrowsStore, game: ArrowsGame) = Row(Modifier.padding(horizontal = 16.dp).widthIn(max = 600.dp).fillMaxWidth(), Arrangement.SpaceBetween) {
    val missing = store.slides.any { it.hit != null }
    val swell by animateFloatAsState(if (missing) 1.15f else 1f, tween(150), label = "miss")
    val color = if (missing) DrawingOffice.redPencil else DrawingOffice.faint
    Lettering("${game.arrows.size} of ${game.total} left", 16)
    if (game.elapsed != null) Clock(store)
    Row(Modifier.graphicsLayer { scaleX = swell; scaleY = swell; transformOrigin = TransformOrigin(1f, 0.5f) }
        .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }, Arrangement.spacedBy(5.dp), Alignment.CenterVertically) {
        Ic(Sym.close, 18, color)
        Lettering(count(game.misses, "miss", "misses"), 16, color)
    }
}

@Composable
private fun Clock(store: ArrowsStore) {
    val time by produceState(store.elapsed(), store.game) {
        while (true) {
            value = store.elapsed()
            delay(1000 - (value * 1000).toLong() % 1000)
        }
    }
    Lettering(formatDuration(time), 16, DrawingOffice.faint)
}

/** A side and the arrows left on it: tapped, the cube turns to it. */
@Composable
private fun RowScope.Side(face: Int, left: Int, onClick: () -> Unit) {
    val shape = RoundedCornerShape(6.dp)
    Column(Modifier.weight(1f).press(label = "turn the cube to this side", onClick = onClick)
        .semantics { contentDescription = "Side ${CubeFace.name(face)}, ${if (left == 0) "clear" else "$left left"}" }
        .background(DrawingOffice.shade.a(0.75f), shape).border(1.dp, DrawingOffice.line.a(if (left > 0) 0.5f else 0.2f), shape).height(54.dp).clearAndSetSemantics {},
        Arrangement.spacedBy(2.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
        Lettering(CubeFace.name(face), 13, DrawingOffice.faint)
        Box(Modifier.height(22.dp), Alignment.Center) { if (left > 0) Lettering("$left", 17) else Ic(Sym.check, 20, DrawingOffice.highlighter) }
    }
}

@Composable
private fun Cleared(game: ArrowsGame, busy: Boolean, onDone: () -> Unit, onAnother: () -> Unit) =
    Column(Modifier.padding(28.dp).widthIn(max = 340.dp).fillMaxWidth().blueprintCard(highlighted = true).padding(6.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
        Lettering("Cube cleared", 24, weight = FontWeight.Bold)
        val time = game.elapsed?.let { " in ${formatDuration(it)}" }.orEmpty()
        val misses = if (game.misses == 0) "and not one miss" else count(game.misses, "miss", "misses")
        Txt("${game.total} arrows$time, $misses.", 15, color = DrawingOffice.faint, align = TextAlign.Center)
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            TintedButton("Done", DrawingOffice.line, onClick = onDone)
            FilledButton("Another", DrawingOffice.highlighter, DrawingOffice.shade, enabled = !busy, onClick = onAnother)
        }
        PastGamesLink(PastGame.Arrows)
    }
