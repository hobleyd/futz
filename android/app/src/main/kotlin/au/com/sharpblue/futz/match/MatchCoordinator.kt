package au.com.sharpblue.futz.match

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.EngineCalling
import au.com.sharpblue.futz.core.GameStore
import au.com.sharpblue.futz.core.formatDuration
import au.com.sharpblue.futz.core.now
import au.com.sharpblue.futz.games.anagram.AnagramStore
import au.com.sharpblue.futz.games.anagram.EngineAnagramService
import au.com.sharpblue.futz.games.anagram.GridLimits
import au.com.sharpblue.futz.games.blocks.BlocksStore
import au.com.sharpblue.futz.games.blocks.EngineBlocksService
import au.com.sharpblue.futz.games.hexes.EngineHexesService
import au.com.sharpblue.futz.games.hexes.HexesStore
import au.com.sharpblue.futz.games.lab.EngineLabService
import au.com.sharpblue.futz.games.lab.LabStore
import au.com.sharpblue.futz.games.sudoku.EngineSudokuService
import au.com.sharpblue.futz.games.sudoku.SudokuStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlin.random.Random
import kotlin.random.nextULong

/**
 * A match against another phone: who it's against, the game the host picked,
 * how each player's game ended, and who won.
 *
 * Matches run on their own engine, in their own folder, so a match never
 * touches the game you're part-way through on your own (or its stats). Each
 * game has its own store on that engine, which the game's own screen shows.
 *
 * Both phones deal the game from the host's seed. Anagrams share one puzzle:
 * each word found is sent across, and if both find a word before hearing of
 * the other's, the host keeps it (both phones apply that rule, so they agree).
 * The other games race: each says when it's finished, and the times (from each
 * phone's own start) decide it.
 */
class MatchCoordinator(
    engine: EngineCalling, dictionary: suspend () -> String?, val session: MatchSession, private val scope: CoroutineScope, private val appVersion: String,
) {
    val sudoku = SudokuStore(EngineSudokuService(engine))
    val anagram = AnagramStore(EngineAnagramService(engine, dictionary))
    val lab = LabStore(EngineLabService(engine))
    val blocks = BlocksStore(EngineBlocksService(engine))
    val hexes = HexesStore(EngineHexesService(engine))
    val stores: List<GameStore> = listOf(sudoku, anagram, lab, blocks, hexes)

    data class Opponent(val name: String, val appVersion: String, val grid: GridLimits)

    var opponent by mutableStateOf<Opponent?>(null)
        private set
    /** This phone picks the games. */
    var isHost by mutableStateOf(false)
        private set
    /** The match being played, or last played. */
    var setup by mutableStateOf<MatchSetup?>(null)
        private set
    /** When it was dealt here, by [now]. */
    var startedAt by mutableStateOf<Double?>(null)
        private set
    var mine by mutableStateOf<MatchFinish?>(null)
        private set
    var theirs by mutableStateOf<MatchFinish?>(null)
        private set
    /** How far each player's got. */
    var myProgress by mutableStateOf<MatchProgress?>(null)
        private set
    var theirProgress by mutableStateOf<MatchProgress?>(null)
        private set
    /** The other player's board, as last sent (null in Anagrams: it's the same crossword). */
    var theirBoard by mutableStateOf<MatchBoard?>(null)
        private set
    private var myBoard: MatchBoard? = null
    /** The other player left (or the connection dropped). */
    var opponentLeft by mutableStateOf(false)
        private set
    var error by mutableStateOf<String?>(null)
    var starting by mutableStateOf(false)
        private set

    /** How big a crossword fits on this phone's match screen. */
    var gridLimits = GridLimits.phone
    /** A match has started: show it. */
    var onStart: (() -> Unit)? = null

    private var token = Random.nextULong()

    init {
        session.onConnect = { sayHello() }
        session.onDisconnect = { disconnected() }
        session.onMessage = ::received
        anagram.onFound = { word -> setup?.let { session.send(MatchMessage.Found(it.id, word)) } }
        anagram.onEndMatch = { setup?.let { session.send(MatchMessage.EndMatch(it.id)) } }
    }

    val connected: Boolean get() = session.opponent != null

    val opponentName: String get() = opponent?.name ?: session.opponent?.displayName ?: "Your opponent"

    // MARK: Connecting

    /** The lobby's open: look for phones nearby, and load what the game picker lists. */
    suspend fun enterLobby() = coroutineScope {
        if (!connected) session.startSearching()
        launch { sudoku.load() }
        launch { lab.load() }
        launch { hexes.load() }
        Unit
    }

    /** Left the lobby (back to the games): no more looking, and no match. */
    fun leave() {
        session.stop()
        reset()
        opponent = null
        setup = null
    }

    private fun sayHello() {
        opponent = null
        opponentLeft = false
        token = Random.nextULong()
        session.send(MatchMessage.Hello(session.name, PROTOCOL_VERSION, appVersion, gridLimits, session.invited, token))
    }

    private fun disconnected() {
        opponentLeft = true
        // In the lobby: look for someone else.
        if (setup == null) {
            opponent = null
            session.startSearching()
        }
    }

    // MARK: Messages

    private fun received(message: MatchMessage) {
        val current = setup?.id
        when (message) {
            is MatchMessage.Hello -> {
                if (message.protocolVersion != PROTOCOL_VERSION) {
                    error = "${message.name} has a different version of Futz (${message.appVersion}). Update both phones to play."
                    session.stop()
                    session.startSearching()
                    return
                }
                opponent = Opponent(message.name, message.appVersion, message.grid)
                anagram.opponentName = message.name
                // Whoever sent the invitation hosts; if both did, the higher token.
                isHost = if (session.invited != message.invited) session.invited else token > message.token
            }
            is MatchMessage.Start -> if (!isHost) {
                // At once, so what the host sends next finds it.
                reset()
                setup = message.setup
                scope.launch { deal(message.setup) }
            }
            is MatchMessage.Found -> if (message.match == current) scope.launch { anagram.opponentFound(message.word, winsTies = isHost) }
            is MatchMessage.Progress -> if (message.match == current) theirProgress = message.progress
            is MatchMessage.Board -> if (message.match == current) theirBoard = message.board
            is MatchMessage.Finished -> if (message.match == current) theirs = message.result
            is MatchMessage.EndMatch -> if (message.match == current) scope.launch { anagram.giveUp(fromOpponent = true) }
            MatchMessage.Lobby -> {
                reset()
                setup = null
            }
        }
    }

    // MARK: Playing

    /** The host's pick: both phones start it. `seed` is for trying things out; a match deals at random. */
    suspend fun start(game: MatchGame, seed: ULong? = null) {
        val opponent = opponent
        if (!isHost || opponent == null || starting) return
        val setup = MatchSetup(MatchSetup.newId(), game, seed ?: Random.nextLong(1L shl 53).toULong(),
            if (game.scoring == MatchScoring.Words) gridLimits.shared(opponent.grid) else null)
        reset()
        this.setup = setup
        session.send(MatchMessage.Start(setup))
        deal(setup)
    }

    private suspend fun deal(setup: MatchSetup) {
        starting = true
        try {
            val seed = setup.seed
            val ok = when (val game = setup.game) {
                is MatchGame.Anagram -> anagram.start(game.length, seed, setup.grid ?: gridLimits)
                is MatchGame.Sudoku -> sudoku.start(game.rule, seed)
                is MatchGame.Lab -> lab.start(game.level, seed)
                MatchGame.Blocks -> blocks.start(seed)
                is MatchGame.Hexes -> hexes.start(game.level, seed)
            }
            // The host may have thought better of it meanwhile.
            if (this.setup?.id != setup.id) return
            if (!ok) {
                // Shown by the lobby, not as well by the app's alert.
                error = stores.firstNotNullOfOrNull { it.error } ?: "The game couldn't be dealt."
                stores.forEach { it.error = null }
                return
            }
            startedAt = now()
            onStart?.invoke()
        } finally {
            starting = false
        }
    }

    private fun reset() {
        mine = null
        theirs = null
        myProgress = null
        theirProgress = null
        myBoard = null
        theirBoard = null
        startedAt = null
    }

    /** The host's back to picking: tell the other phone. */
    fun backToLobby() {
        reset()
        setup = null
        if (connected) {
            if (isHost) session.send(MatchMessage.Lobby)
        } else {
            // They left during the game: look for someone else.
            opponent = null
            session.startSearching()
        }
    }

    /** This player's game ended: finished, given up or out of moves. */
    fun finished(solved: Boolean, score: Int? = null) {
        val setup = setup ?: return
        if (mine != null) return
        val result = MatchFinish(startedAt?.let { now() - it } ?: 0.0, solved, score)
        mine = result
        session.send(MatchMessage.Finished(setup.id, result))
    }

    /** This player's end of the match, now, for the other phone: how far they've got, their board, and how their game ended if it has. */
    data class Standing(val progress: MatchProgress, val board: MatchBoard, val over: Boolean, val solved: Boolean, val score: Int?)

    /** Null in Anagrams (both phones know both scores already), and until the game's dealt. */
    val standing: Standing? get() {
        if (startedAt == null) return null
        return when (setup?.game) {
            is MatchGame.Sudoku -> sudoku.game?.let { Standing(MatchProgress.of(it), MatchBoard.of(it), it.solved, true, null) }
            is MatchGame.Lab -> lab.game?.let { Standing(MatchProgress.of(it), MatchBoard.of(it), it.solved, true, null) }
            is MatchGame.Hexes -> hexes.game?.let { Standing(MatchProgress.of(it), MatchBoard.of(it), it.over, it.cleared, it.score) }
            MatchGame.Blocks -> blocks.game?.let { Standing(MatchProgress.of(it), MatchBoard.of(it), it.over, true, it.score) }
            is MatchGame.Anagram, null -> null
        }
    }

    /** Tells the other phone what's changed of this player's end. */
    fun report(standing: Standing) {
        val id = setup?.id ?: return
        if (standing.progress != myProgress) {
            myProgress = standing.progress
            session.send(MatchMessage.Progress(id, standing.progress))
        }
        if (standing.board != myBoard) {
            myBoard = standing.board
            session.send(MatchMessage.Board(id, standing.board))
        }
        if (standing.over) finished(standing.solved, standing.score)
    }

    /** Gives up, or ends the match. */
    suspend fun giveUp() {
        when (setup?.game) {
            is MatchGame.Anagram -> anagram.giveUp()
            MatchGame.Blocks -> finished(true, blocks.game?.score ?: 0)
            is MatchGame.Hexes -> finished(false, hexes.game?.score)
            is MatchGame.Sudoku, is MatchGame.Lab -> finished(false)
            null -> Unit
        }
    }

    /** The race lanes in the match bar. */
    val lanes: MatchLanes get() {
        val scoring = setup?.game?.scoring
        val game = anagram.game
        if (scoring == MatchScoring.Words && game != null) {
            val them = MatchProgress.points(game.opponentScore)
            return MatchLanes.make(MatchProgress.points(game.score), if (session.reconnecting) them.copy(text = "Reconnecting…") else them)
        }
        val done = theirs?.takeIf { scoring == MatchScoring.Race }
        return MatchLanes.make(myProgress, when {
            // Finished first: their lane's full, whatever last came through.
            done?.solved == true -> MatchProgress(1.0, text = "Finished in ${formatDuration(done.seconds)}")
            done != null -> theirProgress?.copy(text = "Gave up")
            opponentLeft -> theirProgress?.copy(text = "Left the match")
            session.reconnecting -> theirProgress?.copy(text = "Reconnecting…")
            else -> theirProgress
        })
    }

    /** Who won, once it's known. */
    val verdict: MatchVerdict? get() {
        val scoring = setup?.game?.scoring ?: return null
        val left = if (opponentLeft) MatchVerdict.won("$opponentName left the match") else null
        if (scoring == MatchScoring.Words) {
            val game = anagram.game?.takeIf { it.versus } ?: return null
            return if (game.finished) MatchVerdict.compare(game.score, game.opponentScore, opponentName) else left
        }
        return MatchVerdict.decide(scoring, mine, theirs, opponentName) ?: left
    }

    /** Whether this player's game is over (they can't play on). */
    val myGameOver: Boolean get() = when (setup?.game?.scoring) {
        null -> false
        MatchScoring.Words -> anagram.game?.finished == true
        else -> mine != null
    }

    companion object {
        /** Bumped when the messages change in a way older builds can't follow. The iOS app's has to match. */
        const val PROTOCOL_VERSION = 3
    }
}
