package au.com.sharpblue.futz.core

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch

/** What every game's store has: whether it's busy, and what went wrong. */
abstract class GameStore {
    var error by mutableStateOf<String?>(null)
    var busy by mutableStateOf(false)
        protected set

    /** What `op` gives, or null (with [error] set) if it fails. */
    protected suspend fun <T> trying(op: suspend () -> T): T? = try {
        op()
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        error = e.message ?: "Something went wrong"
        null
    }

    /** As [trying], and [busy] meanwhile. */
    protected suspend fun <T> whileBusy(op: suspend () -> T): T? {
        busy = true
        try {
            return trying(op)
        } finally {
            busy = false
        }
    }
}

/** For what a tap starts, which carries on if its screen goes. */
val appScope: CoroutineScope by lazy { MainScope() }

fun go(op: suspend CoroutineScope.() -> Unit): Job = appScope.launch(block = op)

/** Seconds, by a clock that only goes forward. */
fun now(): Double = System.nanoTime() / 1e9

/** "4:07", or "1:02:33" past an hour. */
fun formatDuration(seconds: Double): String {
    val s = maxOf(0, seconds.toInt())
    val (h, m, sec) = Triple(s / 3600, s % 3600 / 60, s % 60)
    return if (h > 0) "%d:%02d:%02d".format(h, m, sec) else "%d:%02d".format(m, sec)
}

/** "1 move", "2 moves". */
fun count(n: Int, one: String, many: String = one + "s") = "$n ${if (n == 1) one else many}"

/** The numbers behind each background's stars, embers and grain: the same every time. */
class Lcg(private var seed: Long) {
    fun step(): Long {
        seed = seed * 6364136223846793005 + 1442695040888963407
        return seed
    }

    /** From 0 up to 1. */
    fun next(): Double = (step() ushr 33) / (1L shl 31).toDouble()
}
