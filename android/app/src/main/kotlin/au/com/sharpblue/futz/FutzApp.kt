package au.com.sharpblue.futz

import android.app.Application
import android.content.Context
import android.os.Build
import android.provider.Settings
import androidx.core.content.edit
import au.com.sharpblue.futz.core.Celebration
import au.com.sharpblue.futz.core.Engine
import au.com.sharpblue.futz.core.GameStore
import au.com.sharpblue.futz.core.appScope
import au.com.sharpblue.futz.core.go
import au.com.sharpblue.futz.games.anagram.AnagramStore
import au.com.sharpblue.futz.games.anagram.EngineAnagramService
import au.com.sharpblue.futz.games.arrows.ArrowsStore
import au.com.sharpblue.futz.games.arrows.EngineArrowsService
import au.com.sharpblue.futz.games.blocks.BlocksStore
import au.com.sharpblue.futz.games.blocks.EngineBlocksService
import au.com.sharpblue.futz.games.bus.BusStore
import au.com.sharpblue.futz.games.bus.EngineBusService
import au.com.sharpblue.futz.games.hexes.EngineHexesService
import au.com.sharpblue.futz.games.hexes.HexesStore
import au.com.sharpblue.futz.games.lab.EngineLabService
import au.com.sharpblue.futz.games.lab.LabStore
import au.com.sharpblue.futz.games.sudoku.EngineSudokuService
import au.com.sharpblue.futz.games.sudoku.SudokuStore
import au.com.sharpblue.futz.history.EngineHistoryService
import au.com.sharpblue.futz.home.Navigator
import au.com.sharpblue.futz.home.Route
import au.com.sharpblue.futz.match.MatchCoordinator
import au.com.sharpblue.futz.match.MatchIdentity
import au.com.sharpblue.futz.match.MatchSession
import au.com.sharpblue.futz.match.NsdFinder
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.CoroutineStart
import java.io.File
import kotlin.random.Random

class FutzApp : Application() {
    val stores by lazy { Stores(this) }
}

/** Every game's store, and where the app is: they outlive the activity, which Android remakes as it likes. */
class Stores(app: Application) {
    private val folder = app.filesDir.resolve("Futz")
    private val engine = Engine(folder, Celebration::beat)
    private val dictionary = Dictionary(app)

    val navigator = Navigator()
    val sudoku = SudokuStore(EngineSudokuService(engine))
    val anagram = AnagramStore(EngineAnagramService(engine, dictionary::path))
    val lab = LabStore(EngineLabService(engine))
    val blocks = BlocksStore(EngineBlocksService(engine))
    val hexes = HexesStore(EngineHexesService(engine))
    val bus = BusStore(EngineBusService(engine))
    val arrows = ArrowsStore(EngineArrowsService(engine))

    val history = EngineHistoryService(engine)

    /** Matches run on an engine of their own: its own saves and stats, apart from your own games'. */
    val match = MatchCoordinator(Engine(folder.resolve("Match")), dictionary::path,
        MatchSession(NsdFinder(app, appScope), SavedIdentity(app), appScope), appScope, BuildConfig.VERSION_NAME)

    private val all: List<GameStore> = listOf(sudoku, anagram, lab, blocks, hexes, bus, arrows) + match.stores

    init {
        match.onStart = { navigator.open(Route.MatchGame) }
    }

    /** The saved games, for the home screen to say which are unfinished. */
    val loading = appScope.async(start = CoroutineStart.LAZY) {
        listOf(go { sudoku.load() }, go { anagram.load() }, go { lab.load() }, go { blocks.load() }, go { hexes.load() }, go { bus.load() }, go { arrows.load() })
            .forEach { it.join() }
    }

    /** What went wrong, wherever it did. */
    val error: String? get() = all.firstNotNullOfOrNull { it.error }

    fun clearErrors() = all.forEach { it.error = null }
}

/** The dictionary, which the engine reads as a file: copied out of the app the first time, and after an update. */
private class Dictionary(private val app: Application) {
    private val copy = appScope.async(Dispatchers.IO, CoroutineStart.LAZY) {
        // It isn't in git, so a build may be without one.
        if (app.assets.list("")?.contains(NAME) != true) return@async null
        val saved = app.getSharedPreferences("dictionary", Context.MODE_PRIVATE)
        val file = app.noBackupFilesDir.resolve(NAME)
        val installed = app.packageManager.getPackageInfo(app.packageName, 0).lastUpdateTime
        if (!file.exists() || saved.getLong("installed", 0) != installed) {
            val part = File(file.path + ".part")
            app.assets.open(NAME).use { from -> part.outputStream().use(from::copyTo) }
            part.renameTo(file)
            saved.edit(commit = true) { putLong("installed", installed) }
        }
        file.path
    }

    suspend fun path(): String? = copy.await()

    private companion object {
        const val NAME = "dict.db"
    }
}

private class SavedIdentity(private val app: Application) : MatchIdentity {
    private val saved = app.getSharedPreferences("match", Context.MODE_PRIVATE)

    override val id: String = saved.getString("id", null) ?: "%08x".format(Random.nextInt()).also { saved.edit { putString("id", it) } }

    override var name: String
        get() = saved.getString("name", null)?.ifEmpty { null } ?: Settings.Global.getString(app.contentResolver, Settings.Global.DEVICE_NAME) ?: Build.MODEL
        set(value) = saved.edit { putString("name", value) }
}
