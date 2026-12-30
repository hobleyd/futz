package au.com.sharpblue.futz.games.blocks

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.*
import androidx.compose.animation.fadeIn
import androidx.compose.animation.scaleIn
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesLink
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

/** How far above the finger a dragged piece rides, so it can be seen. */
private const val LIFT = 44f
private const val GAP = 3f

private data class Drag(val slot: Int, val finger: Offset)
private data class Landing(val row: Int, val col: Int)

/**
 * Playing: the score, the tray (the board), and the three pieces in hand to
 * drag onto it. While a piece is dragged it rides a little above your finger,
 * a ghost shows where it would land, and the lines it would clear light up.
 */
@Composable
fun BlocksGameScreen(store: BlocksStore, onBack: () -> Unit) {
    val matched = inMatch
    val view = LocalView.current
    val density = LocalDensity.current.density
    var replacing by remember { mutableStateOf(false) }
    // Places are in pixels, within `space`.
    var space by remember { mutableStateOf<LayoutCoordinates?>(null) }
    var tray by remember { mutableStateOf(Rect.Zero) }
    var drag by remember { mutableStateOf<Drag?>(null) }
    val game = store.game
    val pitch = if (game == null) 0f else tray.width / game.size

    /** A dragged piece's top left: centred across the finger, sitting above it. */
    fun topLeft(shape: BlocksShape, finger: Offset) = Offset(finger.x - shape.cols * pitch / 2, finger.y - shape.rows * pitch - LIFT * density)

    /** Where the dragged piece would land, if it fits there. */
    val landing by remember(game) {
        derivedStateOf {
            val held = drag ?: return@derivedStateOf null
            val shape = game?.hand?.get(held.slot)?.shape ?: return@derivedStateOf null
            val cell = tray.width / game.size
            if (cell <= 0) return@derivedStateOf null
            val at = Offset(held.finger.x - shape.cols * cell / 2, held.finger.y - shape.rows * cell - LIFT * density) - tray.topLeft
            Landing((at.y / cell).roundToInt(), (at.x / cell).roundToInt()).takeIf { game.fits(shape, it.row, it.col) }
        }
    }
    fun drop() {
        val (held, spot) = (drag ?: return) to landing
        drag = null
        if (spot == null) return view.buzz(Buzz.Warning)
        go { if (!store.place(held.slot, spot.row, spot.col)) view.buzz(Buzz.Warning) }
    }
    Feel(game?.pieces, Buzz.Medium) { old, new -> new != null && old != null && new > old }
    Feel(store.lastClear, Buzz.Success)
    Feel(landing, Buzz.Selection)

    ToyScreen(onBack, if (matched) emptyList() else listOf(MenuItem("New game", Sym.restart) {
        if (store.inProgress != null) replacing = true else go { store.start() }
    })) {
        if (game == null) return@ToyScreen Nothing("No game", Sym.blocks)
        Box(Modifier.fillMaxSize().onGloballyPositioned { space = it }) {
            val board = @Composable { modifier: Modifier ->
                Tray(store, game, drag?.let { d -> landing?.let { spot -> game.hand[d.slot]?.let { Triple(it.shape, spot.row, spot.col) } } }, modifier) { at ->
                    space?.takeIf { it.isAttached }?.let { tray = it.localBoundingBoxOf(at, false) }
                }
            }
            @Composable
            fun Slot(slot: Int, small: Float, modifier: Modifier) {
                val piece = game.hand[slot]
                var here by remember { mutableStateOf<LayoutCoordinates?>(null) }
                Box(modifier.height((small * 5 + 20).dp).background(ToyBox.cream.a(0.6f), RoundedCornerShape(14.dp)).onGloballyPositioned { here = it }
                    .pointerInput(piece == null, game.over, game.id, slot) {
                        if (piece == null || game.over) return@pointerInput
                        awaitEachGesture {
                            fun place(at: Offset) = here?.let { from -> space?.localPositionOf(from, at) }
                            val down = awaitFirstDown()
                            down.consume()
                            if (drag != null) return@awaitEachGesture
                            try {
                                drag = place(down.position)?.let { Drag(slot, it) }
                                while (true) {
                                    val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                                    change.consume()
                                    if (!change.pressed) {
                                        drop()
                                        break
                                    }
                                    place(change.position)?.let { drag = Drag(slot, it) }
                                }
                            } finally {
                                drag = null
                            }
                        }
                    }, Alignment.Center) {
                    // Whether it fits anywhere isn't shown: that's for the player to see coming.
                    piece?.let { ToyPiece(it.shape, small, 2f, Modifier.alpha(if (drag?.slot == slot) 0f else 1f).semantics { contentDescription = "${it.shape.name} piece" }) }
                }
            }
            RoomReader { room ->
                if (room.wide) {
                    val side = minOf(room.height - 32, room.width - 280 - 52)
                    // Small enough that a line of five fits its slot either way round.
                    val small = minOf(32f, (room.height - 200) / 15 - 4, (side - 20) / game.size * 0.48f).coerceAtLeast(12f)
                    Row(Modifier.fillMaxSize().padding(16.dp), Arrangement.spacedBy(20.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                        board(Modifier.size(side.dp))
                        Column(Modifier.width(280.dp), Arrangement.spacedBy(10.dp)) {
                            Scores(store, game)
                            Spacer(Modifier.height(6.dp))
                            for (slot in game.hand.indices) Slot(slot, small, Modifier.fillMaxWidth())
                        }
                    }
                } else {
                    val most = if (room.roomy) 32f else 22f
                    val side = minOf(room.width - 24, room.height - 80 - most * 5 - 20 - 44).coerceAtLeast(160f)
                    val small = minOf(most, (side - 20) / game.size * 0.48f).coerceAtLeast(12f)
                    Column(Modifier.fillMaxSize(), Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally) {
                        Scores(store, game)
                        board(Modifier.size(side.dp))
                        Spacer(Modifier.weight(1f))
                        Row(Modifier.padding(start = 12.dp, end = 12.dp, bottom = 12.dp).widthIn(max = 720.dp), Arrangement.spacedBy(10.dp)) {
                            for (slot in game.hand.indices) Slot(slot, small, Modifier.weight(1f))
                        }
                    }
                }
            }
            // The dragged piece, full size, riding above the finger.
            Canvas(Modifier.matchParentSize()) {
                val held = drag ?: return@Canvas
                val shape = game.hand[held.slot]?.shape ?: return@Canvas
                val at = topLeft(shape, held.finger)
                for ((r, c) in shape.cells) drawRoundRect(ToyBox.ink.a(0.18f), at + Offset(c * pitch, r * pitch + 9 * density), Size(pitch, pitch), CornerRadius(pitch * 0.25f))
                toyPiece(shape, at, pitch, GAP * density)
            }
            AnimatedVisibility(game.over, Modifier.align(Alignment.Center), enter = scaleIn(spring(0.8f, 300f), 0.9f) + fadeIn()) {
                TheEnd()
                GameOverCard(game, if (matched) null else store.best, store.newBest && !matched, !matched, { go { store.start() } }, onBack)
            }
        }
    }
    if (replacing) Confirm("Start a new game?", "Start", "This game's score will be lost.", { replacing = false }) { go { store.start() } }
}

@Composable
private fun Scores(store: BlocksStore, game: BlocksGame) = Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp), Arrangement.SpaceBetween) {
    // Counts up to it.
    val score by animateIntAsState(game.score, tween(350), label = "score")
    Column {
        Txt("Score", 12, color = ToyBox.ink.a(0.6f), weight = FontWeight.Bold)
        Toy("$score", 40)
    }
    Column(horizontalAlignment = Alignment.End) {
        Txt("Best", 12, color = ToyBox.ink.a(0.6f), weight = FontWeight.Bold)
        Toy(store.best?.let { "${maxOf(it, game.score)}" } ?: "–", 22)
    }
}

/** The board, with a ghost of the dragged piece (its shape, row and column) where it would land. */
@Composable
private fun Tray(store: BlocksStore, game: BlocksGame, ghost: Triple<BlocksShape, Int, Int>?, modifier: Modifier, onPlaced: (LayoutCoordinates) -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    val (rows, cols) = ghost?.let { (piece, row, col) -> game.wouldClear(piece, row, col) } ?: (emptySet<Int>() to emptySet())
    val glow by animateFloatAsState(if (rows.isNotEmpty() || cols.isNotEmpty()) 1f else 0f, tween(150), label = "glow")
    val opened = remember { store.lastClear }
    Box(modifier.glow(shape, ToyBox.ink.a(0.25f), 8.dp, 4.dp).background(vertical(ToyBox.maple, ToyBox.mapleDark), shape)
        .border(1.5.dp, ToyBox.walnut.a(0.35f), shape).padding(10.dp)) {
        Canvas(Modifier.fillMaxSize().onGloballyPositioned(onPlaced).semantics {
            contentDescription = "Tray, ${game.board.count { it != null }} of ${game.board.size} squares full"
        }) {
            val pitch = size.width / game.size
            val gap = GAP * density
            for (i in game.board.indices) {
                val (r, c) = i / game.size to i % game.size
                val lit = if (r in rows || c in cols) glow else 0f
                val at = Offset(c * pitch + gap / 2, r * pitch + gap / 2)
                val kind = game.board[i]
                if (kind != null) toyBlock(kind, at, pitch - gap, scale = 1 + 0.05f * lit, glowing = lit)
                else drawRoundRect(if (lit > 0) ToyBox.paint(1).a(0.35f + 0.2f * lit) else ToyBox.well.a(0.35f), at, Size(pitch - gap, pitch - gap), CornerRadius(pitch * 0.18f))
            }
            ghost?.let { (piece, row, col) -> toyPiece(piece, Offset(col * pitch, row * pitch), pitch, gap, 0.4f) }
        }
        store.lastClear?.takeIf { it !== opened }?.let { key(it) { ClearBurst(it, game.size) } }
    }
}

/** The blocks a piece cleared, popping and fading, and what it scored. */
@Composable
private fun BoxScope.ClearBurst(clear: BlocksStore.Clear, size: Int) {
    /** The cleared blocks popping. */
    val pop = remember { Animatable(0f) }
    /** The score in, then risen away. */
    val shown = remember { Animatable(0f) }
    val risen = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        launch { pop.animateTo(1f, tween(400, easing = EaseOut)) }
        launch { shown.animateTo(1f, spring(0.5f, 350f)) }
        delay(if (clear.bonus > 0) 1600 else 900)
        risen.animateTo(1f, tween(700, easing = EaseIn))
    }
    Canvas(Modifier.matchParentSize()) {
        val p = pop.value
        if (p >= 1) return@Canvas
        val pitch = this.size.width / size
        val gap = GAP * density
        for ((i, kind) in clear.blocks) toyBlock(kind, Offset(i % size * pitch + gap / 2, i / size * pitch + gap / 2), pitch - gap, 1 - p, 1 + 0.4f * p)
    }
    if (risen.value >= 1) return
    Column(Modifier.align(Alignment.Center).graphicsLayer {
        val scale = 0.5f + 0.5f * shown.value
        scaleX = scale
        scaleY = scale
        translationY = -70 * density * risen.value
        alpha = (shown.value * (1 - risen.value)).coerceIn(0f, 1f)
    }, horizontalAlignment = Alignment.CenterHorizontally) {
        if (clear.bonus > 0) {
            Cheer(if (clear.boardClears > 1) "All clear ×${clear.boardClears}!" else "All clear!", 36, ToyBox.paint(1))
            Cheer("+${clear.bonus} bonus", 24, ToyBox.paint(3))
        } else if (clear.multiplier > 1) {
            Cheer(when (clear.multiplier) { 2 -> "Double!"; 3 -> "Triple!"; 4 -> "Quadruple!"; else -> "Mega!" }, 30, ToyBox.paint(4))
        }
        val several = clear.multiplier > 1
        Cheer("+${clear.points}${if (several) "  ×${clear.multiplier}" else ""}", if (several || clear.bonus > 0) 34 else 26, ToyBox.paint(6))
    }
}

@Composable
private fun Cheer(text: String, size: Int, color: Color) {
    val density = LocalDensity.current.density
    val style = TextStyle(color, size.sp, FontWeight.ExtraBold, fontFamily = Fonts.rounded)
    Box {
        BasicText(text, style = style.copy(shadow = Shadow(ToyBox.ink.a(0.5f), Offset(0f, 3 * density), 8 * density)))
        BasicText(text, style = style.copy(shadow = Shadow(Color.White, Offset(1.5f * density, 1.5f * density), 0.1f)))
    }
}

@Composable
private fun GameOverCard(game: BlocksGame, best: Int?, newBest: Boolean, actions: Boolean, onAgain: () -> Unit, onDone: () -> Unit) {
    val shape = RoundedCornerShape(24.dp)
    Column(Modifier.padding(28.dp).widthIn(max = 420.dp).fillMaxWidth().glow(shape, ToyBox.ink.a(0.3f), 16.dp, 8.dp).background(ToyBox.cream, shape)
        .border(1.5.dp, ToyBox.mapleDark, shape).padding(24.dp), Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
        Toy("No room left!", 28)
        if (newBest) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            val gold = ToyBox.paint(1).mix(Color.Black, 0.2f)
            Ic(Sym.star, 20, gold)
            Toy("New best!", 17, gold, FontWeight.Bold)
        }
        Toy("${game.score}", 56)
        Txt("${count(game.lines, "line")} cleared${if (best != null && !newBest) " · best $best" else ""}", 15, color = ToyBox.ink.a(0.7f))
        if (actions) Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(8.dp)) {
            Box(Modifier.press(onClick = onAgain).background(ToyBox.paint(4), CircleShape).padding(horizontal = 18.dp, vertical = 10.dp)) { Toy("Play Again", 18, Color.White) }
            Box(Modifier.press(onClick = onDone).border(1.dp, ToyBox.mapleDark, CircleShape).padding(horizontal = 18.dp, vertical = 10.dp)) { Toy("Done", 18, weight = FontWeight.Bold) }
        }
        PastGamesLink(PastGame.Blocks)
    }
}
