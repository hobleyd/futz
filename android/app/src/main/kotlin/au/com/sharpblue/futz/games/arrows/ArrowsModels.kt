package au.com.sharpblue.futz.games.arrows

import au.com.sharpblue.futz.core.EngineCalling
import au.com.sharpblue.futz.core.ask
import kotlinx.serialization.Serializable

/** A level (core/src/arrows/mod.rs): how big the cube's faces are. */
@Serializable
data class ArrowsLevel(
    val id: String, val name: String, val blurb: String,
    /** Squares along each edge of a face. */
    val size: Int,
)

/** Arrows' front page (`arrows.catalog`): the levels and how you've done. */
@Serializable
data class ArrowsCatalog(val levels: List<Entry>, val inProgress: Boolean) {
    @Serializable
    data class Entry(
        val level: ArrowsLevel, val cleared: Int,
        /** Cleared without a miss. */
        val clean: Int,
        val fewestMisses: Int? = null,
        val bestSeconds: Double? = null,
    )
}

@Serializable
data class CubeArrow(
    val id: Int,
    /** Its squares as [face, row, column], head first; always two or more. They can go round an edge from one face to the next. */
    val cells: List<List<Int>>,
    /** The way it points, as [rows, columns] on the face its head's on. */
    val heading: List<Int>,
    /** Which of `DrawingOffice.inks` it's in: not its neighbours'. */
    val ink: Int,
) {
    /** The face its head's on, and leaves by. */
    val face: Int get() = cells[0][0]
    fun isOn(face: Int): Boolean = cells.any { it[0] == face }

    val direction: String get() = when {
        heading[0] < 0 -> "up"
        heading[0] > 0 -> "down"
        heading[1] < 0 -> "left"
        else -> "right"
    }
}

/** A cube in play (core/src/arrows/game.rs). */
@Serializable
data class ArrowsGame(
    val id: String, val level: ArrowsLevel,
    /** The arrows still on the cube. */
    val arrows: List<CubeArrow>,
    /** How many there were. */
    val total: Int,
    /** Taps on an arrow that hit another. */
    val misses: Int,
    val solved: Boolean,
    /** Seconds played; null for a cube begun before they were timed. */
    val elapsed: Double? = null,
) {
    /** Taps so far: each either clears an arrow or misses. */
    val taps: Int get() = total - arrows.size + misses
    /** Arrows with any part of them on a face. */
    fun left(face: Int): Int = arrows.count { it.isOn(face) }
}

/** What a tap did. */
@Serializable
data class ArrowSlide(
    val arrow: Int,
    /** Empty squares its head crossed. */
    val clear: Int,
    /** The arrow it hit, if it didn't get to the edge. */
    val hit: Int? = null,
)

@Serializable
data class ArrowsTapResult(val slide: ArrowSlide, val game: ArrowsGame)

/** Everything Arrows asks of the engine, typed, so the store can be tested against a fake. */
interface ArrowsService {
    suspend fun catalog(): ArrowsCatalog
    suspend fun current(): ArrowsGame?
    suspend fun newGame(level: String): ArrowsGame
    /** `elapsed` is the seconds played so far. */
    suspend fun tap(arrow: Int, elapsed: Double): ArrowsTapResult
    suspend fun saveTime(elapsed: Double): ArrowsGame
    suspend fun restart(): ArrowsGame
}

/** `ArrowsService` over the Rust engine (`arrows.*` in core/src/api/arrows.rs). */
class EngineArrowsService(private val engine: EngineCalling) : ArrowsService {
    override suspend fun catalog(): ArrowsCatalog = engine.ask("arrows.catalog")
    override suspend fun current(): ArrowsGame? = engine.ask("arrows.current")
    override suspend fun newGame(level: String): ArrowsGame = engine.ask("arrows.new", "level" to level)
    override suspend fun tap(arrow: Int, elapsed: Double): ArrowsTapResult = engine.ask("arrows.tap", "arrow" to arrow, "elapsed" to elapsed)
    override suspend fun saveTime(elapsed: Double): ArrowsGame = engine.ask("arrows.save_time", "elapsed" to elapsed)
    override suspend fun restart(): ArrowsGame = engine.ask("arrows.restart")
}
