package au.com.sharpblue.futz

import au.com.sharpblue.futz.core.Engine
import au.com.sharpblue.futz.match.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.net.InetSocketAddress
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** Bonjour through macOS's `dns-sd`. */
private class DnsSdFinder(private val scope: CoroutineScope) : MatchFinder {
    private var advert: Process? = null
    private var browser: Process? = null

    private fun run(vararg args: String) = ProcessBuilder("dns-sd", *args).redirectErrorStream(true).start()

    override fun advertise(service: String, port: Int, busy: Boolean) {
        hide()
        advert = run("-R", service, TYPE, "local", "$port", "busy=${if (busy) 1 else 0}")
    }

    override fun hide() {
        advert?.destroy()
        advert = null
    }

    override fun browse(found: (List<String>) -> Unit, failed: () -> Unit) {
        val process = run("-B", TYPE, "local")
        browser = process
        val there = sortedSetOf<String>()
        thread(isDaemon = true) {
            runCatching {
                process.inputStream.bufferedReader().forEachLine { line ->
                    val name = line.substringAfter("$TYPE.", "").trim().ifEmpty { return@forEachLine }
                    scope.launch {
                        if (" Add " in line) there += name else there -= name
                        if (browser === process) found(there.toList())
                    }
                }
            }
        }
    }

    override fun stopBrowsing() {
        browser?.destroy()
        browser = null
    }

    override suspend fun locate(service: String): List<InetSocketAddress> {
        val process = run("-L", service, TYPE, "local")
        val stop = thread(isDaemon = true) { runCatching { Thread.sleep(3000) }; process.destroy() }
        val port = runCatching {
            process.inputStream.bufferedReader().lineSequence().firstNotNullOfOrNull { Regex("""can be reached at .*:(\d+) """).find(it)?.groupValues?.get(1)?.toInt() }
        }.getOrNull()
        stop.interrupt()
        process.destroy()
        // The simulator's phone is this computer.
        return listOfNotNull(port?.let { InetSocketAddress("127.0.0.1", it) })
    }

    private companion object {
        const val TYPE = "_futz-duel._tcp"
    }
}

/**
 * Head to Head against the real iOS app (a debug build), running in a
 * simulator on this Mac: skipped unless FUTZ_INTEROP is that simulator's UDID.
 *
 *     FUTZ_INTEROP=<udid> ./gradlew :app:testDebugUnitTest --tests '*MatchInteropTest'
 */
class MatchInteropTest {
    @get:Rule val folder = TemporaryFolder()
    private val simulator: String? = System.getProperty("futz.interop")
    private val dispatcher = Executors.newSingleThreadExecutor { Thread(it, "main").apply { isDaemon = true } }.asCoroutineDispatcher()
    private val scope = CoroutineScope(dispatcher + SupervisorJob())
    private val finder = DnsSdFinder(scope)

    @Before fun needsASimulator() = assumeTrue(simulator != null)

    @After fun tearDown() {
        finder.hide()
        finder.stopBrowsing()
        scope.cancel()
        dispatcher.close()
        if (simulator != null) simctl("terminate", simulator, APP)
    }

    private fun simctl(vararg args: String, env: Map<String, String> = emptyMap()) {
        ProcessBuilder("xcrun", "simctl", *args).redirectErrorStream(true).redirectOutput(folder.newFile())
            .apply { env.forEach { (name, value) -> environment()["SIMCTL_CHILD_$name"] = value } }.start().waitFor(60, TimeUnit.SECONDS)
    }

    private fun iPhone(vararg debug: Pair<String, String>) =
        simctl("launch", "--terminate-running-process", simulator!!, APP, env = mapOf("FUTZ_DEBUG_MATCH_NAME" to "Simone") + debug)

    private suspend fun until(what: String, seconds: Int = 30, test: () -> Boolean) {
        repeat(seconds * 20) {
            if (test()) return
            delay(50)
        }
        fail("never: $what")
    }

    private fun play(test: suspend (MatchCoordinator) -> Unit) = runBlocking {
        withContext(dispatcher) {
            val match = MatchCoordinator(Engine(folder.root.resolve("saves")), { testDictionary() }, MatchSession(finder, object : MatchIdentity {
                override val id = "a0d101d0"
                override var name = "Andy"
            }, scope), scope, "test")
            match.session.startSearching()
            try {
                test(match)
            } finally {
                match.leave()
                delay(300)
            }
        }
    }

    private suspend fun invite(match: MatchCoordinator) {
        until("found") { match.session.nearby.any { it.displayName == "Simone" } }
        match.session.invite(match.session.nearby.first { it.displayName == "Simone" })
        until("joined") { match.opponent != null }
        assertEquals("Simone", match.opponentName)
        assertTrue(match.isHost)
    }

    @Test fun `inviting an iPhone, and losing to it`() = play { match ->
        iPhone("FUTZ_DEBUG_MATCH" to "join", "FUTZ_DEBUG_MATCH_HINTS" to "60")
        invite(match)
        match.start(MatchGame.Lab("apprentice", "Apprentice"), 42uL)
        until("their board") { (match.theirBoard as? MatchBoard.Flasks)?.flasks != null }
        assertEquals("the same rack", match.lab.game!!.flasks.flatten().groupingBy { it }.eachCount(),
            (match.theirBoard as MatchBoard.Flasks).flasks.flatten().groupingBy { it }.eachCount())
        until("they finish", 90) { match.verdict != null }
        assertEquals(MatchVerdict.Result.Lost, match.verdict?.result)
        assertEquals(1.0, match.lanes.theirs.fill, 0.0)
    }

    @Test fun `an iPhone's connection comes back`() = play { match ->
        iPhone("FUTZ_DEBUG_MATCH" to "join")
        invite(match)
        match.session.debugSever()
        // Only gets there by being sent again once they've reconnected.
        match.start(MatchGame.Hexes("novice", "Novice"), 7uL)
        until("their board", 60) { match.theirBoard is MatchBoard.Hexes }
        assertFalse(match.session.reconnecting)
        assertEquals(match.hexes.game?.stacks?.map { it.size }, (match.theirBoard as MatchBoard.Hexes).stacks.map { it.size })
    }

    @Test fun `an iPhone inviting, and sharing anagrams`() = play { match ->
        assumeTrue(testDictionary() != null)
        iPhone("FUTZ_DEBUG_MATCH" to "anagram:6", "FUTZ_DEBUG_MATCH_SEED" to "1234")
        until("invited", 60) { match.session.invitation != null }
        assertEquals("Simone", match.session.invitation?.peer?.displayName)
        match.session.answer(true)
        until("dealt") { match.startedAt != null }
        assertFalse(match.isHost)
        // What the phone deals from the same seed here is what it dealt there.
        val setup = match.setup!!
        assertEquals(1234uL, setup.seed)
        assertEquals(match.anagram.game?.grid?.cols?.let { it <= setup.grid!!.cols }, true)
        match.giveUp()
        until("ended for both") { match.verdict != null }
        assertEquals(MatchVerdict.Result.Draw, match.verdict?.result)
    }

    private companion object {
        const val APP = "au.com.sharpblue.futz"
    }
}
