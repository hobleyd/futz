package au.com.sharpblue.futz.match

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import au.com.sharpblue.futz.core.now
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import java.io.IOException
import java.net.ServerSocket
import java.net.Socket
import kotlin.concurrent.thread
import kotlin.random.Random
import kotlin.random.nextULong

/** Another phone running Futz, found nearby. `id` is random, made the first time a phone looks for others, and kept. */
data class MatchPeer(val id: String, val displayName: String)

/** This phone's name and ID, and somewhere to keep them. */
interface MatchIdentity {
    val id: String
    var name: String
}

/** How long things get, in seconds. */
class MatchPatience(
    /** To try reaching a phone, and for its player to answer. */
    val reach: Double = 20.0, val answer: Double = 45.0,
    /** Between each phone saying it's there, and how long it can go without. */
    val beat: Double = 2.0, val silence: Double = 7.0,
    /** For a lost connection to come back, and between tries. */
    val reconnect: Double = 25.0, val retry: Double = 5.0,
)

/**
 * Finding another phone running Futz nearby, inviting it, and passing messages
 * once connected. One opponent at a time.
 *
 * Phones (Android or iOS) find each other over Bonjour, on the same Wi-Fi.
 * (Two iPhones can also do without a network, by a link only Apple has.)
 *
 * While searching, each phone both advertises itself and looks for others. An
 * invitation opens the connection first and asks over it, so by the time the
 * other player's asked the phones are known to reach each other, and accepting
 * is just a message. If both phones invite each other at once, the lower
 * token's phone accepts the other's invitation.
 *
 * Once connected, each phone says it's there every couple of seconds, so both
 * notice a lost connection. It's reopened if it can be, with nothing lost:
 * messages are numbered, and kept until the other phone's had them.
 *
 * Everything here happens on `scope`'s thread.
 */
class MatchSession(
    private val finder: MatchFinder, private val identity: MatchIdentity, private val scope: CoroutineScope,
    private val patience: MatchPatience = MatchPatience(),
) {
    sealed interface Link {
        data object Idle : Link
        data object Searching : Link
        /** Opening a connection to `peer`, or joining it after accepting. */
        data class Connecting(val peer: MatchPeer) : Link
        /** `peer`'s been asked: waiting for an answer. */
        data class Inviting(val peer: MatchPeer) : Link
        data class Connected(val peer: MatchPeer) : Link
    }

    /** Another phone's invitation, waiting for an answer. */
    class Invitation internal constructor(val peer: MatchPeer, internal val key: String, internal val wire: MatchWire)

    var link by mutableStateOf<Link>(Link.Idle)
        private set
    /** Phones found nearby. */
    var nearby by mutableStateOf<List<MatchPeer>>(emptyList())
        private set
    var invitation by mutableStateOf<Invitation?>(null)
        private set
    /** This phone sent the invitation that connected. */
    var invited = false
        private set
    /** The connection's been lost, and may come back. */
    var reconnecting by mutableStateOf(false)
        private set
    /** Why the last invitation or connection didn't work out. */
    var problem by mutableStateOf<String?>(null)

    private var typed by mutableStateOf(identity.name)
    /** The name the other phone sees. Saved for next time. */
    var name: String
        get() = typed
        set(value) {
            typed = value
            identity.name = value.trim()
        }

    var onMessage: ((MatchMessage) -> Unit)? = null
    var onConnect: ((MatchPeer) -> Unit)? = null
    var onDisconnect: ((MatchPeer) -> Unit)? = null

    /** Settles which invitation's kept when both phones invite each other. */
    private val token = Random.nextULong()
    /** Each phone found, and what it's advertised as. */
    private var services = mapOf<MatchPeer, String>()
    private var listener: ServerSocket? = null
    private var browsing = false
    /** The connected opponent's. */
    private var wire: MatchWire? = null
    /** This phone's invitation. */
    private var outgoing: MatchWire? = null
    /** Opened by other phones, which haven't said what they want yet. */
    private val arriving = mutableListOf<MatchWire>()
    /** The other phone's crossed invitation, in case this phone's fails. */
    private var crossed: Invitation? = null
    private var timeout: Job? = null

    /** Names this connection, for reopening it. Made by the phone that invites. */
    private var key = ""
    private var opponentService: String? = null
    /** Messages sent that the other phone hasn't said it's had. */
    private val outbox = ArrayDeque<MatchFrame.Game>()
    private var sent = 0
    private var received = 0
    private var lastHeard = 0.0
    private var heartbeat: Job? = null
    private var reconnection: Job? = null

    val opponent: MatchPeer? get() = (link as? Link.Connected)?.peer

    // MARK: Who's who

    /** This phone, as others see it. */
    private val me: MatchPeer get() = MatchPeer(identity.id, peerName(name))

    companion object {
        /** The name and ID share Bonjour's service name, at most 63 bytes of UTF-8. */
        fun peerName(name: String): String {
            var trimmed = name.trim().ifEmpty { "Futz player" }
            while (trimmed.encodeToByteArray().size > 54) trimmed = trimmed.dropLast(if (trimmed.last().isLowSurrogate()) 2 else 1)
            return trimmed
        }

        /** Who's advertised as `service`. */
        fun peer(service: String): MatchPeer? {
            val split = service.lastIndexOf('~')
            return if (split < 0) null else MatchPeer(service.substring(split + 1), service.substring(0, split))
        }

        private fun unreachable(peer: MatchPeer) = "Couldn't reach ${peer.displayName}. Check that both phones are on the same Wi-Fi."
    }

    // MARK: Searching

    /** Advertises this phone and looks for others. A changed name takes effect here. */
    fun startSearching() {
        if (link != Link.Idle) return
        nearby = emptyList()
        services = emptyMap()
        problem = null
        link = Link.Searching
        listen()
        browse()
    }

    /** Stops advertising and looking, and drops any connection. */
    fun stop() {
        hangUp()
        stopLooking()
        nearby = emptyList()
        link = Link.Idle
    }

    /** Stops advertising and looking, and drops every invitation. */
    private fun stopLooking() {
        finder.hide()
        listener?.close()
        listener = null
        stopInviting()
    }

    /**
     * Stops looking, and drops every invitation. Still advertises: that lets
     * the other phone reconnect.
     */
    private fun stopInviting() {
        timeout?.cancel()
        stopBrowsing()
        outgoing?.close()
        outgoing = null
        crossed?.wire?.close()
        crossed = null
        invitation?.wire?.close(MatchFrame.Decline)
        invitation = null
        arriving.forEach { it.close() }
        arriving.clear()
    }

    private fun listen() {
        val socket = try {
            ServerSocket(0)
        } catch (_: IOException) {
            problem = "Couldn't show this phone to others nearby."
            return
        }
        listener = socket
        advertise()
        thread(name = "futz.match.listen", isDaemon = true) {
            try {
                while (true) {
                    val caller = socket.accept()
                    scope.launch { if (listener === socket) arrived(caller) else caller.close() }
                }
            } catch (_: IOException) {
                // Closed; or, now and then, taken away by Android.
                scope.launch {
                    if (listener !== socket) return@launch
                    listener = null
                    delay(1000)
                    if (listener == null && link != Link.Idle) listen()
                }
            }
        }
    }

    /** Marked busy during a match, so others leave this phone out of their lists. */
    private fun advertise() {
        listener?.let { finder.advertise("${me.displayName}~${me.id}", it.localPort, opponent != null) }
    }

    private fun browse() {
        browsing = true
        finder.browse(::found) {
            problem = "Couldn't look for phones nearby. Check that Wi-Fi's on."
            // Try again shortly, if this phone's still looking.
            scope.launch {
                delay(2000)
                if (browsing && link == Link.Searching) browse()
            }
        }
    }

    private fun stopBrowsing() {
        browsing = false
        finder.stopBrowsing()
    }

    private fun found(names: List<String>) {
        services = names.mapNotNull { service -> peer(service)?.let { it to service } }
            // This phone's own might be there more than once, numbered.
            .filter { (peer) -> !peer.id.startsWith(identity.id) }.toMap()
        nearby = services.keys.sortedWith(compareBy({ it.displayName }, { it.id }))
    }

    private fun open(service: String) = MatchWire.to(scope) { runBlocking(scope.coroutineContext) { finder.locate(service) } }

    // MARK: Inviting

    fun invite(peer: MatchPeer) {
        // They've asked already: that's a yes.
        if (invitation?.peer?.id == peer.id) return answer(true)
        if (link != Link.Searching) return
        val service = services[peer] ?: return
        problem = null
        link = Link.Connecting(peer)
        stopBrowsing()

        val key = MatchSetup.newId()
        val wire = open(service)
        outgoing = wire
        wire.onReady = {
            if (outgoing === wire) {
                wire.send(MatchFrame.Invite(me.id, me.displayName, token, key))
                link = Link.Inviting(peer)
                giveUp(wire, patience.answer, "${peer.displayName} didn't answer. Both phones need the same version of Futz.")
            }
        }
        wire.onFrame = { frame ->
            if (outgoing === wire) when (frame) {
                MatchFrame.Accept -> {
                    outgoing = null
                    opponentService = service
                    connected(wire, peer, true, key)
                }
                MatchFrame.Decline -> failed(wire, "${peer.displayName} can't play just now.")
                else -> Unit
            }
        }
        wire.onClose = { failed(wire, if (link == Link.Inviting(peer)) "Lost touch with ${peer.displayName}." else unreachable(peer)) }
        giveUp(wire, patience.reach, unreachable(peer))
        wire.start()
    }

    private fun giveUp(wire: MatchWire, after: Double, why: String) {
        timeout?.cancel()
        timeout = scope.launch {
            delay((after * 1000).toLong())
            failed(wire, why)
        }
    }

    /** This phone's invitation came to nothing. */
    private fun failed(wire: MatchWire, why: String) {
        if (outgoing !== wire) return
        outgoing = null
        wire.close()
        // They'd invited this phone too: take that one.
        crossed?.let {
            crossed = null
            return accept(it)
        }
        problem = why
        link = Link.Searching
        browse()
        timeout?.cancel()
    }

    // MARK: Being invited

    private fun arrived(socket: Socket) {
        val wire = MatchWire.from(socket, scope)
        arriving += wire
        wire.onFrame = { frame ->
            if (wire in arriving) when (frame) {
                is MatchFrame.Invite -> {
                    arriving -= wire
                    asked(Invitation(MatchPeer(frame.id, frame.name), frame.key, wire), frame.token)
                }
                is MatchFrame.Resume -> {
                    arriving -= wire
                    resumed(wire, frame.key, frame.received)
                }
                else -> Unit
            }
        }
        wire.onClose = {
            wire.close()
            arriving -= wire
            if (crossed?.wire === wire) crossed = null
            // They thought better of it.
            if (invitation?.wire === wire) invitation = null
        }
        wire.start()
    }

    private fun asked(asking: Invitation, theirs: ULong) {
        val asked = when (val link = link) {
            is Link.Connecting -> link.peer.takeIf { outgoing != null }
            is Link.Inviting -> link.peer
            else -> null
        }
        when {
            // Both invited each other at once: the lower token accepts.
            asked?.id == asking.peer.id -> if (token < theirs) accept(asking) else {
                crossed?.wire?.close()
                crossed = asking
            }
            link == Link.Searching && invitation == null -> invitation = asking
            // Busy, or already asked.
            else -> asking.wire.close(MatchFrame.Decline)
        }
    }

    fun answer(yes: Boolean) {
        val asked = invitation ?: return
        invitation = null
        if (yes) accept(asked) else asked.wire.close(MatchFrame.Decline)
    }

    private fun accept(invitation: Invitation) {
        timeout?.cancel()
        outgoing?.close()
        outgoing = null
        problem = null
        link = Link.Connecting(invitation.peer)
        invitation.wire.send(MatchFrame.Accept)
        connected(invitation.wire, invitation.peer, false, invitation.key)
    }

    // MARK: Connected

    private fun connected(wire: MatchWire, peer: MatchPeer, invited: Boolean, key: String) {
        this.invited = invited
        this.key = key
        outbox.clear()
        sent = 0
        received = 0
        stopInviting()
        nearby = emptyList()
        link = Link.Connected(peer)
        advertise()
        take(wire)
        heartbeat?.cancel()
        heartbeat = scope.launch {
            while (isActive) {
                delay((patience.beat * 1000).toLong())
                checkIn()
            }
        }
        onConnect?.invoke(peer)
    }

    /** Talks to the opponent over `new` from now on. */
    private fun take(new: MatchWire) {
        wire?.takeIf { it !== new }?.close()
        wire = new
        reconnecting = false
        reconnection?.cancel()
        lastHeard = now()
        new.onReady = null
        new.onFrame = { frame ->
            if (new === wire) {
                lastHeard = now()
                when (frame) {
                    // One sent again after reconnecting may have got here already.
                    is MatchFrame.Game -> if (frame.number == received + 1) {
                        received = frame.number
                        onMessage?.invoke(frame.message)
                    }
                    is MatchFrame.Alive -> outbox.removeAll { it.number <= frame.received }
                    MatchFrame.Bye -> dropped()
                    else -> Unit
                }
            }
        }
        new.onClose = { if (new === wire) lost() }
    }

    /**
     * Every couple of seconds: tells the other phone this one's there, and
     * notices if it's gone quiet. (TCP alone can take minutes to, when
     * something sent is waiting to get through.)
     */
    private fun checkIn() {
        val wire = wire ?: return
        if (now() - lastHeard > patience.silence) lost() else wire.send(MatchFrame.Alive(received))
    }

    /**
     * The connection went without a goodbye. The phone that invited opens
     * another, and each sends again whatever the other hasn't had.
     */
    private fun lost() {
        if (opponent == null || reconnecting) return
        wire?.close()
        wire = null
        reconnecting = true
        reconnection?.cancel()
        reconnection = scope.launch {
            val deadline = now() + patience.reconnect
            while (now() < deadline) {
                reopen()
                delay((patience.retry * 1000).toLong())
            }
            dropped()
        }
    }

    private fun reopen() {
        val service = opponentService?.takeIf { invited } ?: return
        outgoing?.close()
        val wire = open(service)
        outgoing = wire
        wire.onReady = { wire.send(MatchFrame.Resume(key, received)) }
        wire.onFrame = { frame ->
            if (outgoing === wire) when (frame) {
                is MatchFrame.Resumed -> {
                    outgoing = null
                    take(wire)
                    sendAgain(frame.received)
                }
                // They've given up on the match.
                MatchFrame.Bye -> dropped()
                else -> Unit
            }
        }
        wire.start()
    }

    /** The other phone's opened another connection for this match. */
    private fun resumed(wire: MatchWire, key: String, theirs: Int) {
        if (opponent == null || key != this.key) return wire.close(MatchFrame.Bye)
        take(wire)
        wire.send(MatchFrame.Resumed(received))
        sendAgain(theirs)
    }

    private fun sendAgain(had: Int) {
        outbox.removeAll { it.number <= had }
        outbox.forEach { wire?.send(it) }
    }

    /** Ends the connection for good, telling the other phone if it can. */
    private fun hangUp() {
        heartbeat?.cancel()
        reconnection?.cancel()
        reconnecting = false
        wire?.close(MatchFrame.Bye)
        wire = null
        outbox.clear()
    }

    /** The opponent's gone. */
    private fun dropped() {
        val peer = opponent ?: return
        hangUp()
        stopLooking()
        link = Link.Idle
        onDisconnect?.invoke(peer)
    }

    /** Sends it now, or once reconnected. */
    fun send(message: MatchMessage) {
        if (opponent == null) return
        sent += 1
        val frame = MatchFrame.Game(sent, message)
        outbox += frame
        wire?.send(frame)
    }

    /** For trying things out: loses the connection as going out of range does. Nothing gets through, and neither phone's told. */
    fun debugSever() {
        wire?.severed = true
    }
}
