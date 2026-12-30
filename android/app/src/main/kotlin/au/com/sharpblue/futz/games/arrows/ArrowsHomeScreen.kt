package au.com.sharpblue.futz.games.arrows

import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesRow
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route

/** Arrows' front page: carry on, or pick a level; how it's played. */
@Composable
fun ArrowsHomeScreen(store: ArrowsStore, navigator: Navigator) {
    var pending by remember { mutableStateOf<ArrowsLevel?>(null) }
    LaunchedEffect(Unit) { store.load() }
    fun start(level: ArrowsLevel) = go { if (store.start(level.id)) navigator.open(Route.ArrowsGame) }

    BlueprintScreen("Arrows", navigator::back) {
        FrontPage {
            Column(Modifier.padding(vertical = 10.dp), Arrangement.spacedBy(8.dp), Alignment.CenterHorizontally) {
                Ic(Sym.cube, 60, DrawingOffice.line)
                Lettering("Six sides, all points", 18)
            }
            store.inProgress?.let { game ->
                Row(Modifier.fillMaxWidth().press { navigator.open(Route.ArrowsGame) }.blueprintCard(highlighted = true), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                        Lettering("Back to the cube", 17)
                        Txt("${game.level.name} · ${game.arrows.size} of ${game.total} arrows left", 15, color = DrawingOffice.faint)
                    }
                    Ic(Sym.play, 32, DrawingOffice.highlighter)
                }
            }
            PastGamesRow(PastGame.Arrows)
            val catalog = store.catalog
            if (catalog == null) CircularProgressIndicator(Modifier.padding(16.dp))
            catalog?.levels?.forEach { entry -> LevelRow(entry) { if (store.inProgress != null) pending = entry.level else start(entry.level) } }
            Column(Modifier.fillMaxWidth().blueprintCard(), Arrangement.spacedBy(10.dp)) {
                Lettering("How to play", 16)
                val tint = DrawingOffice.highlighter
                Rule(Sym.tap, tint, "Tap an arrow and it slides the way its head points. When the head hits the edge of the side it's on, the arrow's gone.")
                Rule(Sym.close, tint, "If it hits another arrow, it flashes red and goes back where it was. That's a miss.")
                Rule(Sym.turn, tint, "Arrows bend round the cube's edges, so what's in the way may have its head on another side.")
                Rule(Sym.rotate, tint, "Drag to turn the cube, or tap a letter below it to turn to that side.")
                Rule(Sym.cube, tint, "Clear all six sides. You can't get stuck: there's always an arrow that can go.")
            }
        }
        BusyOverlay(store.busy)
    }
    pending?.let { Confirm("Start a new cube?", "Start", "The cube in progress will be lost.", { pending = null }) { start(it) } }
}

@Composable
private fun LevelRow(entry: ArrowsCatalog.Entry, onClick: () -> Unit) =
    Row(Modifier.fillMaxWidth().press(onClick = onClick).blueprintCard(), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Box(Modifier.size(50.dp).border(1.dp, DrawingOffice.line.a(0.6f)), Alignment.Center) { Lettering("${entry.level.size}×${entry.level.size}", 15) }
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            Lettering(entry.level.name, 17)
            Txt(entry.level.blurb, 12, color = DrawingOffice.faint)
            if (entry.cleared > 0) Txt("${entry.cleared} cleared" + when {
                entry.clean > 0 -> " · ${entry.clean} without a miss"
                entry.fewestMisses != null -> " · fewest misses ${entry.fewestMisses}"
                else -> ""
            } + entry.bestSeconds?.let { " · fastest ${formatDuration(it)}" }.orEmpty(), 12, color = DrawingOffice.highlighter)
        }
        Ic(Sym.chevronRight, 20, DrawingOffice.faint.a(0.7f))
    }
