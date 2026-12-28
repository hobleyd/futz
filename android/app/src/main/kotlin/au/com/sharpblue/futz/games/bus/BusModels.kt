package au.com.sharpblue.futz.games.bus

import au.com.sharpblue.futz.core.EngineCalling
import au.com.sharpblue.futz.core.ask
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** Where a game can start (core/src/bus/mod.rs); it goes up from there. */
@Serializable
data class BusStart(
    val id: String, val name: String, val blurb: String,
    /** The first level, and what's in it. */
    val level: Int, val colours: Int, val buses: Int,
)

/** Bus Stop's front page (`bus.catalog`): where to start, and how you've done. */
@Serializable
data class BusCatalog(val starts: List<Entry>, val inProgress: Boolean) {
    @Serializable
    data class Entry(
        val start: BusStart,
        /** Games finished. */
        val played: Int,
        /** The furthest level reached in one. */
        val best: Int? = null,
    )
}

/** Its `id` is unique within the level. */
@Serializable
data class BusVehicle(val id: Int, val colour: Int, val aboard: Int)

@Serializable
data class BusQueue(
    /** The colours still queueing, front first. */
    val people: List<Int>,
    /** How many have boarded from this queue this level. */
    val gone: Int,
)

/** A game (core/src/bus/game.rs). */
@Serializable
data class BusGame(
    val id: String, val start: BusStart, val level: Int, val seats: Int, val queues: List<BusQueue>,
    /** The depot: each lane's buses, front first. Only the front one can go. */
    val lanes: List<List<BusVehicle>>,
    val stops: List<BusVehicle?>,
    /** People carried over the whole game. */
    val carried: Int,
    /** A bus has been sent this level, and can be taken back. */
    val canUndo: Boolean,
    val over: Boolean,
)

/** One thing that happened after a bus was sent (core/src/bus/yard.rs). */
@Serializable
data class BusStep(
    val kind: Kind, val bus: Int, val stop: Int,
    /** The queue the person boarding came from. */
    val queue: Int? = null,
) {
    @Serializable
    enum class Kind { @SerialName("sent") Sent, @SerialName("boarded") Boarded, @SerialName("left") Left }
}

@Serializable
data class BusSendResult(
    /** In order; empty if the bus couldn't go. */
    val steps: List<BusStep>,
    /** It finished the level: `game` is at the start of the next. */
    val cleared: Boolean,
    val game: BusGame,
)

/**
 * The street as it's drawn. The engine answers a move all at once; the scene
 * gets there a step at a time, so each person can be seen getting on. A bus
 * sets off as soon as it's sent, though, ahead of any boarding still to show.
 */
data class BusScene(
    val level: Int, val seats: Int, val lanes: Int, val stops: Int,
    /** The most buses in a lane at the start. */
    val depth: Int,
    val people: List<Person>, val buses: List<Bus>, val carried: Int,
    /** The buses `Waiting`, in the order they were sent. */
    private val line: List<Int> = emptyList(),
) {
    data class Person(val id: Int, val colour: Int, val queue: Int, val place: Place) {
        sealed interface Place {
            /** This many from the front of their queue. */
            data class Queue(val position: Int) : Place
            /** On the bus at this stop. */
            data class Aboard(val stop: Int) : Place
        }
    }

    data class Bus(val id: Int, val colour: Int, val aboard: Int, val place: Place) {
        sealed interface Place {
            data class Depot(val lane: Int, val depth: Int) : Place
            data class Stop(val stop: Int) : Place
            /**
             * Sent to this stop, which the bus before it hasn't been seen to
             * leave: at the mouth of its lane, ready to go.
             */
            data class Waiting(val stop: Int, val lane: Int) : Place
            data object Gone : Place
        }
    }

    constructor(game: BusGame) : this(
        game.level, game.seats, game.lanes.size, game.stops.size, game.lanes.maxOfOrNull { it.size } ?: 0,
        people = game.queues.flatMapIndexed { q, queue ->
            queue.people.mapIndexed { i, colour -> Person((queue.gone + i) * game.queues.size + q, colour, q, Person.Place.Queue(i)) }
        },
        // One order whatever's where, so a bus keeps its place among the views.
        buses = (game.lanes.flatMapIndexed { l, lane -> lane.mapIndexed { d, bus -> Bus(bus.id, bus.colour, bus.aboard, Bus.Place.Depot(l, d)) } } +
            game.stops.mapIndexedNotNull { s, bus -> bus?.let { Bus(it.id, it.colour, it.aboard, Bus.Place.Stop(s)) } }).sortedBy { it.id },
        carried = game.carried,
    )

    /** The buses waiting at the mouth of a lane, first sent first. */
    fun waitingBuses(lane: Int): List<Int> = line.filter { id -> buses.any { it.id == id && (it.place as? Bus.Place.Waiting)?.lane == lane } }

    /** Buses still to leave. */
    val busesLeft: Int get() = buses.count { it.place != Bus.Place.Gone }

    /** The colours queueing, front first. */
    fun waiting(queue: Int): List<Int> = people.filter { it.queue == queue }
        .mapNotNull { p -> (p.place as? Person.Place.Queue)?.let { it.position to p.colour } }.sortedBy { it.first }.map { it.second }

    /** The scene after a step. */
    fun after(step: BusStep): BusScene {
        val bus = buses.firstOrNull { it.id == step.bus } ?: return this
        fun placed(id: Int, place: Bus.Place) = buses.map { if (it.id == id) it.copy(place = place) else it }
        when (step.kind) {
            BusStep.Kind.Sent -> {
                val lane = (bus.place as? Bus.Place.Depot)?.lane ?: return this
                val taken = buses.any { it.place == Bus.Place.Stop(step.stop) }
                val moved = placed(bus.id, if (taken) Bus.Place.Waiting(step.stop, lane) else Bus.Place.Stop(step.stop)).map {
                    val at = it.place
                    if (at is Bus.Place.Depot && at.lane == lane) it.copy(place = Bus.Place.Depot(lane, at.depth - 1)) else it
                }
                return copy(buses = moved, line = if (taken) line + bus.id else line)
            }
            BusStep.Kind.Boarded -> return copy(
                buses = buses.map { if (it.id == bus.id) it.copy(aboard = it.aboard + 1) else it },
                carried = carried + 1,
                people = people.map { p ->
                    val at = p.place
                    if (p.queue != step.queue || at !is Person.Place.Queue) p
                    else p.copy(place = if (at.position == 0) Person.Place.Aboard(step.stop) else Person.Place.Queue(at.position - 1))
                },
            )
            BusStep.Kind.Left -> {
                val gone = copy(buses = placed(bus.id, Bus.Place.Gone), people = people.filter { it.place != Person.Place.Aboard(step.stop) })
                // The next bus waiting for the stop pulls in.
                val next = line.firstOrNull { id -> buses.any { it.id == id && (it.place as? Bus.Place.Waiting)?.stop == step.stop } } ?: return gone
                return gone.copy(buses = gone.buses.map { if (it.id == next) it.copy(place = Bus.Place.Stop(step.stop)) else it }, line = line - next)
            }
        }
    }
}

/** Everything Bus Stop asks of the engine, typed, so the store can be tested against a fake. */
interface BusService {
    suspend fun catalog(): BusCatalog
    suspend fun current(): BusGame?
    suspend fun newGame(start: String): BusGame
    suspend fun send(bus: Int): BusSendResult
    suspend fun undo(): BusGame
}

/** `BusService` over the Rust engine (`bus.*` in core/src/api/bus.rs). */
class EngineBusService(private val engine: EngineCalling) : BusService {
    override suspend fun catalog(): BusCatalog = engine.ask("bus.catalog")
    override suspend fun current(): BusGame? = engine.ask("bus.current")
    override suspend fun newGame(start: String): BusGame = engine.ask("bus.new", "start" to start)
    override suspend fun send(bus: Int): BusSendResult = engine.ask("bus.send", "bus" to bus)
    override suspend fun undo(): BusGame = engine.ask("bus.undo")
}
