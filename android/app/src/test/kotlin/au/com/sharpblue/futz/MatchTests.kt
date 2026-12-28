package au.com.sharpblue.futz

import au.com.sharpblue.futz.core.Engine
import au.com.sharpblue.futz.games.anagram.GridLimits
import au.com.sharpblue.futz.games.lab.LabGame
import au.com.sharpblue.futz.games.lab.LabLevel
import au.com.sharpblue.futz.match.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.net.InetAddress
import java.net.InetSocketAddress
import java.util.concurrent.Executors

/** Who wins a match, from how each player's game ended. */
class MatchVerdictTest {
    private fun finish(seconds: Double, solved: Boolean = true, score: Int? = null) = MatchFinish(seconds, solved, score)
    private fun race(mine: MatchFinish?, theirs: MatchFinish?) = MatchVerdict.decide(MatchScoring.Race, mine, theirs, "Ada")?.result
    private val gaveUp = finish(30.0, solved = false)

    @Test fun `a race is open till someone finishes`() {
        assertNull(race(null, null))
        assertNull("gave up: it's theirs if they finish", race(gaveUp, null))
        assertNull("they gave up: it's yours if you finish", race(null, gaveUp))
    }

    @Test fun `the first to finish wins`() {
        assertEquals(MatchVerdict.Result.Won, race(finish(90.0), null))
        assertEquals(MatchVerdict.Result.Lost, race(null, finish(90.0)))
        assertEquals(MatchVerdict.Result.Won, race(finish(80.0), finish(90.0)))
        assertEquals(MatchVerdict.Result.Lost, race(finish(95.0), finish(90.0)))
        assertEquals(MatchVerdict.Result.Draw, race(finish(90.0), finish(90.0)))
    }

    @Test fun `giving up loses`() {
        assertEquals(MatchVerdict.Result.Won, race(finish(200.0), gaveUp))
        assertEquals(MatchVerdict.Result.Lost, race(gaveUp, finish(200.0)))
        assertEquals(MatchVerdict.Result.Draw, race(gaveUp, finish(40.0, solved = false)))
    }

    @Test fun `points wait for both, then the higher score wins`() {
        fun points(m: MatchFinish?, t: MatchFinish?) = MatchVerdict.decide(MatchScoring.Points, m, t, "Ada")
        assertNull("they're still going", points(finish(10.0, score = 300), null))
        assertEquals(MatchVerdict.won("300 points to 200"), points(finish(10.0, score = 300), finish(50.0, score = 200)))
        assertEquals(MatchVerdict.Result.Lost, points(finish(10.0, score = 100), finish(5.0, score = 200))?.result)
        assertEquals(MatchVerdict.Result.Draw, points(finish(10.0, score = 200), finish(5.0, score = 200))?.result)
    }

    @Test fun `grids fit the smaller screen`() = assertEquals(GridLimits(12, 9), GridLimits(14, 9).shared(GridLimits(12, 11)))
}

class MatchProgressTest {
    @Test fun `a race fills by how far through`() {
        val lanes = MatchLanes.make(MatchProgress(0.5, text = "half"), MatchProgress(0.25, text = "quarter"))
        assertEquals(0.5 to 0.25, lanes.mine.fill to lanes.theirs.fill)
        assertEquals(MatchLanes.Leader.Me, lanes.leader)
    }

    @Test fun `points fill against the higher score`() {
        val lanes = MatchLanes.make(MatchProgress.points(100), MatchProgress.points(400))
        assertEquals(0.25 to 1.0, lanes.mine.fill to lanes.theirs.fill)
        assertEquals(MatchLanes.Leader.Them, lanes.leader)
        val none = MatchLanes.make(null, null)
        assertEquals(MatchLanes.Leader.Level, none.leader)
        assertEquals("Starting", none.mine.text)
    }

    private val sudoku = FakeSudokuService.sample(cells = mapOf(1 to FakeSudokuService.cell(3), 2 to FakeSudokuService.cell(5, conflict = true)))

    @Test fun `sudoku counts the squares filled without a clash`() =
        assertEquals(MatchProgress(1.0 / 80, text = "1 of 80 filled"), MatchProgress.of(sudoku))

    @Test fun `sudoku sends where the digits are, not what they are`() = assertEquals(listOf(1, 2, 3, 0), MatchBoard.of(sudoku).cells.take(4))

    @Test fun `lab counts each reagent's run from the bottom`() {
        val game = LabGame("l", LabLevel("t", "T", "", 2, 3), listOf(listOf(0, 0, 1, 1), listOf(1, 0, 0, 1), emptyList()), 4, List(3) { false }, 0, 0, false, false, false)
        // 0s: two at the bottom of the first; 1s: one at the bottom of the
        // second. One of each is where a rack starts: 1 of the 6 others.
        assertEquals(1.0 / 6, MatchProgress.of(game).fraction!!, 1e-9)
    }
}

/** The very words the iOS app uses, as its `JSONEncoder` writes them. */
class MatchWordsTest {
    private val id = "0F6A2B7C-1111-4222-8333-444455556666"

    private fun check(frame: MatchFrame, words: String) {
        val said = matchJson.encodeToString(MatchFrame.serializer(), frame)
        assertEquals(matchJson.parseToJsonElement(words), matchJson.parseToJsonElement(said))
        assertEquals(frame, matchJson.decodeFromString(MatchFrame.serializer(), words))
    }

    private fun message(message: MatchMessage, words: String) = check(MatchFrame.Game(3, message), """{"game":{"number":3,"message":$words}}""")

    @Test fun `frames`() {
        check(MatchFrame.Invite("0badf00d", "Ada", ULong.MAX_VALUE, id), """{"invite":{"id":"0badf00d","name":"Ada","token":18446744073709551615,"key":"$id"}}""")
        check(MatchFrame.Accept, """{"accept":{}}""")
        check(MatchFrame.Decline, """{"decline":{}}""")
        check(MatchFrame.Alive(4), """{"alive":{"received":4}}""")
        check(MatchFrame.Resume(id, 2), """{"resume":{"key":"$id","received":2}}""")
        check(MatchFrame.Resumed(2), """{"resumed":{"received":2}}""")
        check(MatchFrame.Bye, """{"bye":{}}""")
    }

    @Test fun `messages`() {
        message(MatchMessage.Hello("Ada", 3, "0.6.1", GridLimits(14, 10), true, 5uL),
            """{"hello":{"name":"Ada","protocolVersion":3,"appVersion":"0.6.1","grid":{"cols":14,"rows":10},"invited":true,"token":5}}""")
        message(MatchMessage.Start(MatchSetup(id, MatchGame.Sudoku("x_wing", "X-Wing"), 1uL shl 52)),
            """{"start":{"_0":{"id":"$id","game":{"sudoku":{"rule":"x_wing","name":"X-Wing"}},"seed":4503599627370496}}}""")
        message(MatchMessage.Start(MatchSetup(id, MatchGame.Anagram(6), 7uL, GridLimits(10, 7))),
            """{"start":{"_0":{"id":"$id","game":{"anagram":{"length":6}},"seed":7,"grid":{"cols":10,"rows":7}}}}""")
        message(MatchMessage.Start(MatchSetup(id, MatchGame.Blocks, 7uL)), """{"start":{"_0":{"id":"$id","game":{"blocks":{}},"seed":7}}}""")
        message(MatchMessage.Found(id, "tea"), """{"found":{"match":"$id","word":"tea"}}""")
        message(MatchMessage.Progress(id, MatchProgress(0.5, text = "half")), """{"progress":{"match":"$id","progress":{"fraction":0.5,"text":"half"}}}""")
        message(MatchMessage.Finished(id, MatchFinish(12.5, true, 4)), """{"finished":{"match":"$id","result":{"seconds":12.5,"solved":true,"score":4}}}""")
        message(MatchMessage.EndMatch(id), """{"endMatch":{"match":"$id"}}""")
        message(MatchMessage.Lobby, """{"lobby":{}}""")
    }

    @Test fun `boards`() {
        message(MatchMessage.Board(id, MatchBoard.Blocks(2, listOf(null, 3, null, null))), """{"board":{"match":"$id","board":{"blocks":{"size":2,"board":[null,3,null,null]}}}}""")
        message(MatchMessage.Board(id, MatchBoard.Sudoku(listOf(0, 1))), """{"board":{"match":"$id","board":{"sudoku":{"cells":[0,1]}}}}""")
        message(MatchMessage.Board(id, MatchBoard.Flasks(listOf(listOf(1), listOf()), 4, listOf(false, false))),
            """{"board":{"match":"$id","board":{"lab":{"flasks":[[1],[]],"capacity":4,"sealed":[false,false]}}}}""")
        message(MatchMessage.Board(id, MatchBoard.Hexes(listOf(listOf(0, -1)), listOf(listOf(2, 2)))),
            """{"board":{"match":"$id","board":{"hexes":{"cells":[[0,-1]],"stacks":[[2,2]]}}}}""")
    }

    /** Swift leaves the ".0" off a whole number. */
    @Test fun `whole seconds`() = assertEquals(12.0, matchJson.decodeFromString(MatchFinish.serializer(), """{"seconds":12,"solved":true}""").seconds, 0.0)

    @Test fun `names fit Bonjour`() {
        assertEquals("Futz player", MatchSession.peerName("  "))
        assertTrue(MatchSession.peerName("📱".repeat(30)).encodeToByteArray().size <= 54)
        assertEquals(MatchPeer("0badf00d", "Ada~Bea"), MatchSession.peer("Ada~Bea~0badf00d"))
        assertNull(MatchSession.peer("printer"))
    }
}

/** Phones that find each other within this computer. */
private class Neighbourhood {
    private val adverts = LinkedHashMap<String, Pair<Int, Boolean>>()
    private val watchers = LinkedHashMap<Any, (List<String>) -> Unit>()
    private fun tell() {
        val free = adverts.filterValues { !it.second }.keys.toList()
        watchers.values.toList().forEach { it(free) }
    }

    /** A phone's gone out of range: it can't find anyone, nor be found. */
    fun lose(id: String) {
        lost = id
    }

    private var lost: String? = null

    fun finder() = object : MatchFinder {
        private var mine: String? = null
        override fun advertise(service: String, port: Int, busy: Boolean) {
            mine?.let(adverts::remove)
            mine = service
            adverts[service] = port to busy
            tell()
        }

        override fun hide() {
            mine?.let(adverts::remove)
            mine = null
            tell()
        }

        override fun browse(found: (List<String>) -> Unit, failed: () -> Unit) {
            watchers[this] = found
            tell()
        }

        override fun stopBrowsing() {
            watchers.remove(this)
        }

        override suspend fun locate(service: String) = listOfNotNull(adverts[service]?.takeIf { lost == null || mine?.endsWith(lost!!) != true }?.let { InetSocketAddress(InetAddress.getLoopbackAddress(), it.first) })
    }
}

/** Whole matches: real connections and engines, between two phones in this computer. */
class MatchPlayTest {
    @get:Rule val folder = TemporaryFolder()
    private val dispatcher = Executors.newSingleThreadExecutor { Thread(it, "main").apply { isDaemon = true } }.asCoroutineDispatcher()
    private val scope = CoroutineScope(dispatcher + SupervisorJob())
    private val neighbourhood = Neighbourhood()
    private val patience = MatchPatience(reach = 3.0, answer = 3.0, beat = 0.1, silence = 0.6, reconnect = 4.0, retry = 0.5)

    @After fun tearDown() {
        scope.cancel()
        dispatcher.close()
    }

    private fun phone(name: String) = MatchCoordinator(Engine(folder.root.resolve(name)), { testDictionary() },
        MatchSession(neighbourhood.finder(), object : MatchIdentity {
            override val id = "id$name"
            override var name = name
        }, scope, patience), scope, "test")

    private suspend fun until(what: String, seconds: Int = 10, test: () -> Boolean) {
        repeat(seconds * 50) {
            if (test()) return
            delay(20)
        }
        fail("never: $what")
    }

    private fun play(test: suspend (MatchCoordinator, MatchCoordinator) -> Unit) = runBlocking {
        withContext(dispatcher) {
            val (ada, bea) = phone("Ada") to phone("Bea")
            ada.session.startSearching()
            bea.session.startSearching()
            assertEquals(listOf(MatchPeer("idBea", "Bea")), ada.session.nearby)
            try {
                test(ada, bea)
            } finally {
                ada.leave()
                bea.leave()
                delay(100)
            }
        }
    }

    private suspend fun join(ada: MatchCoordinator, bea: MatchCoordinator) {
        ada.session.invite(ada.session.nearby.single { it.displayName == "Bea" })
        until("invited") { bea.session.invitation != null }
        assertEquals("Ada", bea.session.invitation?.peer?.displayName)
        bea.session.answer(true)
        until("said hello") { ada.opponent != null && bea.opponent != null }
        assertTrue(ada.isHost && !bea.isHost)
        assertEquals("Bea", ada.opponentName)
    }

    @Test fun `a race, from invitation to verdict and back`() = play { ada, bea ->
        join(ada, bea)
        ada.start(MatchGame.Lab("apprentice", "Apprentice"), 42uL)
        until("dealt") { ada.standing != null && bea.standing != null }
        assertEquals("the same rack", ada.lab.game?.flasks, bea.lab.game?.flasks)
        while (ada.lab.game?.solved != true) {
            ada.lab.askHint()
            val hint = ada.lab.hint!!
            ada.lab.tap(hint.from!!)
            ada.lab.tap(hint.to!!)
            ada.report(ada.standing!!)
        }
        assertEquals(MatchVerdict.Result.Won, ada.verdict?.result)
        until("heard") { bea.verdict?.result == MatchVerdict.Result.Lost }
        assertEquals(MatchBoard.of(ada.lab.game!!), bea.theirBoard)
        assertEquals(1.0, bea.lanes.theirs.fill, 0.0)
        ada.backToLobby()
        until("back in the lobby") { bea.setup == null }
    }

    @Test fun `anagrams share one puzzle`() = play { ada, bea ->
        assumeTrue(testDictionary() != null)
        ada.gridLimits = GridLimits(12, 9)
        bea.gridLimits = GridLimits(14, 8)
        join(ada, bea)
        ada.start(MatchGame.Anagram(6), 1234uL)
        until("dealt") { ada.startedAt != null && bea.startedAt != null }
        assertEquals("on the smaller grid", GridLimits(12, 8), ada.setup?.grid)
        assertEquals(ada.anagram.game?.grid, bea.anagram.game?.grid)
        // Ending it shows every word on both.
        bea.giveUp()
        until("ended") { ada.anagram.game?.finished == true }
        assertEquals(MatchVerdict.Result.Draw, ada.verdict?.result)
    }

    /** What's sent once the connection's cut can only get there by being sent again on another. */
    @Test fun `a lost connection comes back with nothing lost`() = play { ada, bea ->
        join(ada, bea)
        for ((seed, cut) in listOf(7uL to ada, 8uL to bea)) {
            cut.session.debugSever()
            ada.start(MatchGame.Blocks, seed)
            until("the game got there") { bea.setup?.seed == seed && bea.startedAt != null && ada.startedAt != null }
            until("back") { !ada.session.reconnecting && !bea.session.reconnecting }
            assertEquals(ada.blocks.game?.hand, bea.blocks.game?.hand)
            ada.backToLobby()
            until("back in the lobby") { bea.setup == null }
        }
    }

    @Test fun `a phone that's gone for good is given up on`() = play { ada, bea ->
        join(ada, bea)
        ada.start(MatchGame.Blocks, 7uL)
        until("dealt") { bea.startedAt != null }
        // No goodbye, and nowhere to be found.
        neighbourhood.lose("idAda")
        bea.session.debugSever()
        ada.session.debugSever()
        until("noticed") { bea.session.reconnecting }
        until("given up on") { bea.opponentLeft }
    }

    @Test fun `both inviting each other at once`() = play { ada, bea ->
        ada.session.invite(ada.session.nearby.single())
        bea.session.invite(bea.session.nearby.single())
        until("connected") { ada.opponent != null && bea.opponent != null }
        assertNotEquals("one of them hosts", ada.isHost, bea.isHost)
        assertNull(ada.session.problem)
        assertNull(bea.session.problem)
    }

    @Test fun `an invitation declined, and one never answered`() = play { ada, bea ->
        val peer = ada.session.nearby.single()
        ada.session.invite(peer)
        until("invited") { bea.session.invitation != null }
        bea.session.answer(false)
        until("declined") { ada.session.link == MatchSession.Link.Searching }
        assertEquals("Bea can't play just now.", ada.session.problem)
        ada.session.invite(peer)
        until("invited again") { bea.session.invitation != null }
        until("given up on") { ada.session.link == MatchSession.Link.Searching }
        until("withdrawn") { bea.session.invitation == null }
    }

    @Test fun `leaving tells the other phone`() = play { ada, bea ->
        join(ada, bea)
        ada.start(MatchGame.Hexes("novice", "Novice"), 7uL)
        until("dealt") { bea.startedAt != null }
        ada.leave()
        until("gone") { bea.opponentLeft }
        assertEquals("Ada left the match", bea.verdict?.detail)
        bea.backToLobby()
        assertEquals(MatchSession.Link.Searching, bea.session.link)
    }

    @Test fun `a phone in a match isn't listed`() = play { ada, bea ->
        val cal = phone("Cal")
        cal.session.startSearching()
        assertEquals(2, cal.session.nearby.size)
        join(ada, bea)
        assertTrue("${cal.session.nearby}", cal.session.nearby.isEmpty())
        cal.leave()
    }
}
