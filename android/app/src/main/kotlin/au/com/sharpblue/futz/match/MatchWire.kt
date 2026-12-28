package au.com.sharpblue.futz.match

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.bouncycastle.tls.BasicTlsPSKIdentity
import org.bouncycastle.tls.CipherSuite
import org.bouncycastle.tls.PSKTlsClient
import org.bouncycastle.tls.PSKTlsServer
import org.bouncycastle.tls.ProtocolVersion
import org.bouncycastle.tls.TlsClientProtocol
import org.bouncycastle.tls.TlsPSKIdentityManager
import org.bouncycastle.tls.TlsProtocol
import org.bouncycastle.tls.TlsServerProtocol
import org.bouncycastle.tls.crypto.TlsCrypto
import org.bouncycastle.tls.crypto.impl.bc.BcTlsCrypto
import java.io.DataInputStream
import java.io.FilterInputStream
import java.io.FilterOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import kotlin.concurrent.thread

/**
 * A connection to another phone: each frame is JSON after its length (four
 * bytes, big-endian), over TLS. It's read and written on threads of its own;
 * its callbacks come on `scope`.
 */
class MatchWire private constructor(private val scope: CoroutineScope, private val open: (MatchWire) -> Link?) {
    private class Link(val socket: Socket, val tls: TlsProtocol)

    var onReady: (() -> Unit)? = null
    var onFrame: ((MatchFrame) -> Unit)? = null
    /** The other phone closed it, or it failed. Not called after [close]. */
    var onClose: (() -> Unit)? = null

    /** For trying things out: nothing gets through, and neither phone's told. */
    @Volatile var severed = false
    @Volatile private var closed = false
    @Volatile private var link: Link? = null
    /** Being connected: closed to give up on it. */
    @Volatile private var pending: Socket? = null
    private val writer: ExecutorService = Executors.newSingleThreadExecutor { Thread(it, "futz.match.write").apply { isDaemon = true } }

    fun start() {
        thread(name = "futz.match.read", isDaemon = true) {
            try {
                val opened = open(this)
                if (opened != null) {
                    link = opened
                    tell { onReady?.invoke() }
                    read(opened)
                }
            } catch (_: IOException) {
            } catch (_: RuntimeException) {
                // Nonsense from the other end.
            }
            tell { onClose?.invoke() }
        }
    }

    private fun tell(what: () -> Unit) {
        scope.launch { if (!closed) what() }
    }

    private fun read(link: Link) {
        val input = DataInputStream(link.tls.inputStream)
        while (!closed) {
            val length = input.readInt()
            if (length !in 1..LONGEST_FRAME) return
            val body = ByteArray(length).also(input::readFully)
            if (severed) return
            // One this version doesn't know is passed over.
            val frame = try {
                matchJson.decodeFromString(MatchFrame.serializer(), body.decodeToString())
            } catch (_: IllegalArgumentException) {
                continue
            }
            tell { onFrame?.invoke(frame) }
        }
    }

    fun send(frame: MatchFrame) {
        if (!severed && !closed) write(frame)
    }

    private fun write(frame: MatchFrame) = later {
        val body = matchJson.encodeToString(MatchFrame.serializer(), frame).encodeToByteArray()
        // In one go: the socket doesn't wait to fill a packet.
        link?.tls?.outputStream?.write(ByteBuffer.allocate(4 + body.size).putInt(body.size).put(body).array())
    }

    private fun later(what: () -> Unit) {
        try {
            writer.execute {
                try {
                    what()
                } catch (_: IOException) {
                    // The reader finds out too.
                }
            }
        } catch (_: RejectedExecutionException) {
        }
    }

    /** Closes it, once anything sent has gone. */
    fun close(after: MatchFrame? = null) {
        if (closed) return
        closed = true
        val link = link
        if (link == null) {
            pending?.let { socket -> later { socket.close() } }
        } else {
            if (after != null && !severed) write(after)
            later {
                try {
                    if (!severed) {
                        link.tls.close()
                        link.socket.shutdownOutput()
                        // Closed with something still to read, it'd be cut off,
                        // and what was sent last might never be read.
                        link.socket.soTimeout = 1000
                        val rest = ByteArray(4096)
                        val until = System.nanoTime() + 2_000_000_000
                        while (System.nanoTime() < until && link.socket.getInputStream().read(rest) >= 0) { }
                    }
                } finally {
                    link.socket.close()
                }
            }
        }
        writer.shutdown()
    }

    companion object {
        private const val LONGEST_FRAME = 1 shl 20
        private const val CONNECT_TIMEOUT = 4000
        private const val HANDSHAKE_TIMEOUT = 15_000

        // The key's in the app, so it keeps moves and names from casual
        // listeners, not from someone who's taken Futz apart.
        private val key = MessageDigest.getInstance("SHA-256").digest("Futz: Head to Head".encodeToByteArray())
        private val identity = "futz".encodeToByteArray()
        private val crypto: TlsCrypto by lazy { BcTlsCrypto(SecureRandom()) }
        private val suites = intArrayOf(CipherSuite.TLS_PSK_WITH_AES_128_GCM_SHA256)

        /**
         * One to another phone, at whichever of its addresses answers. It keeps
         * trying until it's closed: a phone that's just come back into range
         * can take a moment.
         */
        fun to(scope: CoroutineScope, addresses: () -> List<InetSocketAddress>) = MatchWire(scope) { wire ->
            wire.socket(addresses)?.let { socket ->
                wire.shake(socket) { input, output -> TlsClientProtocol(input, output).apply { connect(Client()) } }
            }
        }

        /** One another phone's opened. */
        fun from(socket: Socket, scope: CoroutineScope) = MatchWire(scope) { wire ->
            wire.shake(socket) { input, output -> TlsServerProtocol(input, output).apply { accept(Server()) } }
        }.also { it.pending = socket }

        private fun MatchWire.socket(addresses: () -> List<InetSocketAddress>): Socket? {
            while (!closed) {
                for (address in addresses()) {
                    if (closed) return null
                    val socket = Socket()
                    pending = socket
                    try {
                        socket.connect(address, CONNECT_TIMEOUT)
                        return socket
                    } catch (_: IOException) {
                        socket.close()
                    }
                }
                Thread.sleep(500)
            }
            return null
        }

        private fun MatchWire.shake(socket: Socket, with: (InputStream, OutputStream) -> TlsProtocol): Link {
            try {
                socket.tcpNoDelay = true
                socket.soTimeout = HANDSHAKE_TIMEOUT
                val tls = with(Unclosed(socket.getInputStream()), UnclosedOutput(socket.getOutputStream()))
                socket.soTimeout = 0
                if (closed) throw IOException("closed")
                return Link(socket, tls)
            } catch (e: Exception) {
                socket.close()
                throw e
            }
        }
    }

    /** The socket's streams, which TLS doesn't get to close: [close] does, in its own time. */
    private class Unclosed(stream: InputStream) : FilterInputStream(stream) {
        override fun close() = Unit
    }

    private class UnclosedOutput(stream: OutputStream) : FilterOutputStream(stream) {
        override fun write(b: ByteArray, off: Int, len: Int) = out.write(b, off, len)
        override fun close() = flush()
    }

    private class Client : PSKTlsClient(crypto, BasicTlsPSKIdentity(identity, key)) {
        override fun getSupportedVersions(): Array<ProtocolVersion> = ProtocolVersion.TLSv12.only()
        override fun getSupportedCipherSuites() = suites
    }

    private class Server : PSKTlsServer(crypto, object : TlsPSKIdentityManager {
        override fun getHint(): ByteArray? = null
        override fun getPSK(who: ByteArray): ByteArray? = key.takeIf { who.contentEquals(identity) }?.copyOf()
    }) {
        override fun getSupportedVersions(): Array<ProtocolVersion> = ProtocolVersion.TLSv12.only()
        override fun getSupportedCipherSuites() = suites
        /** iOS asks for one, then hangs up if it's answered: with a shared key there's no certificate for it to be about. */
        override fun allowCertificateStatus() = false
    }
}
