package au.com.sharpblue.futz.games.lab

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesRow
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route

/** Mad Lab's front page: carry on, or pick a level. */
@Composable
fun LabHomeScreen(store: LabStore, navigator: Navigator) {
    var pending by remember { mutableStateOf<LabLevel?>(null) }
    LaunchedEffect(Unit) { store.load() }
    fun start(level: LabLevel) = go { if (store.start(level.id)) navigator.open(Route.LabGame) }

    LabScreen({ LabNote("Mad Lab", 20) }, navigator::back) {
        FrontPage {
            Column(Modifier.padding(vertical = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
                Box(Modifier.glow(CircleShape, Lab.glow.a(0.25f), 24.dp)) { Ic(Sym.testtube, 52, Lab.glow) }
                LabNote("Sort the reagents", 24)
                Txt("Pour until every flask holds one reagent. A reagent only goes on its own kind, or into an empty flask.", 13, color = Lab.quiet, align = TextAlign.Center)
            }
            store.inProgress?.let { game ->
                Row(Modifier.fillMaxWidth().press { navigator.open(Route.LabGame) }.labPanel(Lab.glow.a(0.6f)), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                        Txt("Back to the bench", 17, weight = FontWeight.SemiBold)
                        Txt("${game.level.name} · ${count(game.moves, "move")} so far", 15, color = Lab.quiet)
                    }
                    Ic(Sym.play, 32, Lab.glow)
                }
            }
            PastGamesRow(PastGame.Lab)
            val catalog = store.catalog
            if (catalog == null) CircularProgressIndicator(Modifier.padding(16.dp))
            catalog?.levels?.forEach { entry ->
                LevelRow(entry) { if (store.inProgress != null) pending = entry.level else start(entry.level) }
            }
        }
        BusyOverlay(store.busy)
    }
    pending?.let { Confirm("Start a new experiment?", "Start", "The rack on the bench will be lost.", { pending = null }) { start(it) } }
}

@Composable
private fun LevelRow(entry: LabCatalog.Entry, onClick: () -> Unit) =
    Row(Modifier.fillMaxWidth().press(label = "start a rack of ${entry.level.colours} reagents", onClick = onClick).labPanel(),
        Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        // A swatch of the level's reagents.
        Row(Modifier.width(84.dp), Arrangement.spacedBy(2.dp)) {
            repeat(entry.level.colours) { Box(Modifier.size(4.dp, 26.dp).background(Reagent.of(it).color, CircleShape)) }
        }
        Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            Txt(entry.level.name, 17, weight = FontWeight.SemiBold)
            Txt(entry.level.blurb, 12, color = Lab.quiet)
            if (entry.solved > 0) Txt(listOfNotNull("${entry.solved} solved", if (entry.clean > 0) "${entry.clean} without hints" else null,
                entry.bestMoves?.let { "best ${count(it, "move")}" }).joinToString(" · "), 12, color = Lab.glow)
        }
        Ic(Sym.chevronRight, 20, Color.White.a(0.3f))
    }
