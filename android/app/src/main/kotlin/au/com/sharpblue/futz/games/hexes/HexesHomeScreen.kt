package au.com.sharpblue.futz.games.hexes

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesRow
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** Hexes' front page: carry on, or pick a level; how it's played. */
@Composable
fun HexesHomeScreen(store: HexesStore, navigator: Navigator) {
    var pending by remember { mutableStateOf<HexesLevel?>(null) }
    LaunchedEffect(Unit) { store.load() }
    fun start(level: HexesLevel) = go { if (store.start(level.id)) navigator.open(Route.HexesGame) }

    NightScreen("Hexes", navigator::back) {
        FrontPage {
            Column(Modifier.padding(vertical = 6.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                // A little stack of every colour, rising like steps.
                Canvas(Modifier.padding(top = 8.dp).size(134.dp, 48.dp)) {
                    inDp { for (c in 0 until 6) for (k in 0..c % 3) hexTile(c, Offset(14 + c * 21f, 32 - k * 9f), 13f, 4f) }
                }
                Spell("Ten of a colour, and they fly", 22, NightSky.moon, italic = true, shrink = 0.7f)
            }
            store.inProgress?.let { game ->
                Row(Modifier.fillMaxWidth().press { navigator.open(Route.HexesGame) }.nightCard(highlighted = true), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                        Spell("Back to the board", 18)
                        Txt("${game.level.name} · ${game.score} of ${game.total} tiles flown", 15, color = NightSky.mist)
                    }
                    Ic(Sym.play, 32, NightSky.moon)
                }
            }
            PastGamesRow(PastGame.Hexes)
            val catalog = store.catalog
            if (catalog == null) CircularProgressIndicator(Modifier.padding(16.dp))
            catalog?.levels?.forEach { entry -> LevelRow(entry) { if (store.inProgress != null) pending = entry.level else start(entry.level) } }
            Column(Modifier.fillMaxWidth().nightCard(), Arrangement.spacedBy(10.dp)) {
                Spell("How to play", 17)
                Rule(Sym.tap, NightSky.moon, "Tap a stack to pick it up, then tap an empty cell. The tiles of one colour on top move there.")
                Rule(Sym.gather, NightSky.moon, "Every stack touching that cell with the same colour on top adds its top tiles to the pile.")
                Rule(Sym.sparkles, NightSky.moon, "Ten or more of one colour, and nothing else, fly off into the sky: a point each.")
                Rule(Sym.wand, NightSky.moon, "Whenever touching stacks show the same colour on top, they merge by themselves, onto whichever stack is the better place for them.")
                Rule(Sym.hexagon, NightSky.moon, "Empty the board to win. If every cell fills up, undo, or end the game for the points you have.")
            }
        }
        BusyOverlay(store.busy)
    }
    pending?.let { Confirm("Start a new board?", "Start", "The board in progress will be lost.", { pending = null }) { start(it) } }
}

@Composable
private fun LevelRow(entry: HexesCatalog.Entry, onClick: () -> Unit) =
    Row(Modifier.fillMaxWidth().press(label = "start a board of ${entry.level.colours} colours", onClick = onClick).nightCard(),
        Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        // A swatch of the level's colours, in a ring of little hexagons.
        Canvas(Modifier.size(50.dp)) {
            inDp {
                for (c in 0 until entry.level.colours) {
                    val angle = c / entry.level.colours.toFloat() * 2 * PI.toFloat() - PI.toFloat() / 2
                    drawPath(hexagon(Offset(25 + cos(angle) * 17, 25 + sin(angle) * 17), Size(10f, 11.5f)), Gem.of(c).color)
                }
            }
        }
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            Spell(entry.level.name, 18)
            Txt(entry.level.blurb, 12, color = NightSky.mist)
            if (entry.played > 0) Txt(listOfNotNull(
                "${entry.played} played",
                if (entry.cleared > 0) "${entry.cleared} cleared" else null,
                entry.best?.takeIf { entry.cleared == 0 }?.let { "best $it" },
                entry.bestMoves?.let { "best ${count(it, "move")}" },
            ).joinToString(" · "), 12, color = NightSky.moon)
        }
        Ic(Sym.chevronRight, 20, NightSky.mist.a(0.6f))
    }
