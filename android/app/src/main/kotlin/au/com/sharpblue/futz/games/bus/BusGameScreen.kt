package au.com.sharpblue.futz.games.bus

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.*
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import au.com.sharpblue.futz.core.*
import au.com.sharpblue.futz.history.PastGame
import au.com.sharpblue.futz.history.PastGamesLink
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/** Where everything goes, for the space there is, in dp. */
private class StreetPlan(val width: Float, val height: Float, scene: BusScene) {
    /** The middle of the street, where everything stops: all of it on a phone. The road and depot carry on past it. */
    private val street = min(width, 620f)
    private val left = (width - street) / 2
    val lanes = max(1, scene.lanes)
    val stops = max(1, scene.stops)
    // On a short screen the queues close up first.
    val personRow = (height * 0.07f).coerceIn(34f, 44f)
    val personScale = min(1f, (personRow - 2) / PersonSize.HEIGHT)
    val road = Rect(Offset(0f, personRow * ROWS + 26), Size(width, 118f))
    val depot = Rect(0f, road.bottom + 6, width, max(road.bottom + 6, height))
    // Parked nose to tail, as big as the fullest lane allows.
    private val depotScale: Float
    private val depotRow: Float

    init {
        val row = (depot.height - MOUTH - 6) / max(2, scene.depth)
        depotScale = max(0.3f, minOf((street / lanes - 10) / BusSize.WIDTH, (row - 6) / BusSize.LENGTH, 0.9f))
        depotRow = min(row, BusSize.LENGTH * depotScale + 8)
    }

    val roads = BusRoad(road.top + 34, road.top + 90, width)

    /** Where the `i`th of `count` equal parts across the street starts. */
    fun edge(i: Int, count: Int) = left + street / count * i
    fun across(i: Int, count: Int) = left + street / count * (i + 0.5f)

    /** The front of each queue is at the kerb by the middle of the street; the queue snakes outwards and back, row by row. */
    fun person(queue: Int, position: Int): Offset {
        val i = min(position, SHOWN - 1)
        val (row, along) = i / PER_ROW to i % PER_ROW
        val step = if (row % 2 == 0) along else PER_ROW - 1 - along
        val out = 12 + min(46f, (street / 2 - 22) / PER_ROW) * (step + 0.5f)
        return Offset(width / 2 + if (queue == 0) -out else out, road.top - 6 - personRow * (row + 0.5f))
    }

    /** Partway between two places, for someone moving up. */
    fun person(queue: Int, along: Double): Offset {
        val place = max(0.0, along)
        val ahead = place.toInt()
        return lerp(person(queue, ahead), person(queue, ahead + 1), (place - ahead).toFloat())
    }

    fun stop(s: Int) = Offset(across(s, stops), roads.bayY)

    /** Where a bus parks. (One that's left has driven off from wherever it was.) */
    fun bus(bus: BusScene.Bus, scene: BusScene): BusPose = when (val place = bus.place) {
        is BusScene.Bus.Place.Stop -> BusPose(stop(place.stop), 0f, min(1f, (street / stops - 26) / BusSize.LENGTH))
        is BusScene.Bus.Place.Depot -> inLane(place.lane, spot(bus, scene) ?: place.depth, scene)
        is BusScene.Bus.Place.Waiting -> inLane(place.lane, spot(bus, scene) ?: 0, scene)
        BusScene.Bus.Place.Gone -> BusPose(Offset.Zero, 0f, 1f)
    }

    /** How many are ahead of a bus in its lane, counting any waiting to pull out. */
    fun spot(bus: BusScene.Bus, scene: BusScene): Int? = when (val place = bus.place) {
        is BusScene.Bus.Place.Depot -> scene.waitingBuses(place.lane).size + place.depth
        is BusScene.Bus.Place.Waiting -> scene.waitingBuses(place.lane).indexOf(bus.id)
        else -> null
    }

    /** So many from the front of a lane. With a bus waiting to pull out, the whole lane's rolled up to the road. */
    private fun inLane(lane: Int, n: Int, scene: BusScene): BusPose {
        val up = if (scene.waitingBuses(lane).isEmpty()) 0f else MOUTH
        return BusPose(Offset(across(lane, lanes), depot.top + MOUTH - up + depotRow * (n + 0.5f)), UP, depotScale)
    }

    companion object {
        const val PER_ROW = 5
        private const val ROWS = 4
        /** People shown in each queue; the rest are counted. */
        const val SHOWN = PER_ROW * ROWS
        /** Clear ground between the front of the lanes and the road. */
        private const val MOUTH = 34f

        /** How much bigger than a phone's to draw it. */
        fun zoom(room: Room): Float = min(room.width / 440, room.height / 640).coerceIn(1f, 1.9f)
    }
}

/** Playing: the two queues on the pavement, the stops on the road, and the depot below. */
@Composable
fun BusGameScreen(store: BusStore, onBack: () -> Unit) {
    var replacing by remember { mutableStateOf(false) }
    /** Another game, from where this one started. */
    fun again() {
        store.game?.start?.id?.let { go { store.start(it) } }
    }
    Feel(store.scene?.carried, Buzz.Light) { old, new -> (new ?: 0) > (old ?: 0) }
    Feel(store.scene?.busesLeft, Buzz.Medium)
    Feel(store.refused, Buzz.Warning)
    Feel(store.cleared, Buzz.Success)
    Feel(store.ended, Buzz.Error) { _, ended -> ended }

    StreetScreen(onBack, listOf(MenuItem("New game", Sym.restart) { if (store.inProgress != null) replacing = true else again() })) {
        val scene = store.scene ?: return@StreetScreen Nothing("No game", Sym.bus)
        Column(Modifier.fillMaxSize(), Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                BlindText("Level ${scene.level}")
                UndoButton(store.game?.canUndo == true) { go { store.undo() } }
                Spacer(Modifier.weight(1f))
                Figure("Carried", scene.carried)
                Figure("Buses left", scene.busesLeft)
            }
            RoomReader(Modifier.weight(1f)) { room ->
                // Laid out as for a phone, then magnified to fill a tablet.
                val zoom = StreetPlan.zoom(room)
                val density = LocalDensity.current
                CompositionLocalProvider(LocalDensity provides Density(density.density * zoom, 1f)) {
                    AnimatedContent(scene to store.undos, Modifier.fillMaxSize(), transitionSpec = { fadeIn(tween(300)) togetherWith fadeOut(tween(300)) },
                        contentKey = { (shown, undos) -> "${store.game?.id}-${shown.level}-$undos" }, label = "level") { (shown) ->
                        StreetScene(shown, remember(room, shown.level, shown.depth) { StreetPlan(room.width / zoom, room.height / zoom, shown) }, store.refused) { bus -> go { store.send(bus) } }
                    }
                }
            }
        }
        var level by remember { mutableIntStateOf(0) }
        store.cleared?.let { level = it }
        AnimatedVisibility(store.cleared != null, Modifier.align(Alignment.Center), enter = scaleIn(spring(0.8f, 400f), 0.8f) + fadeIn(), exit = scaleOut(targetScale = 0.8f) + fadeOut()) {
            Column(Modifier.glow(RoundedCornerShape(12.dp), Color.Black.a(0.3f), 14.dp, 6.dp), Arrangement.spacedBy(10.dp), Alignment.CenterHorizontally) {
                BlindText("Level $level done", 32)
                BlindText("Next: level ${level + 1}", 20)
            }
        }
        if (store.ended) Box(Modifier.matchParentSize().background(Color.Black.a(0.35f)).clickable(remember { MutableInteractionSource() }, null) {})
        AnimatedVisibility(store.ended, Modifier.align(Alignment.Center), enter = scaleIn(spring(0.8f, 400f), 0.9f) + fadeIn()) { TheEnd(); GameOver(store, scene, ::again, onBack) }
    }
    if (replacing) Confirm("Start a new game?", "Start", "You'll go back to level ${store.game?.start?.level ?: 1}.", { replacing = false }) { again() }
}

/** Up by the level, not under the depot, which needs all the height there is. */
@Composable
private fun UndoButton(enabled: Boolean, onClick: () -> Unit) {
    val shape = RoundedCornerShape(10.dp)
    val ink = Street.ink.a(if (enabled) 1f else 0.35f)
    Row(Modifier.press(enabled, onClick = onClick).background(Street.card, shape).border(1.dp, ink.a(if (enabled) 0.4f else 0.15f), shape).padding(horizontal = 12.dp, vertical = 9.dp),
        Arrangement.spacedBy(5.dp), Alignment.CenterVertically) {
        Ic(Sym.undo, 18, ink)
        Sign("Undo", 16, ink)
    }
}

@Composable
private fun Figure(name: String, value: Int) = Column(Modifier.semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.End) {
    Sign("$value", 20)
    Txt(name, 11, color = Street.ink.a(0.7f), weight = FontWeight.SemiBold)
}

@Composable
private fun GameOver(store: BusStore, scene: BusScene, onAgain: () -> Unit, onDone: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    Column(Modifier.padding(28.dp).widthIn(max = 420.dp).fillMaxWidth().glow(shape, Color.Black.a(0.35f), 16.dp, 8.dp).background(Street.card, shape).padding(22.dp),
        Arrangement.spacedBy(12.dp), Alignment.CenterHorizontally) {
        val fronts = listOf(0, 1).mapNotNull { scene.waiting(it).firstOrNull() }.distinct().sorted().joinToString(" and ") { Livery.of(it).name.lowercase() }
        BlindText("Not in service", 28)
        Txt("Next to board: $fronts. None of the buses at the stops match.", 15, align = TextAlign.Center)
        Sign("Level ${scene.level}", 44)
        if (store.newBest) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Ic(Sym.star, 20)
            Sign("Your furthest yet", 17)
        }
        Txt("${scene.carried} carried${store.best?.takeIf { !store.newBest }?.let { " · furthest level $it" } ?: ""}", 15, color = Street.ink.a(0.7f))
        Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(8.dp)) {
            val button = RoundedCornerShape(10.dp)
            Box(Modifier.press(onClick = onAgain).background(Livery.of(0).color, button).padding(horizontal = 18.dp, vertical = 11.dp)) { Sign("Play Again", 18, Color.White) }
            Box(Modifier.press(onClick = onDone).border(1.dp, Street.ink.a(0.4f), button).padding(horizontal = 18.dp, vertical = 11.dp)) { Sign("Done", 18) }
        }
        PastGamesLink(PastGame.Bus)
    }
}

@Composable
private fun StreetScene(scene: BusScene, plan: StreetPlan, refused: BusStore.Refusal?, onSend: (Int) -> Unit) = Box(Modifier.fillMaxSize().clipToBounds()) {
    Ground(plan)
    for (queue in 0..1) QueueMarks(scene, plan, queue)
    for (bus in scene.buses) key(bus.id) { Bus(bus, scene, plan, refused, onSend) }
    for (person in scene.people) {
        // Those too far back to be coming into sight can wait.
        if ((person.place as? BusScene.Person.Place.Queue)?.let { it.position > StreetPlan.SHOWN + 1 } == true) continue
        key(person.id) { Person(person, plan) }
    }
}

@Composable
private fun Ground(plan: StreetPlan) {
    val measurer = rememberTextMeasurer(4)
    Canvas(Modifier.fillMaxSize()) {
        inDp {
            val (road, depot) = plan.road to plan.depot
            drawRect(Street.asphalt, road.topLeft, road.size)
            drawRect(Color.White.a(0.85f), Offset(0f, road.top - 4), Size(plan.width, 4f))
            for (s in 0 until plan.stops) {
                val at = Offset(plan.edge(s, plan.stops) + 4, road.top + 5)
                val bay = Size(plan.edge(1, plan.stops) - plan.edge(0, plan.stops) - 8, 58f)
                drawRoundRect(Street.paint, at, bay, CornerRadius(4f), Stroke(2f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(8f, 5f))))
                text(measurer, "BUS STOP", at + Offset(bay.width / 2, bay.height / 2), 13f, Street.paint.a(0.8f), Fonts.signs, FontWeight.Bold)
            }
            // The kerb side's for stopping; the far side's for passing.
            drawLine(Color.White.a(0.5f), Offset(0f, road.top + 66), Offset(plan.width, road.top + 66), 2f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(14f, 12f)))
            drawRect(Street.depot, depot.topLeft, depot.size)
            // Between the lanes, and outside the first and last if there's space.
            for (l in 0..plan.lanes) {
                val x = plan.edge(l, plan.lanes)
                if (x > 1 && x < plan.width - 1) drawLine(Color.White.a(0.45f), Offset(x, depot.top + 28), Offset(x, plan.height), 1.5f)
            }
            text(measurer, "Depot: tap a front bus", Offset(plan.width / 2, depot.top + 15), 15f, Color.White, Fonts.signs, FontWeight.Bold)
        }
    }
}

/** A pad under the front of the queue, and how many are out of sight. */
@Composable
private fun QueueMarks(scene: BusScene, plan: StreetPlan, queue: Int) {
    val measurer = rememberTextMeasurer(4)
    val waiting = scene.waiting(queue)
    val front = plan.person(queue, 0)
    val far = plan.person(queue, StreetPlan.PER_ROW - 1)
    val start = min(front.x, far.x) - 20
    Canvas(Modifier.offset(start.dp, 0.dp).size((abs(front.x - far.x) + 40).dp, plan.road.top.dp).semantics {
        contentDescription = "${if (queue == 0) "Left" else "Right"} queue, ${waiting.size} waiting" +
            if (waiting.isEmpty()) "" else ". From the front: ${waiting.take(8).joinToString { Livery.of(it).name }}"
    }) {
        inDp {
            val pad = Size(32f, plan.personRow + 2)
            val at = Offset(front.x - start - pad.width / 2, front.y - pad.height / 2)
            drawRoundRect(Street.paint.a(0.55f), at, pad, CornerRadius(7f))
            drawRoundRect(Street.ink.a(0.7f), at, pad, CornerRadius(7f), Stroke(1.5f))
            val hidden = waiting.size - StreetPlan.SHOWN
            if (hidden > 0) text(measurer, "+$hidden more", Offset((front.x + far.x) / 2 - start, 10f), 14f, Street.ink, Fonts.signs, FontWeight.Bold)
        }
    }
}

/** Walks someone from their place in the queue to wherever the scene next puts them. */
private class Walker(private var goal: BusScene.Person.Place) {
    sealed interface Doing {
        data class Standing(val place: Double) : Doing
        class MovingUp(val walk: QueueWalk) : Doing
        class Boarding(val walk: BoardingWalk) : Doing
        data object Aboard : Doing
    }

    /** `swing` is which foot's up, and how far: -1 to 1. */
    class Look(val point: Offset, val swing: Double = 0.0, val scale: Float = 1f, val alpha: Float = 1f)

    var doing by mutableStateOf(rest(goal))
        private set
    val walking: Boolean get() = doing is Doing.MovingUp || doing is Doing.Boarding

    /** Standing where they're to be. Those out of sight all wait at the last place shown. */
    private fun rest(place: BusScene.Person.Place): Doing = when (place) {
        is BusScene.Person.Place.Queue -> Doing.Standing(min(place.position, StreetPlan.SHOWN - 1).toDouble())
        is BusScene.Person.Place.Aboard -> Doing.Aboard
    }

    fun look(now: Double, queue: Int, plan: StreetPlan): Look = when (val doing = doing) {
        is Doing.Standing -> Look(plan.person(queue, doing.place))
        is Doing.MovingUp -> {
            // A step a place, so both feet are down on arriving.
            val place = doing.walk.place(now)
            Look(plan.person(queue, place), sin(PI * place))
        }
        is Doing.Boarding -> {
            val from = plan.person(queue, doing.walk.from)
            val end = (goal as? BusScene.Person.Place.Aboard)?.let { plan.stop(it.stop) } ?: from
            val done = doing.walk.progress(now)
            val steps = max(2, ((end - from).getDistance() / 36).roundToInt())
            val on = max(0.0, (done - 0.8) / 0.2).toFloat()
            Look(BoardingWalk.point(done, from, end), sin(PI * steps * done), 1 - 0.2f * on, 1 - on)
        }
        Doing.Aboard -> Look(plan.person(queue, 0), alpha = 0f)
    }

    fun go(to: BusScene.Person.Place, reduceMotion: Boolean) {
        if (goal == to) return
        goal = to
        val time = now()
        val (at, speed) = when (val doing = doing) {
            is Doing.Standing -> doing.place to 0.0
            is Doing.MovingUp -> doing.walk.place(time) to doing.walk.speed(time)
            else -> 0.0 to 0.0
        }
        val end = rest(to)
        doing = when {
            reduceMotion -> end
            end !is Doing.Standing -> Doing.Boarding(BoardingWalk(at, time))
            abs(end.place - at) > 0.001 -> Doing.MovingUp(QueueWalk(at, end.place, time, speed))
            else -> end
        }
    }

    suspend fun finish(done: Doing) {
        val end = when (done) {
            is Doing.MovingUp -> done.walk.start + done.walk.duration
            is Doing.Boarding -> done.walk.start + WalkTiming.BOARD
            else -> return
        }
        delay(((end - now() + 0.05) * 1000).toLong())
        // The end of an old walk doesn't stop a newer one.
        if (doing === done) doing = rest(goal)
    }
}

@Composable
private fun Person(person: BusScene.Person, plan: StreetPlan) {
    val still = LocalReduceMotion.current
    val walker = remember { Walker(person.place) }
    walker.go(person.place, still)
    val doing = walker.doing
    LaunchedEffect(doing) { walker.finish(doing) }
    val time = frameClock(walker.walking)
    val queued = person.place as? BusScene.Person.Place.Queue
    val shown by animateFloatAsState(if (queued == null || queued.position < StreetPlan.SHOWN) 1f else 0f, tween(if (still) 0 else 380, easing = EaseInOut), label = "shown")
    // Past the others queueing, but in under the roof of the bus.
    Canvas(Modifier.zIndex(if (queued == null) 0.5f else 0f).size(PersonSize.WIDTH.dp, PersonSize.HEIGHT.dp).graphicsLayer {
        val look = walker.look(time.value, person.queue, plan)
        translationX = (look.point.x - PersonSize.WIDTH / 2) * density
        translationY = (look.point.y - PersonSize.HEIGHT / 2) * density
        scaleX = plan.personScale * look.scale
        scaleY = plan.personScale * look.scale
        alpha = shown * look.alpha
    }) {
        val swing = walker.look(time.value, person.queue, plan).swing.toFloat()
        inDp { personFigure(person.id, person.colour, swing = swing) }
    }
}

/** Where a bus is meant to be: its place in the scene, how many are ahead of it, and where that is on screen. */
private data class BusGoal(val place: BusScene.Bus.Place, val spot: Int?, val pose: BusPose)

/** Drives a bus from each place it's meant to be to the next. */
private class Driver(first: BusGoal) {
    private var goal = first
    /** Where it was when it last stopped, which only its heading's taken from while it's where it's meant to be. */
    private var parked = first.pose
    var drive by mutableStateOf<BusDrive?>(null)
        private set

    /** Where it is when it isn't driving. The screen's layout can move that at any time, so it's worked out, not remembered. */
    private val still: BusPose get() = if (goal.place == BusScene.Bus.Place.Gone) parked else goal.pose.copy(heading = parked.heading)

    fun pose(now: Double): BusPose = drive?.pose(now) ?: still

    /** Takes it to a new place, setting off after `delay` if it's only moving up. */
    fun go(to: BusGoal, road: BusRoad, delay: Double, reduceMotion: Boolean) {
        val old = goal
        if (old == to) return
        if (old.place == to.place && old.spot == to.spot) {
            // Only the screen's layout has changed. A drive under way would
            // end in the wrong spot, so it's over: `still` has the right one.
            drive?.let { parked = it.last }
            drive = null
            goal = to
            return
        }
        val time = now()
        val from = pose(time)
        goal = to
        val next = when (to.place) {
            is BusScene.Bus.Place.Stop -> {
                // From alongside, the last bus needs a moment to get out first.
                val gap = if (old.place is BusScene.Bus.Place.Waiting) BusTiming.GAP else 0.0
                BusDrive(BusDrive.Kind.ToStop, road.toBay(from, to.pose.center.x), from, to.pose.scale, time + gap, BusTiming.TO_STOP)
            }
            BusScene.Bus.Place.Gone -> BusDrive(BusDrive.Kind.Leaving, road.away(from), from, from.scale, time, BusTiming.LEAVE)
            else -> BusDrive(BusDrive.Kind.Creeping, BusRoute(from.center, from.heading).apply { line(to.pose.center) }, from, to.pose.scale, time + delay, BusTiming.CREEP)
        }
        if (reduceMotion || next.route.length <= 0.5f) {
            parked = next.last
            drive = null
        } else drive = next
    }

    suspend fun finish(done: BusDrive) {
        delay(((done.end - now() + 0.05) * 1000).toLong())
        if (drive !== done) return
        parked = done.last
        drive = null
    }
}

@Composable
private fun Bus(bus: BusScene.Bus, scene: BusScene, plan: StreetPlan, refused: BusStore.Refusal?, onSend: (Int) -> Unit) {
    val goal = BusGoal(bus.place, plan.spot(bus, scene), plan.bus(bus, scene))
    val driver = remember { Driver(goal) }
    val depth = (bus.place as? BusScene.Bus.Place.Depot)?.depth
    // Each bus behind moves off a moment after the one in front.
    driver.go(goal, plan.roads, depth?.let { 0.25 + 0.1 * it } ?: 0.0, LocalReduceMotion.current)
    val drive = driver.drive
    LaunchedEffect(drive) { drive?.let { driver.finish(it) } }
    val gone = bus.place == BusScene.Bus.Place.Gone
    if (gone && drive == null) return

    val time = frameClock(drive != null)
    // A seat's taken as whoever's boarding gets there. Each has its own wait:
    // one animation with a delay would start again with every boarding.
    val boarded by rememberUpdatedState(bus.aboard)
    val wait by rememberUpdatedState(if (LocalReduceMotion.current) 0L else ((WalkTiming.BOARD - 0.1) * 1000).toLong())
    var seated by remember { mutableIntStateOf(bus.aboard) }
    LaunchedEffect(Unit) {
        snapshotFlow { boarded }.collect { launch { delay(wait); seated = it } }
    }
    val aboard by animateFloatAsState(seated.toFloat(), tween(200), label = "aboard")
    val blocked by animateFloatAsState(if ((depth ?: 0) > 0) 1f else 0f, tween(300), label = "blocked")
    val shake = remember { Animatable(0f) }
    LaunchedEffect(refused) {
        if (refused?.bus != bus.id) return@LaunchedEffect
        shake.snapTo(0f)
        shake.animateTo(0f, keyframes {
            durationMillis = 320
            6f at 60
            -6f at 160
            3f at 240
        })
    }
    // A little bigger than the bus, for a finger.
    val (w, h) = BusSize.LENGTH + 20 to BusSize.WIDTH + 20
    val tap = if (depth != null) Modifier.clickable(null, null, onClickLabel = "send it") { onSend(bus.id) } else Modifier
    Canvas(Modifier.zIndex(if (gone || bus.place is BusScene.Bus.Place.Stop) 1f else 0f).size(w.dp, h.dp).graphicsLayer {
        val pose = driver.pose(time.value)
        translationX = (pose.center.x - w / 2 + shake.value) * density
        translationY = (pose.center.y - h / 2) * density
        rotationZ = pose.heading * 180 / PI.toFloat()
        scaleX = pose.scale
        scaleY = pose.scale
    }.then(tap).semantics { if (!gone) contentDescription = describe(bus, scene.seats) }) {
        val now = time.value
        val heading = driver.pose(now).heading
        inDp {
            val middle = Offset(w / 2, h / 2)
            // Its shadow falls the same way whichever way it's turned.
            val turn = -heading
            val fall = Offset(2 * kotlin.math.cos(turn) - 5 * sin(turn), 2 * sin(turn) + 5 * kotlin.math.cos(turn))
            drawRoundRect(Color.Black.a(0.28f), middle + fall - Offset(BusSize.LENGTH / 2, BusSize.WIDTH / 2), Size(BusSize.LENGTH, BusSize.WIDTH), CornerRadius(10f))
            busFigure(middle, bus.colour, aboard, scene.seats, heading, drive?.braking(now) == true, drive?.indicating(now) == true, blocked)
        }
    }
}

private fun describe(bus: BusScene.Bus, seats: Int): String {
    val name = "${Livery.of(bus.colour).name} bus"
    return when (val place = bus.place) {
        is BusScene.Bus.Place.Stop -> "$name at stop ${place.stop + 1}, ${bus.aboard} of $seats aboard"
        is BusScene.Bus.Place.Waiting -> "$name, waiting for stop ${place.stop + 1}"
        is BusScene.Bus.Place.Depot -> if (place.depth == 0) "$name, front of lane ${place.lane + 1}" else "$name, lane ${place.lane + 1}, behind ${place.depth}"
        BusScene.Bus.Place.Gone -> name
    }
}
