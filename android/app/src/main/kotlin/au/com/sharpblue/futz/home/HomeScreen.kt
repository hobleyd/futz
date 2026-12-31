package au.com.sharpblue.futz.home

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import au.com.sharpblue.futz.BuildConfig
import au.com.sharpblue.futz.Stores
import au.com.sharpblue.futz.core.*
import kotlinx.coroutines.delay

/** A game on the home screen. */
private class GameEntry(val route: Route, val name: String, val blurb: String, val icon: ImageVector, val tint: Color, val badge: String?)

/**
 * The list of games, in the devil's workshop (idle hands, and all that).
 * Each new game adds an entry here, and its routes to `Navigator.kt`.
 */
@Composable
fun HomeScreen(stores: Stores, navigator: Navigator) {
    fun entry(route: Route, name: String, blurb: String, icon: ImageVector, tint: Color, unfinished: Boolean) =
        GameEntry(route, name, blurb, icon, tint, if (unfinished) "Unfinished business" else null)

    // Alphabetical, so a new game can be added anywhere in the list.
    val games = listOf(
        entry(Route.Sudoku, "Sudoku", "Puzzles sorted by the rules they need, and hints that name the rule, not the answer.",
            Sym.root, rgb(0.16, 0.30, 0.26), stores.sudoku.inProgress != null),
        entry(Route.Anagram, "Anagrams", "A quiet hour in the reading room: trace words round a wheel of letters until every one is shelved.",
            Sym.books, rgb(0.64, 0.52, 0.37), stores.anagram.inProgress != null),
        entry(Route.Lab, "Mad Lab", "Pour bubbling reagents between flasks until each holds just one. Mwahaha.",
            Sym.testtube, rgb(0.20, 0.78, 0.35), stores.lab.inProgress != null),
        entry(Route.Blocks, "Toy Blocks", "Drag wooden pieces onto the tray. Fill a row or column to clear it; clear several at once to multiply.",
            Sym.blocks, rgb(0.93, 0.30, 0.27), stores.blocks.inProgress != null),
        entry(Route.Hexes, "Hexes", "Move stacks of jewel-bright tiles round a honeycomb. Ten of a colour and they fly off into the night.",
            Sym.hexagon, rgb(0.40, 0.22, 0.68), stores.hexes.inProgress != null),
        entry(Route.Bus, "Bus Stop", "Two queues, three stops, and people who'll only board a bus that matches their outfit.",
            Sym.bus, rgb(0.84, 0.14, 0.16), stores.bus.inProgress != null),
        entry(Route.Arrows, "Arrows", "A cube covered in arrows. Tap them off it one by one, but look where they're pointing first.",
            Sym.cube, rgb(0.13, 0.33, 0.63), stores.arrows.inProgress != null),
    ).sortedBy { it.name }
    val match = stores.match
    val headToHead = GameEntry(Route.Match, "Head to Head",
        "Play someone nearby on the same game at once. First to finish wins; in Anagrams, each word goes to whoever finds it first.",
        Sym.people, Workshop.oxblood, if (match.connected) "Playing ${match.opponentName}" else null)

    Box(Modifier.fillMaxSize()) {
        BarIcons(light = true)
        WorkshopBackground()
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).windowInsetsPadding(WindowInsets.safeDrawing)) {
            Comfortable(1120.dp) {
                Column(Modifier.fillMaxWidth().padding(16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
                    Header()
                    Spacer(Modifier.height(0.dp))
                    // One column on a phone, two or three on a tablet.
                    BoxWithConstraints(Modifier.fillMaxWidth()) {
                        val columns = maxOf(1, ((maxWidth + 14.dp) / (330.dp + 14.dp)).toInt())
                        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                            for (row in games.chunked(columns)) Row(Modifier.height(IntrinsicSize.Max), Arrangement.spacedBy(14.dp)) {
                                for (game in row) GameCard(game, Modifier.weight(1f).fillMaxHeight()) { navigator.open(game.route) }
                                repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                            }
                        }
                    }
                    GameCard(headToHead, Modifier.padding(top = 10.dp).fillMaxWidth()) { navigator.open(Route.Match) }
                    Row(Modifier.padding(vertical = 10.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                        Ic(Sym.flame, 16, Workshop.smoke)
                        Txt("More mischief to come.", 15, color = Workshop.smoke, family = Fonts.didone, italic = true)
                    }
                    Txt("Version ${BuildConfig.VERSION_NAME}", 12, color = Workshop.smoke.a(0.8f))
                }
            }
        }
    }
}

/** "Futz", the proverb, and an hourglass turning over: time, well wasted. */
@Composable
private fun Header() = Column(Modifier.fillMaxWidth().padding(top = 24.dp), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
    val still = LocalReduceMotion.current
    val turn = remember { Animatable(0f) }
    // Between turns nothing moves, so nothing's drawn.
    val turning = !still && !LocalResting.current
    LaunchedEffect(turning) {
        turn.snapTo(0f)
        while (turning) {
            turn.snapTo(0f)
            turn.animateTo(360f, tween(1100, easing = LinearEasing))
            delay(3900)
        }
    }
    Ic(Sym.hourglass, 30, Workshop.brass, Modifier.graphicsLayer { rotationZ = if (still) 0f else turn.value })
    BasicText("Futz", Modifier.semantics { heading() }, TextStyle(
        brush = vertical(Workshop.ash, Workshop.flame), fontSize = 64.sp, lineHeight = 76.sp, fontFamily = Fonts.didone, fontWeight = FontWeight.Bold,
        shadow = Shadow(Workshop.ember.a(0.45f), blurRadius = 14 * 2 * LocalDensity.current.density)))
    Txt("Idle hands are the devil's workshop.", 17, color = Workshop.ash.a(0.85f), family = Fonts.didone, italic = true, align = TextAlign.Center)
    Txt("SO KEEP THEM BUSY.", 10, color = Workshop.smoke, tracking = 1.5)
}

/**
 * A game, as a tag on the workbench: its own icon and colour (each game has
 * its own look inside), on charred wood with a brass edge.
 */
@Composable
private fun GameCard(entry: GameEntry, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    Row(modifier.press(onClick = onClick)
        .glow(shape, Color.Black.a(0.5f), 8.dp, 4.dp)
        .background(diagonal(Workshop.char.a(0.92f), Workshop.soot.a(0.92f)), shape)
        .border(1.dp, Workshop.brass.a(0.3f), shape)
        .padding(16.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        val tile = RoundedCornerShape(14.dp)
        Box(Modifier.size(60.dp).background(entry.tint.gradient, tile).border(1.dp, Workshop.brass.a(0.35f), tile), Alignment.Center) {
            Ic(entry.icon, 34, Color.White)
        }
        Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
            Txt(entry.name, 24, color = Workshop.ash, family = Fonts.didone, weight = FontWeight.Bold)
            entry.badge?.let {
                Row(Modifier.background(Workshop.ember.a(0.18f), CircleShape).padding(horizontal = 7.dp, vertical = 3.dp),
                    Arrangement.spacedBy(4.dp), Alignment.CenterVertically) {
                    Ic(Sym.flame, 13, Workshop.flame)
                    Txt(it, 11, color = Workshop.flame, weight = FontWeight.SemiBold)
                }
            }
            Txt(entry.blurb, 15, color = Workshop.smoke)
        }
        Ic(Sym.chevronRight, 22, Workshop.brass.a(0.7f))
    }
}
