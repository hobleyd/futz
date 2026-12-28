package au.com.sharpblue.futz.games.lab

import au.com.sharpblue.futz.core.EngineCalling
import au.com.sharpblue.futz.core.ask
import au.com.sharpblue.futz.core.tell
import kotlinx.serialization.Serializable

/** A level (core/src/lab/mod.rs): how many reagents a rack has. */
@Serializable
data class LabLevel(val id: String, val name: String, val blurb: String, val colours: Int, val flasks: Int)

/** Mad Lab's front page (`lab.catalog`): the levels and how you've done. */
@Serializable
data class LabCatalog(val levels: List<Entry>, val inProgress: Boolean) {
    @Serializable
    data class Entry(
        val level: LabLevel, val solved: Int,
        /** Solved without a hint. */
        val clean: Int,
        /** The fewest pours it's been solved in. */
        val bestMoves: Int? = null,
    )
}

/** A rack in play (core/src/lab/game.rs). */
@Serializable
data class LabGame(
    val id: String, val level: LabLevel,
    /** Each flask's layers, bottom first, as reagent numbers. */
    val flasks: List<List<Int>>,
    val capacity: Int,
    /** Flasks full of one reagent: sealed. */
    val complete: List<Boolean>,
    /** Pours, undos and hints. */
    val moves: Int,
    val hints: Int, val canUndo: Boolean, val solved: Boolean,
    /** No pour left that could help. */
    val stuck: Boolean,
)

@Serializable
data class LabPourResult(
    /** Layers that moved: 0 if they couldn't. */
    val poured: Int,
    val game: LabGame,
)

/** What the hint button says. */
@Serializable
data class LabHint(
    /** "pour", "undo" or "unknown". */
    val kind: String,
    val from: Int? = null, val to: Int? = null,
    /** Pours to take back, for "undo". */
    val undo: Int? = null,
)

@Serializable
data class LabHintResult(val hint: LabHint, val game: LabGame)

/** Everything Mad Lab asks of the engine, typed, so the store can be tested against a fake. */
interface LabService {
    suspend fun catalog(): LabCatalog
    suspend fun current(): LabGame?
    /** With a `seed` (a match), the same seed deals the same rack on any phone. */
    suspend fun newGame(level: String, seed: ULong? = null): LabGame
    suspend fun pour(from: Int, to: Int): LabPourResult
    suspend fun undo(): LabGame
    suspend fun restart(): LabGame
    suspend fun hint(): LabHintResult
    suspend fun abandon()
}

/** `LabService` over the Rust engine (`lab.*` in core/src/api/lab.rs). */
class EngineLabService(private val engine: EngineCalling) : LabService {
    override suspend fun catalog(): LabCatalog = engine.ask("lab.catalog")
    override suspend fun current(): LabGame? = engine.ask("lab.current")
    override suspend fun newGame(level: String, seed: ULong?): LabGame = engine.ask("lab.new", "level" to level, "seed" to seed)
    override suspend fun pour(from: Int, to: Int): LabPourResult = engine.ask("lab.pour", "from" to from, "to" to to)
    override suspend fun undo(): LabGame = engine.ask("lab.undo")
    override suspend fun restart(): LabGame = engine.ask("lab.restart")
    override suspend fun hint(): LabHintResult = engine.ask("lab.hint")
    override suspend fun abandon() = engine.tell("lab.abandon")
}
