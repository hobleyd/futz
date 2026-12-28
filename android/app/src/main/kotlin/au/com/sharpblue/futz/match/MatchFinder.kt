package au.com.sharpblue.futz.match

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import androidx.annotation.RequiresApi
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.util.concurrent.Executor
import kotlin.coroutines.resume

/** How phones running Futz find each other: over Bonjour on a real phone, or a stand-in in tests. */
interface MatchFinder {
    /** Shows this phone to others, as `service`, answering at `port`. `busy`: in a match, so it's left out of their lists. */
    fun advertise(service: String, port: Int, busy: Boolean)
    fun hide()
    /** Looks for others, telling `found` whenever who's there (and not busy) changes. */
    fun browse(found: (List<String>) -> Unit, failed: () -> Unit)
    fun stopBrowsing()
    /** Where a phone answers, now. */
    suspend fun locate(service: String): List<InetSocketAddress>
}

/**
 * Bonjour, through Android's own `NsdManager`: phones on the same Wi-Fi.
 * Everything's on `scope`'s thread.
 */
class NsdFinder(context: Context, private val scope: CoroutineScope) : MatchFinder {
    private val nsd = context.getSystemService(NsdManager::class.java)
    // Some phones' Wi-Fi drops what isn't addressed to them alone, unless asked not to.
    private val multicast = context.applicationContext.getSystemService(WifiManager::class.java)
        .createMulticastLock("futz.match").apply { setReferenceCounted(false) }
    private val executor = Executor { scope.launch { it.run() } }

    // MARK: Advertising

    private data class Advert(val service: String, val port: Int, val busy: Boolean)

    private var wanted: Advert? = null
    /** Registered, or being so. */
    private var shown: Pair<Advert, NsdManager.RegistrationListener>? = null

    override fun advertise(service: String, port: Int, busy: Boolean) {
        wanted = Advert(service, port, busy)
        update()
    }

    override fun hide() {
        wanted = null
        update()
    }

    /**
     * Shows what's wanted. The last has to be gone first (Android would call
     * this one "Name (2)"), so it's called again when it is.
     */
    private fun update() {
        lock()
        val (advert, listener) = shown ?: return register()
        if (advert == wanted) return
        try {
            nsd.unregisterService(listener)
        } catch (_: IllegalArgumentException) {
            // On its way out already, or not in yet: its listener will say.
        }
    }

    private fun register() {
        val advert = wanted ?: return
        val info = NsdServiceInfo().apply {
            serviceName = advert.service
            serviceType = SERVICE_TYPE
            port = advert.port
            setAttribute("busy", if (advert.busy) "1" else "0")
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) = on { if (wanted != advert) update() }
            override fun onServiceUnregistered(info: NsdServiceInfo) = gone(0)
            override fun onUnregistrationFailed(info: NsdServiceInfo, error: Int) = gone(500)
            override fun onRegistrationFailed(info: NsdServiceInfo, error: Int) = gone(1000)

            private fun gone(wait: Long) {
                val me = this
                on {
                    delay(wait)
                    if (shown?.second !== me) return@on
                    shown = null
                    update()
                }
            }
        }
        shown = advert to listener
        nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    private fun on(what: suspend () -> Unit) {
        scope.launch { what() }
    }

    private fun lock() {
        if (wanted != null || browsing != null) multicast.acquire() else multicast.release()
    }

    // MARK: Looking

    private var browsing: Browse? = null
    /** Where each phone seen was last. */
    private val seen = HashMap<String, List<InetSocketAddress>>()
    /** Android looks up one at a time (before 14). */
    private val resolving = Mutex()

    override fun browse(found: (List<String>) -> Unit, failed: () -> Unit) {
        stopBrowsing()
        browsing = Browse(found, failed).also { it.start() }
        lock()
    }

    override fun stopBrowsing() {
        browsing?.stop()
        browsing = null
        lock()
    }

    private inner class Browse(private val found: (List<String>) -> Unit, private val failed: () -> Unit) : NsdManager.DiscoveryListener {
        /** Each phone there, and whether it's busy (null until that's known). */
        private val there = sortedMapOf<String, Boolean?>()
        private val watches = HashMap<String, NsdManager.ServiceInfoCallback>()
        private var checks: Job? = null

        fun start() {
            nsd.discoverServices(SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, this)
            // Before 14, Android doesn't say when a phone becomes busy: ask.
            if (Build.VERSION.SDK_INT < 34) checks = scope.launch {
                while (true) {
                    delay(8000)
                    for (name in there.keys.toList()) check(name)
                }
            }
        }

        fun stop() {
            checks?.cancel()
            if (Build.VERSION.SDK_INT >= 34) watches.values.forEach(::unwatch)
            watches.clear()
            try {
                nsd.stopServiceDiscovery(this)
            } catch (_: IllegalArgumentException) {
                // It never started.
            }
        }

        private fun current(what: suspend () -> Unit) = on { if (browsing === this) what() }

        private fun tell() = found(there.filterValues { it == false }.keys.toList())

        private fun learn(info: NsdServiceInfo) {
            if (info.serviceName !in there) return
            seen[info.serviceName] = info.places()
            there[info.serviceName] = info.busy
            tell()
        }

        private suspend fun check(name: String) {
            val info = resolve(name) ?: return
            if (browsing === this) learn(info)
        }

        override fun onServiceFound(info: NsdServiceInfo) = current {
            val name = info.serviceName
            if (name in there) return@current
            there[name] = null
            if (Build.VERSION.SDK_INT >= 34) watch(name, info) else check(name)
        }

        override fun onServiceLost(info: NsdServiceInfo) = current {
            there.remove(info.serviceName)
            if (Build.VERSION.SDK_INT >= 34) watches.remove(info.serviceName)?.let(::unwatch)
            tell()
        }

        @RequiresApi(34)
        private fun watch(name: String, info: NsdServiceInfo) {
            val watch = object : NsdManager.ServiceInfoCallback {
                override fun onServiceUpdated(info: NsdServiceInfo) = current { learn(info) }
                override fun onServiceLost() = Unit
                override fun onServiceInfoCallbackRegistrationFailed(error: Int) = current {
                    watches.remove(name)
                    check(name)
                }
                override fun onServiceInfoCallbackUnregistered() = Unit
            }
            watches[name] = watch
            nsd.registerServiceInfoCallback(info, executor, watch)
        }

        @RequiresApi(34)
        private fun unwatch(watch: NsdManager.ServiceInfoCallback) {
            try {
                nsd.unregisterServiceInfoCallback(watch)
            } catch (_: IllegalArgumentException) {
                // It never started.
            }
        }

        override fun onDiscoveryStarted(type: String) = Unit
        override fun onDiscoveryStopped(type: String) = Unit
        override fun onStopDiscoveryFailed(type: String, error: Int) = Unit
        override fun onStartDiscoveryFailed(type: String, error: Int) = current { failed() }
    }

    override suspend fun locate(service: String): List<InetSocketAddress> {
        resolve(service)?.let { seen[service] = it.places() }
        return seen[service].orEmpty()
    }

    @Suppress("DEPRECATION")
    private suspend fun resolve(name: String): NsdServiceInfo? = resolving.withLock {
        withTimeoutOrNull(4000) {
            suspendCancellableCoroutine { answer ->
                val asked = NsdServiceInfo().apply {
                    serviceName = name
                    serviceType = SERVICE_TYPE
                }
                nsd.resolveService(asked, object : NsdManager.ResolveListener {
                    override fun onServiceResolved(info: NsdServiceInfo) {
                        if (answer.isActive) answer.resume(info)
                    }

                    override fun onResolveFailed(info: NsdServiceInfo, error: Int) {
                        if (answer.isActive) answer.resume(null)
                    }
                })
            }
        }
    }

    private val NsdServiceInfo.busy: Boolean get() = attributes["busy"]?.decodeToString() == "1"

    @Suppress("DEPRECATION")
    private fun NsdServiceInfo.places(): List<InetSocketAddress> {
        val hosts: List<InetAddress> = if (Build.VERSION.SDK_INT >= 34) hostAddresses else listOfNotNull(host)
        // The plainest first.
        return hosts.sortedBy { it !is Inet4Address }.map { InetSocketAddress(it, port) }
    }

    private companion object {
        const val SERVICE_TYPE = "_futz-duel._tcp"
    }
}
