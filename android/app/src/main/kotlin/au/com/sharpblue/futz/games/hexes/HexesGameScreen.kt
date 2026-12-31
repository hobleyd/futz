package au.com.sharpblue.futz.games.hexes

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.*
import androidx.compose.animation.fadeIn
import androidx.compose.animation.scaleIn
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesLink
import kotlinx.coroutines.delay
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Where each cell and tile goes, in dp: pointy-topped hexagons, rows half a
 * cell apart, the board seen a little from the front (rows squashed closer),
 * with room above the top row for its stacks.
 */
class HexLayout(private val cells: List<List<Int>>, radius: Int, private val width: Float, private val height: Float) {
    /** Centre to corner of a cell. */
    val hex: Float = max(1f, min(width / ((2 * radius + 1) * sqrt(3f)), height / ((3 * radius + 2) * SQUASH + HEADROOM)))

    /** A tile's radius: a little inside its cell. */
    val tile = hex * 0.88f
    /** How much of a tile's edge shows, and how far each tile sits above the one below. */
    val thickness = hex * 0.25f
    /** A whole cell. */
    val cell = Size(hex * sqrt(3f), hex * 2 * SQUASH)

    fun center(i: Int): Offset {
        val (q, r) = cells[i]
        return Offset(width / 2 + sqrt(3f) * hex * (q + r / 2f), height / 2 + 1.5f * hex * r * SQUASH + hex * HEADROOM / 2)
    }

    /** Where the `up`th tile of a cell's stack goes (0 at the bottom). */
    fun spot(cell: Int, up: Int): Offset = center(cell) - Offset(0f, thickness * up)

    companion object {
        /** How much closer rows are than they'd be seen from straight above. */
        const val SQUASH = 0.82f
        /** Room above the board for stacks, in cells. */
        private const val HEADROOM = 2f
    }
}

/** A tile in the air: hopping from stack to stack, or flying off to the sky. */
private class Flyer(val colour: Int, val from: Offset, val to: Offset, start: Double, delay: Double, private val duration: Double, val toSky: Boolean) {
    private val start = start + delay
    /** How far along it is. */
    fun progress(now: Double): Float {
        val t = ((now - start) / duration).coerceIn(0.0, 1.0).toFloat()
        return if (toSky) EaseIn.transform(t) else EaseInOut.transform(t)
    }
}

/** A pile that just flew away: its points, rising, and a burst of sparkles. */
private class Pop(val cell: Int, val points: Int, val colour: Int) {
    val start = now()
}

/** Plays out a move on the board, a tile at a time. */
private class MovePlayer(done: HexesStore.Played?) {
    /** The stacks shown while a move is playing, in place of the game's. */
    var shown by mutableStateOf<List<List<Int>>?>(null)
        private set
    var flyers by mutableStateOf<List<Flyer>>(emptyList())
        private set
    var pop by mutableStateOf<Pop?>(null)
    var playing by mutableStateOf(false)
        private set
    /** The last move that's been played out (or was already made when the screen opened, so it isn't played again). */
    var done by mutableStateOf(done)
        private set

    /**
     * The run hops over, the matching runs around hop on, a big enough pile
     * flies away, then each merge of the chain hops (and flies) in turn. Until
     * it's done, the board shows the stacks as they were along the way.
     */
    suspend fun play(played: HexesStore.Played, layout: HexLayout?, sky: Float) {
        val move = played.move
        if (layout == null) {
            if (move.points > 0) pop = Pop(move.to, move.points, move.colour)
            done = played
            return
        }
        playing = true
        try {
            val stacks = played.before.toMutableList()
            hop(stacks, move.from, move.to, move.moved, layout, 0.34, 0.06)
            for (gather in move.gathered) hop(stacks, gather.from, move.to, gather.count, layout, 0.28, 0.045)
            if (move.cleared > 0) flyAway(stacks, move.to, move.colour, layout, sky)
            for (step in move.chain) {
                // A beat between merges, so each one reads as its own.
                delay(120)
                hop(stacks, step.from, step.to, step.count, layout, 0.3, 0.05)
                if (step.cleared > 0) flyAway(stacks, step.to, step.colour, layout, sky)
            }
        } finally {
            done = played
            shown = null
            flyers = emptyList()
            playing = false
        }
    }

    /** The top `count` tiles of `from` hop onto `to`, top tile first. */
    private suspend fun hop(stacks: MutableList<List<Int>>, from: Int, to: Int, count: Int, layout: HexLayout, duration: Double, stagger: Double) {
        if (count <= 0 || stacks[from].size < count) return
        val base = stacks[from].size - count
        val run = stacks[from].takeLast(count)
        val landing = stacks[to].size
        stacks[from] = stacks[from].dropLast(count)
        shown = stacks.toList()
        val start = now()
        flyers = List(count) { k ->
            Flyer(run[count - 1 - k], layout.spot(from, base + count - 1 - k), layout.spot(to, landing + k), start, k * stagger, duration, false)
        }
        delay(((duration + stagger * (count - 1)) * 1000).toLong())
        stacks[to] = stacks[to] + run
        shown = stacks.toList()
        flyers = emptyList()
    }

    /** The pile on `cell` flies up, up and away, top tile first. */
    private suspend fun flyAway(stacks: MutableList<List<Int>>, cell: Int, colour: Int, layout: HexLayout, sky: Float) {
        val pile = stacks[cell]
        stacks[cell] = emptyList()
        shown = stacks.toList()
        val rng = Lcg(cell * 7919L + pile.size)
        val start = now()
        flyers = pile.indices.reversed().mapIndexed { order, k ->
            val from = layout.spot(cell, k)
            Flyer(pile[k], from, Offset(from.x + (rng.next().toFloat() - 0.5f) * layout.hex * 4, sky), start, order * 0.04, 0.75, true)
        }
        pop = Pop(cell, pile.size, colour)
        delay(((0.75 + 0.04 * pile.size) * 1000).toLong())
        flyers = emptyList()
    }
}

/**
 * Playing a board: tap a stack to pick it up (its top run lifts), then an
 * empty cell. The run hops over tile by tile, flipping as it goes; then the
 * matching runs around it hop on; ten or more and the pile flies off into the
 * sky. Then the merges the board makes by itself play out, one by one.
 */
@Composable
fun HexesGameScreen(store: HexesStore, onBack: () -> Unit) {
    val matched = inMatch
    val player = remember { MovePlayer(store.lastMove) }
    var restarting by remember { mutableStateOf(false) }
    var ending by remember { mutableStateOf(false) }
    var abandoning by remember { mutableStateOf(false) }
    val game = store.game
    /** The move just made, until it's played out: the board shows how it was before. */
    val pending = store.lastMove?.takeIf { it !== player.done }
    val settled = !player.playing && pending == null

    Feel(store.selected, Buzz.Selection)
    Feel(store.lastMove, Buzz.Light)
    Feel(store.refused, Buzz.Error)
    Feel(player.pop, Buzz.Success)

    NightScreen(game?.level?.name ?: "Hexes", onBack, buildList {
        add(MenuItem("Restart", Sym.restart, game?.canUndo == true && settled) { restarting = true })
        if (!matched) {
            add(MenuItem("End game", Sym.chequered, store.inProgress != null) { ending = true })
            add(MenuItem("Abandon board", Sym.bin, store.inProgress != null) { abandoning = true })
        }
    }) {
        if (game == null) return@NightScreen Nothing("No board", Sym.hexagon)
        Column(Modifier.fillMaxSize().padding(bottom = 8.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
            Scores(game)
            Board(store, game, player, pending, Modifier.weight(1f).fillMaxWidth().padding(horizontal = 8.dp))
            if (!game.over) {
                Box(Modifier.heightIn(min = 56.dp).padding(horizontal = 16.dp).widthIn(max = 600.dp), Alignment.Center) { Notice(store, game, player.playing) { ending = true } }
                Row(Modifier.padding(horizontal = 16.dp).widthIn(max = 600.dp), Arrangement.spacedBy(12.dp)) {
                    val fill = NightSky.glass.a(0.7f)
                    ControlTile("Undo", Sym.undo, game.canUndo && settled, NightSky.starlight, fill) { go { store.undo() } }
                    ControlTile("Restart", Sym.restart, game.canUndo && settled, NightSky.starlight, fill) { restarting = true }
                    ControlTile("End", Sym.chequered, settled, NightSky.starlight, fill) { ending = true }
                }
            }
        }
        AnimatedVisibility(game.over && settled, Modifier.align(Alignment.Center), enter = scaleIn(spring(0.8f, 250f), 0.9f) + fadeIn()) {
            TheEnd()
            OverCard(game, !matched, { go { store.start(game.level.id) } }, onBack)
        }
        BusyOverlay(store.busy)
    }
    if (restarting) Confirm("Start this board again?", "Restart", "Every tile goes back where it was dealt.", { restarting = false }) { go { store.restart() } }
    if (ending) Confirm("End this board?", "End game", "You keep the ${count(game?.score ?: 0, "point")} you have.", { ending = false }) { go { store.finish() } }
    if (abandoning) Confirm("Abandon this board?", "Abandon", "It won't count towards your stats.", { abandoning = false }) {
        go {
            store.abandon()
            onBack()
        }
    }
}

@Composable
private fun Scores(game: HexesGame) = Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp), Arrangement.spacedBy(6.dp)) {
    val score by animateIntAsState(game.score, tween(350), label = "score")
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Spell("$score", 40, weight = FontWeight.Bold, modifier = Modifier.alignByBaseline())
        Spell("of ${game.total} tiles flown", 15, NightSky.mist, FontWeight.Normal, italic = true, modifier = Modifier.alignByBaseline().weight(1f))
        Txt(count(game.moves, "move"), 15, Modifier.alignByBaseline(), NightSky.mist)
    }
    val part by animateFloatAsState(game.score / max(game.total, 1).toFloat(), spring(1f, 120f), label = "part")
    Box(Modifier.fillMaxWidth().height(5.dp).background(NightSky.glass.a(0.8f), CircleShape)) {
        if (part > 0) Box(Modifier.fillMaxWidth(part.coerceIn(0f, 1f)).fillMaxHeight().glow(CircleShape, NightSky.moon.a(0.6f), 4.dp)
            .background(Brush.horizontalGradient(listOf(NightSky.starlight, NightSky.moon)), CircleShape))
    }
}

@Composable
private fun Board(store: HexesStore, game: HexesGame, player: MovePlayer, pending: HexesStore.Played?, modifier: Modifier) = BoxWithConstraints(modifier) {
    val still = LocalReduceMotion.current
    val density = LocalDensity.current.density
    val layout = remember(game.id, maxWidth, maxHeight) { HexLayout(game.cells, game.level.radius, maxWidth.value, maxHeight.value) }
    val measurer = rememberTextMeasurer(16)
    /** How far down the screen the board is, in dp: the sky's above it. */
    var top by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(store.lastMove) {
        pending?.let { player.play(it, layout.takeIf { !still }, -(top + layout.hex * 3)) }
    }
    val shake = remember { Animatable(0f) }
    LaunchedEffect(store.refused) {
        if (store.refused == null) return@LaunchedEffect
        shake.snapTo(0f)
        shake.animateTo(1f, tween(350, easing = LinearEasing))
    }
    val pop = player.pop
    LaunchedEffect(pop) {
        delay(1300)
        player.pop = null
    }
    val time = frameClock(player.flyers.isNotEmpty() || pop != null)

    val stacks = player.shown ?: pending?.before ?: game.stacks
    val busy = player.playing || pending != null
    val picking = store.selected != null && !busy
    // How far up each stack's top run is.
    val lifts = game.cells.indices.map { i ->
        key(i) { animateFloatAsState(if (store.selected == i && !busy) 1f else 0f, spring(0.6f, 500f), label = "lift") }
    }
    val targets by animateFloatAsState(if (picking) 1f else 0f, tween(200), label = "targets")

    Canvas(Modifier.fillMaxSize().onGloballyPositioned { top = it.positionInWindow().y / density }) {
        inDp {
            fun shift(i: Int) = Offset(if (store.refused?.cell == i) 6 * sin(shake.value * PI.toFloat() * 4) else 0f, 0f)
            for (i in game.cells.indices) {
                val on = if (stacks[i].isEmpty()) targets else 0f
                val cell = hexagon(layout.center(i) + shift(i), layout.cell * 0.95f)
                drawPath(cell, NightSky.glass.a(0.55f))
                if (on > 0) drawPath(cell, NightSky.starlight.a(0.16f * on))
                drawPath(cell, NightSky.starlight.a(0.16f + 0.39f * on), style = Stroke(1 + 0.5f * on))
            }
            for (i in game.cells.indices) stack(stacks[i], layout, i, lifts[i].value, shift(i))
            val now = time.value
            for (flyer in player.flyers) fly(flyer, flyer.progress(now), layout)
            pop?.let { burst(it, now, layout.spot(it.cell, 3), measurer) }
        }
    }
    // Where to tap: each cell's hexagon.
    for (i in game.cells.indices) {
        val at = layout.center(i)
        Box(Modifier.offset((at.x - layout.cell.width / 2).dp, (at.y - layout.cell.height / 2).dp).size(layout.cell.width.dp, layout.cell.height.dp)
            .clip(HexagonShape).clickable(null, null) { if (!busy) go { store.tap(i) } }.semantics {
                contentDescription = describe(i, stacks[i], store.selected == i)
                role = Role.Button
            })
    }
}

/** A cell's tiles, bottom first; if it's picked up, its top run lifted and glowing. */
private fun DrawScope.stack(tiles: List<Int>, layout: HexLayout, cell: Int, lift: Float, shift: Offset) {
    if (tiles.isEmpty()) return
    val run = if (abs(lift) > 0.001f) HexesGame.run(tiles) else 0
    val under = layout.spot(cell, 0) + shift + Offset(0f, layout.thickness + 2)
    drawPath(hexagon(under, layout.cell * 0.94f), Color.Black.a(0.35f))
    for (k in tiles.indices) {
        val lifted = k >= tiles.size - run
        val at = layout.spot(cell, k) + shift - Offset(0f, if (lifted) layout.hex * 0.45f * lift else 0f)
        if (lifted && k == tiles.size - run) {
            val gem = Gem.of(tiles[k]).color
            val r = layout.tile * 1.5f
            drawCircle(Brush.radialGradient(0f to gem.a(0.9f * lift), 0.55f to gem.a(0.6f * lift), 1f to Color.Transparent, center = at, radius = r), r, at)
        }
        hexTile(tiles[k], at, layout.tile, layout.thickness, symbol = k == tiles.size - 1)
    }
}

/**
 * A flyer `t` of the way along: a hop arcs over and flips; a flight to the sky
 * rises, spins, shrinks and fades, leaving a glow.
 */
private fun DrawScope.fly(flyer: Flyer, t: Float, layout: HexLayout) {
    val way = flyer.to - flyer.from
    if (!flyer.toSky) {
        val at = flyer.from + way * t - Offset(0f, sin(PI.toFloat() * t) * layout.tile * 1.6f)
        val turn = atan2(way.y, way.x) * 180 / PI.toFloat()
        // Seen side on halfway over.
        withTransform({
            rotate(turn, at)
            scale(max(0.04f, abs(cos(PI.toFloat() * t))), 1f, at)
            rotate(-turn, at)
        }) { hexTile(flyer.colour, at, layout.tile, layout.thickness) }
    } else if (t < 1) {
        val at = flyer.from + way * t
        val fade = 1 - t * t
        val gem = Gem.of(flyer.colour).color
        val r = layout.tile * 1.5f
        drawCircle(Brush.radialGradient(listOf(gem.a(t * fade), Color.Transparent), at, r), r, at)
        withTransform({
            rotate(if (way.x >= 0) 160 * t else -160 * t, at)
            scale(1 - 0.6f * t, 1 - 0.6f * t, at)
        }) { hexTile(flyer.colour, at, layout.tile, layout.thickness, alpha = fade) }
    }
}

/** "+10" rising from where a pile flew, and sparkles bursting out. */
private fun DrawScope.burst(pop: Pop, now: Double, at: Offset, measurer: TextMeasurer) {
    val gem = Gem.of(pop.colour).color
    val out = EaseOut.transform(((now - pop.start) / 0.7).coerceIn(0.0, 1.0).toFloat())
    if (out < 1) for (i in 0 until 12) {
        val angle = i / 12f * 2 * PI.toFloat()
        val size = (if (i % 2 == 0) 16 else 10) * (1.2f - 0.8f * out)
        icon(if (i % 2 == 0) Sym.sparkle else Sym.star, at + Offset(cos(angle), sin(angle)) * (70 * out), size, (if (i % 3 == 0) NightSky.moon else gem.mix(Color.White, 0.3f)).a(1 - out))
    }
    val up = EaseOut.transform(((now - pop.start) / 1.2).coerceIn(0.0, 1.0).toFloat())
    if (up >= 1) return
    val spot = at - Offset(0f, 60 * up)
    withTransform({ scale(0.4f + 0.6f * up, 0.4f + 0.6f * up, spot) }) {
        text(measurer, "+${pop.points}", spot + Offset(0f, 2f), 34f, Color.Black.a(0.5f * (1 - up)), FontFamily.Serif, FontWeight.Bold)
        text(measurer, "+${pop.points}", spot, 34f, NightSky.moon.a(1 - up), FontFamily.Serif, FontWeight.Bold)
    }
}

private fun describe(cell: Int, tiles: List<Int>, picked: Boolean): String {
    if (tiles.isEmpty()) return "Cell ${cell + 1}: empty"
    val runs = mutableListOf<Pair<Int, Int>>()
    for (c in tiles.reversed()) {
        val last = runs.lastOrNull()
        if (last?.first == c) runs[runs.size - 1] = c to last.second + 1 else runs += c to 1
    }
    return "Cell ${cell + 1}: ${runs.joinToString(" on ") { (c, n) -> "$n ${Gem.of(c).name}" }}${if (picked) ". Picked up" else ""}"
}

@Composable
private fun Notice(store: HexesStore, game: HexesGame, playing: Boolean, onEnd: () -> Unit) {
    val top = store.selected?.let { game.top(it) }
    when {
        game.stuck && !playing -> Row(Modifier.fillMaxWidth().nightCard(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            val orange = rgb(1.0, 0.62, 0.04)
            Ic(Sym.warning, 24, orange)
            Txt("No empty cell left to move to. Undo, or end the game for ${count(game.score, "point")}.", 15, Modifier.weight(1f))
            FilledButton("End", orange, Color.Black, onClick = onEnd)
        }
        top != null -> Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            val (colour, run) = top
            Ic(Gem.of(colour).symbol, 18, NightSky.mist)
            Txt("Tap an empty cell to move the ${if (run == 1) "" else "$run "}${Gem.of(colour).name} ${if (run == 1) "tile" else "tiles"}.", 13, color = NightSky.mist)
        }
        game.moves == 0 -> Txt("Tap a stack to pick it up, then tap an empty cell. Matching tiles touching it pile on; ten of a colour fly away.", 13, color = NightSky.mist, align = TextAlign.Center)
    }
}

@Composable
private fun OverCard(game: HexesGame, actions: Boolean, onAnother: () -> Unit, onDone: () -> Unit) =
    Column(Modifier.padding(24.dp).widthIn(max = 440.dp).fillMaxWidth().glow(RoundedCornerShape(22.dp), Color.Black.a(0.5f), 20.dp, 8.dp)
        .panel(NightSky.midnight.a(0.96f), NightSky.starlight.a(0.45f), 22.dp, padding = 22.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Ic(Sym.sparkles, 24, NightSky.moon)
            Spell(if (game.cleared) "Board cleared!" else "The spell is spent", 26, weight = FontWeight.Bold, italic = true, modifier = Modifier.weight(1f, fill = false), shrink = 0.6f)
            Ic(Sym.sparkles, 24, NightSky.moon)
        }
        Spell("${game.score}", 56, NightSky.moon, FontWeight.Bold)
        Txt(if (game.cleared) "Every tile flown, in ${count(game.moves, "move")}" else "${game.score} of ${game.total} tiles flown", 15, color = NightSky.mist)
        if (actions) Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(8.dp)) {
            FilledButton("Another Board", NightSky.starlight.a(0.9f), NightSky.midnight, onClick = onAnother)
            TintedButton("Done", NightSky.starlight, onClick = onDone)
        }
        PastGamesLink(PastGame.Hexes)
    }
