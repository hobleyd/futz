package au.com.sharpblue.futz.games.anagram

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.EngineError
import au.com.sharpblue.futz.core.a

/**
 * A word's definition from the SharpBlue dictionary: its meanings with
 * examples, then each word it's a form of ("Plural of ROUND") and theirs.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DefinitionSheet(word: String, service: AnagramService, onDismiss: () -> Unit) {
    var definition by remember(word) { mutableStateOf<WordDefinition?>(null) }
    var error by remember(word) { mutableStateOf<String?>(null) }
    LaunchedEffect(word) {
        try {
            definition = service.define(word)
        } catch (e: EngineError) {
            error = e.message
        }
    }
    ModalBottomSheet(onDismiss, containerColor = Library.parchment, contentColor = Library.ink) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, bottom = 32.dp), Arrangement.spacedBy(16.dp)) {
            Serif("From the dictionary", 14, Library.faded, italic = true, modifier = Modifier.align(Alignment.CenterHorizontally))
            val found = definition
            if (found != null) {
                Serif(word.uppercase(), 30, bold = true, tracking = 1)
                HorizontalDivider(thickness = 0.75.dp, color = Library.gilt.a(0.5f))
                if (found.isEmpty) Serif("The dictionary has no definition for this word.", 17, Library.faded, italic = true)
                else Meanings(found, 0)
            } else if (error != null) {
                Serif(error.orEmpty(), 17, Library.faded)
            } else {
                CircularProgressIndicator(Modifier.align(Alignment.CenterHorizontally), Library.mahogany)
            }
        }
    }
}

@Composable
private fun Meanings(definition: WordDefinition, depth: Int, modifier: Modifier = Modifier): Unit = Column(modifier, Arrangement.spacedBy(14.dp)) {
    definition.senses.forEachIndexed { i, sense ->
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Serif("${i + 1}.", 17, Library.gilt, bold = true, modifier = Modifier.widthIn(min = 22.dp), align = TextAlign.End)
            Column(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
                Serif(sense.text, 18)
                for (example in sense.examples) Serif("“$example”", 16, Library.faded, italic = true)
            }
        }
    }
    for (link in definition.links) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        val size = if (depth == 0) 18 else 16
        FlowRow(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            Serif(link.relation, size, italic = true)
            Serif(link.definition.word.uppercase(), size, bold = true)
            link.note?.let { Serif("($it)", 15, Library.faded) }
        }
        if (!link.definition.isEmpty) Meanings(link.definition, depth + 1, Modifier.drawBehind {
            drawRect(Library.gilt.a(0.45f), Offset.Zero, Size(2 * density, this.size.height))
        }.padding(start = 12.dp))
    }
}
