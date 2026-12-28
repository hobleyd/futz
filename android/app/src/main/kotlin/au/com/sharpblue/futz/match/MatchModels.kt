package au.com.sharpblue.futz.match

import au.com.sharpblue.futz.core.formatDuration
import au.com.sharpblue.futz.games.anagram.GridLimits
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.util.UUID

// What two phones playing each other say. The iOS app says the same things
// the same way (App/Match), so either can play the other: change both at once,
// and `MatchCoordinator.PROTOCOL_VERSION` with them.

/** A game two phones play at once: which game, and what it's dealt from. */
@Serializable(with = MatchGame.Kinds::class)
sealed interface MatchGame {
    @Serializable data class Anagram(val length: Int) : MatchGame
    @Serializable data class Sudoku(val rule: String, val name: String) : MatchGame
    @Serializable data class Lab(val level: String, val name: String) : MatchGame
    @Serializable data object Blocks : MatchGame
    @Serializable data class Hexes(val level: String, val name: String) : MatchGame

    /** How the match is won. */
    val scoring: MatchScoring get() = when (this) {
        is Anagram -> MatchScoring.Words
        Blocks -> MatchScoring.Points
        is Sudoku, is Lab, is Hexes -> MatchScoring.Race
    }

    object Kinds : SwiftEnum<MatchGame>("MatchGame", {
        listOf(
            Case("anagram", Anagram::class, Anagram.serializer()),
            Case("sudoku", Sudoku::class, Sudoku.serializer()),
            Case("lab", Lab::class, Lab.serializer()),
            Case("blocks", Blocks::class, Blocks.serializer()),
            Case("hexes", Hexes::class, Hexes.serializer()),
        )
    })
}

enum class MatchScoring {
    /** The same puzzle; first to finish it wins (Sudoku, Mad Lab, Hexes). */
    Race,
    /** No finish line: the higher score once both are out wins (Toy Blocks). */
    Points,
    /**
     * One puzzle shared: each word goes to whoever finds it first; the higher
     * score once the crossword's complete wins (Anagrams).
     */
    Words,
}

/** What the host sends to start a match. Both phones deal from `seed`. */
@Serializable
data class MatchSetup(
    /** A UUID, in capitals, as Swift writes them. */
    val id: String,
    val game: MatchGame, val seed: ULong,
    /** Anagrams: the crossword's size, so it's laid out the same on both (what fits on the smaller screen). */
    val grid: GridLimits? = null,
) {
    companion object {
        fun newId(): String = UUID.randomUUID().toString().uppercase()
    }
}

/** How a player's game ended. */
@Serializable
data class MatchFinish(
    /** Seconds from the start of the match. */
    val seconds: Double,
    /** Finished the puzzle (false: gave up or out of moves). */
    val solved: Boolean,
    /** The score, for a game scored by points. */
    val score: Int? = null,
)

/** What the two phones say to each other. */
@Serializable(with = MatchMessage.Kinds::class)
sealed interface MatchMessage {
    /**
     * First thing on connecting. `invited`: this phone sent the invitation
     * (and so hosts). `token` breaks the tie if both did.
     */
    @Serializable data class Hello(
        val name: String, val protocolVersion: Int, val appVersion: String, val grid: GridLimits, val invited: Boolean, val token: ULong,
    ) : MatchMessage
    /** The host's chosen game: start it. */
    @Serializable data class Start(@SerialName("_0") val setup: MatchSetup) : MatchMessage
    /** Anagrams: a word found. */
    @Serializable data class Found(val match: String, val word: String) : MatchMessage
    /** How far the player's got, after every move. */
    @Serializable data class Progress(val match: String, val progress: MatchProgress) : MatchMessage
    /** The player's board, after every move, for the other's miniature. */
    @Serializable data class Board(val match: String, val board: MatchBoard) : MatchMessage
    @Serializable data class Finished(val match: String, val result: MatchFinish) : MatchMessage
    /** Anagrams: the player ended the match. */
    @Serializable data class EndMatch(val match: String) : MatchMessage
    /** The host's back to picking a game. */
    @Serializable data object Lobby : MatchMessage

    object Kinds : SwiftEnum<MatchMessage>("MatchMessage", {
        listOf(
            Case("hello", Hello::class, Hello.serializer()),
            Case("start", Start::class, Start.serializer()),
            Case("found", Found::class, Found.serializer()),
            Case("progress", Progress::class, Progress.serializer()),
            Case("board", Board::class, Board.serializer()),
            Case("finished", Finished::class, Finished.serializer()),
            Case("endMatch", EndMatch::class, EndMatch.serializer()),
            Case("lobby", Lobby::class, Lobby.serializer()),
        )
    })
}

/** What goes over a connection: the invitation, its answer, then the match's own messages. */
@Serializable(with = MatchFrame.Kinds::class)
sealed interface MatchFrame {
    @Serializable data class Invite(val id: String, val name: String, val token: ULong, val key: String) : MatchFrame
    @Serializable data object Accept : MatchFrame
    @Serializable data object Decline : MatchFrame
    /** The match's messages, numbered from 1. */
    @Serializable data class Game(val number: Int, val message: MatchMessage) : MatchFrame
    /** Still here, and has had messages up to `received`. */
    @Serializable data class Alive(val received: Int) : MatchFrame
    /** Reopening a lost connection, and the answer. */
    @Serializable data class Resume(val key: String, val received: Int) : MatchFrame
    @Serializable data class Resumed(val received: Int) : MatchFrame
    /** Leaving for good. */
    @Serializable data object Bye : MatchFrame

    object Kinds : SwiftEnum<MatchFrame>("MatchFrame", {
        listOf(
            Case("invite", Invite::class, Invite.serializer()),
            Case("accept", Accept::class, Accept.serializer()),
            Case("decline", Decline::class, Decline.serializer()),
            Case("game", Game::class, Game.serializer()),
            Case("alive", Alive::class, Alive.serializer()),
            Case("resume", Resume::class, Resume.serializer()),
            Case("resumed", Resumed::class, Resumed.serializer()),
            Case("bye", Bye::class, Bye.serializer()),
        )
    })
}

/** The outcome of a match, once it's known. */
data class MatchVerdict(val result: Result, val detail: String) {
    enum class Result(val headline: String) { Won("You win!"), Lost("You lose"), Draw("A draw") }

    companion object {
        fun won(detail: String) = MatchVerdict(Result.Won, detail)
        fun lost(detail: String) = MatchVerdict(Result.Lost, detail)
        fun draw(detail: String) = MatchVerdict(Result.Draw, detail)

        /**
         * Who's won a race or a game for points, from how each player
         * finished (null: still playing). Null while it's still open.
         */
        fun decide(scoring: MatchScoring, mine: MatchFinish?, theirs: MatchFinish?, opponent: String): MatchVerdict? = when (scoring) {
            MatchScoring.Race -> race(mine, theirs, opponent)
            MatchScoring.Points -> mine?.score?.let { m -> theirs?.score?.let { t -> compare(m, t, opponent) } }
            MatchScoring.Words -> null
        }

        private fun race(mine: MatchFinish?, theirs: MatchFinish?, opponent: String): MatchVerdict? {
            val my = mine?.let { formatDuration(it.seconds) }
            val their = theirs?.let { formatDuration(it.seconds) }
            return when {
                mine == null -> if (theirs?.solved == true) lost("$opponent finished first, in $their") else null
                theirs == null -> if (mine.solved) won("Finished first, in $my") else null
                mine.solved && theirs.solved -> when {
                    mine.seconds < theirs.seconds -> won("$my to $their")
                    mine.seconds > theirs.seconds -> lost("$opponent took $their, you $my")
                    else -> draw("Both in $my")
                }
                mine.solved -> won("Finished in $my; $opponent gave up")
                theirs.solved -> lost("$opponent finished in $their")
                else -> draw("Neither of you finished")
            }
        }

        /** The higher score wins. */
        fun compare(mine: Int, theirs: Int, opponent: String): MatchVerdict = when {
            mine > theirs -> won("$mine points to $theirs")
            mine < theirs -> lost("$opponent scored $theirs, you $mine")
            else -> draw("$mine points each")
        }
    }
}
