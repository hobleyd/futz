package au.com.sharpblue.futz.games.anagram

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.a

private sealed interface Line {
    class Heading(val length: Int, val found: Int, val total: Int) : Line
    class Words(val words: List<AnagramGame.Word>, val columns: Int) : Line
}

/** Words grouped by length, shortest first, in as many equal columns as fit the widest of each. */
private fun lines(words: List<AnagramGame.Word>, width: Float): List<Line> =
    words.groupBy { it.length }.toSortedMap().flatMap { (length, group) ->
        val columns = maxOf(1, ((width + GAP) / (length * 11 + 14 + GAP)).toInt())
        listOf(Line.Heading(length, group.count { it.found || it.taken }, group.size)) + group.chunked(columns).map { Line.Words(it, columns) }
    }

private const val GAP = 6f

/**
 * Every word, by length. A word not found yet shows as a stroke per letter.
 * `highlight` is the word just found, to scroll to and light up.
 */
@Composable
fun WordList(words: List<AnagramGame.Word>, highlight: String?, modifier: Modifier = Modifier, onDefine: (String) -> Unit) = BoxWithConstraints(modifier.fillMaxSize()) {
    val lines = remember(words, maxWidth) { lines(words, maxWidth.value - 32) }
    val state = rememberLazyListState()
    val middle = constraints.maxHeight / 2
    var opened by remember { mutableStateOf(false) }
    LaunchedEffect(highlight, maxWidth) {
        val at = lines.indexOfFirst { line -> line is Line.Words && highlight != null && line.words.any { it.word == highlight } }
        // Shown for a word just found: straight to it.
        if (at >= 0) if (opened) state.animateScrollToItem(at, -middle) else state.scrollToItem(at, -middle)
        opened = true
    }
    LazyColumn(Modifier.fillMaxSize(), state, PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(GAP.dp)) {
        itemsIndexed(lines) { i, line ->
            when (line) {
                is Line.Heading -> Row(Modifier.padding(top = if (i == 0) 0.dp else 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                    Serif("${line.length} LETTERS", 12, Library.mahogany, bold = true, tracking = 1.5)
                    Serif("· ${line.found} of ${line.total}", 12, Library.faded, italic = true)
                    HorizontalDivider(Modifier.weight(1f), 0.75.dp, Library.gilt.a(0.35f))
                }
                is Line.Words -> Row(horizontalArrangement = Arrangement.spacedBy(GAP.dp)) {
                    for (word in line.words) WordCell(word, word.word != null && word.word == highlight, Modifier.weight(1f), onDefine)
                    repeat(line.columns - line.words.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
private fun WordCell(word: AnagramGame.Word, lit: Boolean, modifier: Modifier, onDefine: (String) -> Unit) {
    val scale by animateFloatAsState(if (lit) 1.1f else 1f, spring(0.6f, 400f), label = "lit")
    val text = word.word
    Box(modifier.clickable(null, null, text != null, onClickLabel = "show its definition") { text?.let(onDefine) }) {
        Box(Modifier.graphicsLayer { scaleX = scale; scaleY = scale; transformOrigin = TransformOrigin(0f, 0.5f) }
            .background(if (lit) Library.brightGilt.a(0.35f) else Color.Transparent, RoundedCornerShape(3.dp)).padding(horizontal = 5.dp, vertical = 3.dp)) {
            if (text != null) {
                val color = if (lit) Library.leather else if (word.found) Library.ink else if (word.taken) Library.rival else Library.stamp
                Serif(text.uppercase(), 16, color, bold = word.found || word.taken, italic = !word.found && !word.taken, tracking = 0.5, maxLines = 1, shrink = 0.6f)
            } else {
                // A blank to fill in, a stroke of the pen per letter.
                Row(Modifier.height(18.dp).clearAndSetSemantics { contentDescription = "${word.length}-letter word, not found yet" }, Arrangement.spacedBy(2.5.dp), Alignment.Bottom) {
                    repeat(word.length) { Box(Modifier.size(8.5.dp, 1.25.dp).background(Library.faded.a(0.45f))) }
                }
            }
        }
    }
}
