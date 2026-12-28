package au.com.sharpblue.futz.core

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.withContext
import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNamingStrategy
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.serializer
import java.io.File
import java.util.concurrent.Executors

/** The Rust engine's two calls (core/src/jni.rs). */
internal object Native {
    init {
        System.loadLibrary("futz_core")
    }

    @JvmStatic external fun open(dataDir: String): Long
    @JvmStatic external fun call(core: Long, method: String, args: String): String?
}

/** An error the Rust engine reported. */
class EngineError(val code: Int?, message: String) : Exception(message)

/** Something that answers engine calls: the real engine, or a fake in tests. */
interface EngineCalling {
    suspend fun <T> call(method: String, args: Map<String, Any?>, type: DeserializationStrategy<T>): T
}

/** Calls `method`, for its answer as a [T]. */
suspend inline fun <reified T> EngineCalling.ask(method: String, vararg args: Pair<String, Any?>): T = call(method, mapOf(*args), serializer<T>())

/** Calls `method`, which has nothing to say but that it worked. */
suspend fun EngineCalling.tell(method: String, vararg args: Pair<String, Any?>) {
    call(method, mapOf(*args), JsonElement.serializer())
}

/**
 * The Rust engine (core/): every call is a method name plus JSON arguments,
 * run off the main thread, one after another, so moves land in the order they
 * were made.
 *
 * Prefer a game's typed service (e.g. `SudokuService`) to calling this directly.
 */
class Engine(
    dataDir: File,
    /** Told, before the call that did it returns, when a result beats your best. */
    private val onRecord: (Record) -> Unit = {},
) : EngineCalling {
    private val queue: CoroutineDispatcher =
        Executors.newSingleThreadExecutor { Thread(it, "futz.engine").apply { isDaemon = true } }.asCoroutineDispatcher()
    private var openError: String? = null
    private val core: Long by lazy {
        try {
            dataDir.mkdirs()
            Native.open(dataDir.path)
        } catch (e: IllegalStateException) {
            openError = e.message ?: "Futz couldn't open its saved games."
            0
        }
    }

    override suspend fun <T> call(method: String, args: Map<String, Any?>, type: DeserializationStrategy<T>): T {
        val (value, record) = withContext(queue) { answer(method, args, type) }
        record?.let(onRecord)
        return value
    }

    private fun <T> answer(method: String, args: Map<String, Any?>, type: DeserializationStrategy<T>): Pair<T, Record?> {
        if (core == 0L) throw EngineError(null, openError ?: "engine not open")
        val answer = Native.call(core, method, JsonObject(args.mapValues { json(it.value) }).toString())
            ?: throw EngineError(null, "no reply from the engine")
        return read(method, answer, type) to record(answer)
    }

    companion object {
        /** The engine's names are in snake case. */
        @OptIn(ExperimentalSerializationApi::class)
        val json = Json {
            ignoreUnknownKeys = true
            explicitNulls = false
            namingStrategy = JsonNamingStrategy.SnakeCase
        }

        /** What's in `{"ok": …}`, or throws the `{"error": …}`. */
        fun <T> read(method: String, answer: String, type: DeserializationStrategy<T>): T {
            val envelope = json.parseToJsonElement(answer).jsonObject
            envelope["error"]?.jsonObject?.let {
                throw EngineError(it["code"]?.jsonPrimitive?.intOrNull, it["message"]?.jsonPrimitive?.contentOrNull ?: "Something went wrong")
            }
            try {
                return json.decodeFromJsonElement(type, envelope["ok"] ?: JsonNull)
            } catch (e: IllegalArgumentException) {
                throw EngineError(null, "Couldn't read the engine's answer to $method: ${e.message}")
            }
        }

        /** The best that call beat, if it did. */
        fun record(answer: String): Record? =
            // Hardly any do, so it's not worth reading them all again to see.
            if ("\"record\"" !in answer) null
            else json.parseToJsonElement(answer).jsonObject["record"]?.let { json.decodeFromJsonElement(Record.serializer(), it) }

        private fun json(value: Any?): JsonElement = when (value) {
            null -> JsonNull
            is Boolean -> JsonPrimitive(value)
            is ULong -> json.parseToJsonElement(value.toString())
            is Number -> JsonPrimitive(value)
            else -> JsonPrimitive(value.toString())
        }
    }
}
