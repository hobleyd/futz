package au.com.sharpblue.futz.games.sudoku

import android.app.Activity
import android.content.ClipboardManager
import android.net.Uri
import androidx.activity.compose.LocalActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.activity.result.contract.ActivityResultContracts.StartIntentSenderForResult
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/** Typing, pasting or photographing a puzzle from elsewhere, to see which rules it needs and to play it here with hints. */
@Composable
fun EnterPuzzleScreen(store: SudokuStore, navigator: Navigator) {
    var values by rememberSaveable { mutableStateOf(IntArray(81)) }
    var selected by rememberSaveable { mutableIntStateOf(0) }
    var grade by remember { mutableStateOf<SudokuGrade?>(null) }
    var problem by remember { mutableStateOf<String?>(null) }
    /** What the last scan read, shown under the board to check it against. */
    var scan by remember { mutableStateOf<PuzzleScanner.Result?>(null) }
    var scanning by remember { mutableStateOf(false) }
    var replacing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val activity = LocalActivity.current

    val puzzle = values.joinToString("") { if (it == 0) "." else "$it" }
    val clues = values.count { it != 0 }

    fun set(new: IntArray) {
        values = new
        grade = null
        problem = null
    }
    fun put(d: Int) {
        val at = selected
        set(values.copyOf().also { it[at] = if (it[at] == d) 0 else d })
        if (d != 0 && at < 80) selected = at + 1
    }
    /** Takes the first 81 digits and dots (or zeros) from the clipboard. */
    fun paste() {
        val clip = context.getSystemService(ClipboardManager::class.java).primaryClip
        val text = clip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(context)?.filter { it in "0123456789._" } ?: ""
        if (text.length < 81) problem = "The clipboard doesn't hold a puzzle: it needs 81 digits, with 0 or . for the empty cells."
        else set(IntArray(81) { text[it].digitToIntOrNull() ?: 0 })
    }
    /** Fills the board with what the photo reads as, for the person to check. */
    fun read(photo: Uri) = scope.launch {
        scanning = true
        try {
            val result = PuzzleScanner.scan(context, photo)
            set(result.values.toIntArray())
            scan = result
            if (result.clues == 0) problem = "No digits found. Try again closer, square on, in good light."
            selected = maxOf(0, result.values.indexOf(0))
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            problem = "Couldn't read that photo."
        } finally {
            scanning = false
        }
    }
    fun check() = scope.launch {
        try {
            grade = store.service.grade(puzzle)
            problem = null
        } catch (e: EngineError) {
            grade = null
            problem = e.message
        }
    }
    fun play() = go { if (store.enter(puzzle)) navigator.path = listOf(Route.Sudoku, Route.SudokuGame) }

    val photos = rememberLauncherForActivityResult(PickVisualMedia()) { it?.let(::read) }
    val camera = rememberLauncherForActivityResult(StartIntentSenderForResult()) { result ->
        if (result.resultCode == Activity.RESULT_OK) GmsDocumentScanningResult.fromActivityResultIntent(result.data)?.pages?.firstOrNull()?.let { read(it.imageUri) }
    }
    /** Google Play services' document camera, which finds the page's edges and flattens the photo. */
    fun openCamera() {
        val options = GmsDocumentScannerOptions.Builder().setPageLimit(1).setGalleryImportAllowed(false)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG).setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_BASE).build()
        GmsDocumentScanning.getClient(options).getStartScanIntent(activity ?: return)
            .addOnSuccessListener { camera.launch(IntentSenderRequest.Builder(it).build()) }
            .addOnFailureListener { problem = "Couldn't open the camera. You can still take a photo with your camera app, then choose it here." }
    }

    BlackboardScreen({ Chalked("Your Puzzle", 18, weight = FontWeight.Bold) }, navigator::back, action = {
        TextButton({ check() }, enabled = clues >= 17) { Text("Grade") }
    }) {
        ScrollingPage {
            Comfortable(620.dp) {
                Column(Modifier.padding(vertical = 16.dp), Arrangement.spacedBy(14.dp)) {
                    val cells = values.mapIndexed { i, v -> SudokuCell(v, true, emptyList(), v != 0 && values.indices.any { it != i && values[it] == v && sees(it, i) }) }
                    BoardView(cells, selected, Modifier.padding(horizontal = 8.dp)) { selected = it }
                    Box(Modifier.padding(horizontal = 8.dp)) { NumberPad { put(it) } }
                    Row(Modifier.padding(horizontal = 16.dp)) {
                        ChalkControl("Clear Cell", Sym.eraser, tint = Chalk.yellow) { put(0) }
                        ChalkControl("Paste", Sym.paste, tint = Chalk.yellow) { paste() }
                        var choosing by remember { mutableStateOf(false) }
                        Box(Modifier.weight(1f)) {
                            Row { ChalkControl("Scan", Sym.scan, !scanning, Chalk.yellow) { choosing = true } }
                            DropdownMenu(choosing, { choosing = false }) {
                                DropdownMenuItem({ Text("Take photo") }, { choosing = false; openCamera() })
                                DropdownMenuItem({ Text("Choose photo") }, { choosing = false; photos.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly)) })
                            }
                        }
                        ChalkControl("Clear All", Sym.trash, tint = Chalk.red) {
                            set(IntArray(81))
                            scan = null
                        }
                    }
                    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp)) {
                        val graded = grade
                        val read = scan
                        if (problem != null) {
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Ic(Sym.warning, 20, Chalk.red)
                                Txt(problem.orEmpty(), 16, color = Chalk.red)
                            }
                        } else if (graded != null) {
                            Graded(graded)
                            ChalkButton("Play It") { if (store.inProgress != null) replacing = true else play() }
                        } else {
                            Txt(when {
                                read != null -> "Read ${count(read.clues, "digit")} from the photo. Check them against the photo below: tap a cell and a digit to fix it, " +
                                    "tap the same digit again to clear it." + if (clues < 17) " A puzzle needs at least 17 clues." else " Then tap Grade."
                                clues < 17 -> "Tap a cell, then a digit. ${count(clues, "clue")} so far; a puzzle needs at least 17."
                                else -> "$clues clues. Tap Grade to see which rules it needs."
                            }, 13, color = Chalk.white.a(0.65f))
                        }
                        if (read != null) {
                            Txt(if (read.foundGrid) "Your photo" else "Your photo (no grid found, so the whole photo was read)", 13, color = Chalk.white.a(0.65f))
                            Image(remember(read) { read.grid.asImageBitmap() }, "The photo that was read", Modifier.fillMaxWidth().clip(RoundedCornerShape(6.dp)), contentScale = ContentScale.FillWidth)
                        }
                    }
                }
            }
        }
        if (scanning) Column(Modifier.align(Alignment.Center).background(Chalk.deepSlate, RoundedCornerShape(14.dp)).padding(24.dp),
            Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
            CircularProgressIndicator()
            Txt("Reading the puzzle…", 16)
        }
        BusyOverlay(store.busy)
    }
    if (replacing) Confirm("Start this puzzle?", "Start", "The puzzle you're part-way through will be lost.", { replacing = false }) { play() }
}

@Composable
private fun Graded(grade: SudokuGrade) {
    val rule = grade.technique
    Chalked(if (rule != null) "Needs ${rule.name}" else "Beyond these rules", 22, Chalk.yellow, FontWeight.Bold)
    Txt(if (rule != null) "${rule.tierName} · ${grade.clues} clues"
        else "The rules get part of the way; the rest takes longer chains of reasoning or trial and error.", 15, color = Chalk.white.a(0.65f))
    if (grade.uses.isNotEmpty()) RuleUses(grade.uses)
}
