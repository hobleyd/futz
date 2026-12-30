package au.com.sharpblue.futz.history

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route
import kotlinx.coroutines.CancellationException
import java.text.DateFormat
import java.util.Date

/** Where the app is, for what opens a game's past results. Null where there's nowhere to go, as in a match. */
val LocalNavigator = staticCompositionLocalOf<Navigator?> { null }

/** On a game's front page: its past results. */
@Composable
fun PastGamesRow(game: PastGame) {
    val navigator = LocalNavigator.current ?: return
    val look = game.look
    Row(with(look) { Modifier.fillMaxWidth().press { navigator.open(Route.History(game)) }.card() }, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Ic(Sym.chart, 24, look.accent)
        look.words("Past games", 17, look.ink, Modifier.weight(1f))
        Ic(Sym.chevronRight, 20, look.faint)
    }
}

/** On what a game shows when it's over: its past results, this one highlighted. Not in a match, which doesn't count. */
@Composable
fun PastGamesLink(game: PastGame) {
    val navigator = LocalNavigator.current ?: return
    if (inMatch) return
    val look = game.look
    Row(Modifier.press { navigator.open(Route.History(game)) }.padding(horizontal = 12.dp, vertical = 8.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        Ic(Sym.chart, 20, look.accent)
        look.words("Past games", 16, look.ink, Modifier)
    }
}

/** How each go at a game went, on a graph, with the latest picked out. */
@Composable
fun HistoryScreen(game: PastGame, service: HistoryService, onBack: () -> Unit) {
    var history by remember { mutableStateOf<History?>(null) }
    var failed by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(game) {
        try {
            history = service.results(game)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            failed = e.message ?: "Something went wrong"
        }
    }
    val look = game.look
    look.screen(onBack) {
        FrontPage(14.dp) {
            val past = history
            when {
                failed != null -> Txt(failed.orEmpty(), 15, color = look.faint)
                past == null -> CircularProgressIndicator(Modifier.padding(16.dp), look.accent)
                past.levels.isEmpty() -> Column(with(look) { Modifier.fillMaxWidth().page() }, Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
                    Ic(Sym.chart, 40, look.faint)
                    look.words("Nothing here yet", 18, look.ink, Modifier)
                    Txt("Finish a game and it goes on the graph.", 15, color = look.faint)
                }
                else -> Results(past, look)
            }
        }
    }
}

@Composable
private fun Results(history: History, look: HistoryLook) {
    var id by rememberSaveable { mutableStateOf(history.latest) }
    var measure by rememberSaveable { mutableStateOf<String?>(null) }
    val level = history.levels.firstOrNull { it.id == id } ?: history.levels.first()
    val graph = level.graphs.firstOrNull { it.name == measure } ?: level.graphs.first()

    if (history.levels.size > 1) LevelPicker(history.levels, level, look) { id = it.id }
    if (level.graphs.size > 1) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (each in level.graphs) {
            val on = each === graph
            Box(Modifier.semantics { selected = on }.press { measure = each.name }.background(if (on) look.accent.a(0.22f) else Color.Transparent, CircleShape)
                .border(1.dp, if (on) look.accent else look.faint.a(0.5f), CircleShape).padding(horizontal = 16.dp, vertical = 8.dp)) {
                Txt(each.name, 15, color = look.ink, weight = FontWeight.SemiBold)
            }
        }
    }
    GraphCard(graph, look)
    Attempts(graph, look)
}

@Composable
private fun LevelPicker(levels: List<History.Level>, level: History.Level, look: HistoryLook, onPick: (History.Level) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Row(Modifier.press(label = "choose a level") { open = true }.padding(8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
            look.words(level.name, 20, look.ink, Modifier)
            Ic(Sym.unfold, 20, look.accent)
        }
        DropdownMenu(open, { open = false }) {
            for (each in levels) DropdownMenuItem({ Text(each.name) }, { open = false; onPick(each) }, trailingIcon = { if (each === level) Ic(Sym.check, 18) })
        }
    }
}

@Composable
private fun GraphCard(graph: History.Graph, look: HistoryLook) = Column(with(look) { Modifier.fillMaxWidth().page() }, Arrangement.spacedBy(12.dp)) {
    /** The result tapped, or the latest. */
    var picked by remember(graph) { mutableIntStateOf(graph.results.lastIndex) }
    val latest = graph.results.last()
    // These say what the marks on the graph are, too.
    Row(Modifier.fillMaxWidth()) {
        Figure("Latest", latest.text, look) { drawCircle(look.accent, 5 * density) }
        Figure("Best", graph.best.text, look) {
            drawLine(look.ink.a(0.7f), Offset(0f, center.y), Offset(size.width, center.y), 1.5f * density, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4 * density, 3 * density)))
        }
        Figure("Played", "${graph.count}", look)
    }
    Graph(graph, picked, look) { picked = it }
    val shown = graph.results[picked]
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Txt("${if (picked == graph.results.lastIndex) "Latest" else "Game ${shown.number}"}: ${shown.text}", 15, color = look.ink, weight = FontWeight.SemiBold)
        Txt(date(shown.at), 13, color = look.faint)
    }
    val few = if (graph.count > graph.results.size) "The last ${graph.results.size} of ${graph.count} games. " else ""
    Txt("$few${if (graph.lowerIsBetter) "Lower is better." else "Higher is better."}${if (graph.results.size > 1) " Tap or drag along the graph to see each one." else ""}", 13, color = look.faint)
}

@Composable
private fun RowScope.Figure(name: String, value: String, look: HistoryLook, key: (androidx.compose.ui.graphics.drawscope.DrawScope.() -> Unit)? = null) =
    Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(2.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
            key?.let { Canvas(Modifier.size(14.dp, 10.dp), it) }
            Txt(name, 12, color = look.faint, weight = FontWeight.SemiBold)
        }
        Txt(value, 18, color = look.ink, weight = FontWeight.Bold, shrink = 0.6f)
    }

@Composable
private fun Graph(graph: History.Graph, picked: Int, look: HistoryLook, onPick: (Int) -> Unit) {
    val measurer = rememberTextMeasurer()
    val label = TextStyle(look.faint, 11.sp, fontFeatureSettings = "tnum")
    val side = remember(graph, look) { graph.marks.map { measurer.measure(it.text, label) } }
    val latest = graph.results.last()
    val pick by rememberUpdatedState(onPick)
    Canvas(Modifier.fillMaxWidth().height(222.dp)
        .semantics { contentDescription = "Graph of ${graph.results.size} games. Latest ${latest.text}, best ${graph.best.text}." }
        .pointerInput(graph) {
            val plot = GraphPlot(size.width.toFloat(), size.height.toFloat(), side.maxOf { it.size.width }.toFloat(), density)
            detectTapGestures { pick(graph.nearest(plot.along(it.x))) }
        }
        .pointerInput(graph) {
            val plot = GraphPlot(size.width.toFloat(), size.height.toFloat(), side.maxOf { it.size.width }.toFloat(), density)
            detectHorizontalDragGestures { change, _ -> change.consume(); pick(graph.nearest(plot.along(change.position.x))) }
        }) {
        val plot = GraphPlot(size.width, size.height, side.maxOf { it.size.width }.toFloat(), density)
        fun at(index: Int) = Offset(plot.x(graph.along(index)), plot.y(graph.height(graph.results[index].value)))

        graph.marks.zip(side) { mark, text ->
            val y = plot.y(graph.height(mark.value))
            drawLine(look.faint.a(0.25f), Offset(plot.left, y), Offset(size.width, y), density)
            drawText(text, topLeft = Offset(plot.left - 6 * density - text.size.width, y - text.size.height / 2))
        }
        ends(graph, measurer, label, plot)
        val best = plot.y(graph.height(graph.best.value))
        drawLine(look.ink.a(0.7f), Offset(plot.left, best), Offset(size.width, best), 1.5f * density, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4 * density, 3 * density)))

        val last = graph.results.lastIndex
        val line = Path().apply { for (i in 0..last) at(i).let { if (i == 0) moveTo(it.x, it.y) else lineTo(it.x, it.y) } }
        drawPath(line, look.faint.a(0.7f), style = Stroke(2 * density, cap = StrokeCap.Round, join = StrokeJoin.Round))
        // Smaller when there are more, so each can still be seen.
        val dot = (if (last < 25) 4f else 2.5f) * density
        for (i in 0 until last) drawCircle(look.faint, dot, at(i))
        if (picked != last) {
            drawLine(look.ink.a(0.4f), Offset(at(picked).x, plot.top), Offset(at(picked).x, plot.bottom), density)
            drawCircle(look.ink, dot + 2 * density, at(picked))
        }
        val end = at(last)
        drawCircle(look.accent.a(0.25f), 13 * density, end)
        drawCircle(look.ground, 9 * density, end)
        drawCircle(look.accent, 7 * density, end)
    }
}

/** The numbers of the first game shown and the last, under them. */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.ends(graph: History.Graph, measurer: TextMeasurer, style: TextStyle, plot: GraphPlot) {
    for (i in listOf(0, graph.results.lastIndex).distinct()) {
        val text = measurer.measure("Game ${graph.results[i].number}", style)
        val x = (plot.x(graph.along(i)) - text.size.width / 2f).coerceIn(plot.left, size.width - text.size.width)
        drawText(text, topLeft = Offset(x, size.height - text.size.height))
    }
}

/** Where the graph goes in its space: the marks up the left, the games' numbers underneath. In pixels. */
class GraphPlot(width: Float, height: Float, labels: Float, density: Float) {
    val left = labels + 6 * density
    val top = 14 * density
    val bottom = height - 32 * density
    private val first = left + 14 * density
    private val last = width - 16 * density

    fun x(along: Float) = first + (last - first) * along
    fun y(up: Float) = bottom + (top - bottom) * up
    /** `x`, the other way. */
    fun along(x: Float) = ((x - first) / (last - first)).coerceIn(0f, 1f)
}

/** The same in words, latest first. */
@Composable
private fun Attempts(graph: History.Graph, look: HistoryLook) = Column(with(look) { Modifier.fillMaxWidth().page() }) {
    graph.results.asReversed().forEachIndexed { i, result ->
        if (i > 0) HorizontalDivider(color = look.faint.a(0.2f))
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(vertical = 9.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Box(Modifier.size(10.dp).background(if (i == 0) look.accent else Color.Transparent, CircleShape))
            Column(Modifier.weight(1f), Arrangement.spacedBy(1.dp)) {
                Txt(if (i == 0) "Game ${result.number}, the latest" else "Game ${result.number}", 15, color = look.ink, weight = if (i == 0) FontWeight.Bold else null)
                Txt(date(result.at), 12, color = look.faint)
            }
            if (result.value == graph.best.value) Ic(Sym.star, 16, look.ink, label = "Best")
            Txt(result.text, 15, color = look.ink, weight = if (i == 0) FontWeight.Bold else FontWeight.SemiBold)
        }
    }
}

private fun date(at: Long): String = DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(at * 1000))
