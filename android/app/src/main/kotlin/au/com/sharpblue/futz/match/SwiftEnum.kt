package au.com.sharpblue.futz.match

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonObject
import kotlin.reflect.KClass

/** How the two phones write what they say: as the iOS app's `JSONEncoder` does. */
val matchJson = Json {
    ignoreUnknownKeys = true
    explicitNulls = false
    encodeDefaults = true
}

/**
 * Writes one of several kinds of thing as Swift does an enum:
 * `{"kind":{…what it holds…}}`, with a value Swift gives no name called `_0`.
 */
abstract class SwiftEnum<T : Any>(name: String, cases: () -> List<Case<out T>>) : KSerializer<T> {
    class Case<T : Any>(val name: String, val type: KClass<T>, val serializer: KSerializer<T>)

    private val cases by lazy(cases)
    override val descriptor: SerialDescriptor = buildClassSerialDescriptor(name)

    override fun serialize(encoder: Encoder, value: T) {
        encoder as JsonEncoder
        @Suppress("UNCHECKED_CAST") val case = cases.first { it.type.isInstance(value) } as Case<T>
        encoder.encodeJsonElement(JsonObject(mapOf(case.name to encoder.json.encodeToJsonElement(case.serializer, value))))
    }

    override fun deserialize(decoder: Decoder): T {
        decoder as JsonDecoder
        val (name, body) = (decoder.decodeJsonElement() as? JsonObject)?.entries?.singleOrNull() ?: throw SerializationException("Not one of ${descriptor.serialName}'s kinds")
        val case = cases.firstOrNull { it.name == name } ?: throw SerializationException("${descriptor.serialName} has no $name")
        return decoder.json.decodeFromJsonElement(case.serializer, body)
    }
}
