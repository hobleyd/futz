package au.com.sharpblue.futz.games.sudoku

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesRow
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route

/**
 * Sudoku's front page: carry on, type in a puzzle, or pick a rule and get a
 * puzzle that needs it. Rules are grouped by tier, easiest first.
 */
@Composable
fun SudokuHomeScreen(store: SudokuStore, navigator: Navigator) {
    var pending by remember { mutableStateOf<SudokuCatalog.Rule?>(null) }
    LaunchedEffect(Unit) { store.load() }
    fun start(rule: SudokuCatalog.Rule) = go { if (store.start(rule.id)) navigator.open(Route.SudokuGame) }

    BlackboardScreen({ Chalked("Sudoku", 20, weight = FontWeight.Bold) }, navigator::back) {
        FrontPage(20.dp) {
            Column(Modifier.padding(vertical = 8.dp), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
                Chalked("x² − 45x + ∑ = ?", 28, weight = FontWeight.Bold, modifier = Modifier.clearAndSetSemantics {})
                Chalked("Think it through. Wild hair optional.", 16, Chalk.yellow, FontWeight.Light)
            }
            store.inProgress?.let { game ->
                Group(Chalk.yellow.a(0.1f)) {
                    Row(Modifier.fillMaxWidth().press { navigator.open(Route.SudokuGame) }.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f), Arrangement.spacedBy(2.dp)) {
                            Chalked("Back to the blackboard", 18, Chalk.yellow, FontWeight.Bold)
                            Chalked("${game.technique?.name ?: "Your puzzle"} · ${formatDuration(store.elapsed())}", 14, Chalk.white.a(0.75f), FontWeight.Light)
                        }
                        Ic(Sym.play, 32, Chalk.yellow)
                    }
                }
            }
            Section(footer = "Type, paste or scan one from a newspaper or a book. Futz works out which rules it needs, and hints the same way.") {
                Row(Modifier.fillMaxWidth().press { navigator.open(Route.SudokuEnter) }.padding(16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                    Ic(Sym.compose, 24, Chalk.yellow)
                    Chalked("Bring your own problem", 17, modifier = Modifier.weight(1f))
                    Ic(Sym.chevronRight, 20, Chalk.white.a(0.4f))
                }
            }
            PastGamesRow(PastGame.Sudoku)
            val catalog = store.catalog
            if (catalog == null) CircularProgressIndicator(color = Chalk.yellow)
            catalog?.tiers?.forEachIndexed { n, tier ->
                Section("§${n + 1}  ${tier.name}", tier.blurb) {
                    tier.rules.forEachIndexed { i, rule ->
                        if (i > 0) HorizontalDivider(Modifier.padding(start = 16.dp), color = Chalk.white.a(0.12f))
                        RuleRow(rule, { navigator.open(Route.SudokuRule(rule.technique)) }) {
                            if (store.inProgress != null) pending = rule else start(rule)
                        }
                    }
                }
            }
        }
        BusyOverlay(store.busy)
    }
    pending?.let { rule ->
        Confirm("Start a new puzzle?", "Start ${rule.technique.name}", "The puzzle you're part-way through will be lost.", { pending = null }) { start(rule) }
    }
}

@Composable
private fun Group(fill: Color = Chalk.white.a(0.06f), content: @Composable ColumnScope.() -> Unit) =
    Column(Modifier.fillMaxWidth().background(fill, RoundedCornerShape(12.dp)), content = content)

@Composable
private fun Section(title: String? = null, footer: String, rows: @Composable ColumnScope.() -> Unit) =
    Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
        title?.let { Chalked(it, 17, Chalk.yellow, FontWeight.Bold, Modifier.padding(horizontal = 16.dp).semantics { heading() }) }
        Group(content = rows)
        Chalked(footer, 13, Chalk.white.a(0.6f), FontWeight.Light, Modifier.padding(horizontal = 16.dp))
    }

@Composable
private fun RuleRow(rule: SudokuCatalog.Rule, onInfo: () -> Unit, onPlay: () -> Unit) = Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
    val name = rule.technique.name
    Column(Modifier.weight(1f).press(scale = 0.98f, label = "start a puzzle that needs $name", onClick = onPlay).padding(start = 16.dp, top = 11.dp, bottom = 11.dp),
        Arrangement.spacedBy(3.dp)) {
        Chalked(name, 17, weight = FontWeight.Bold)
        Chalked(rule.technique.summary, 13, Chalk.white.a(0.7f), FontWeight.Light)
        if (rule.solved > 0) Chalked(listOfNotNull(
            "${rule.solved} solved",
            if (rule.clean > 0) "${rule.clean} without hints" else null,
            rule.bestSeconds?.let { "best ${formatDuration(it)}" },
        ).joinToString(" · "), 12, Chalk.blue)
    }
    IconButton(onInfo) { Icon(Sym.info, "About $name", tint = Chalk.yellow) }
}
