package dev.rizurinn.hiyori.data

import java.io.InputStream
import java.io.InputStreamReader
import java.nio.CharBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.Charset
import java.nio.charset.CodingErrorAction

/**
 * Reads a text document in fixed-size chunks with a hard character budget.
 *
 * Japanese subtitle tracks are frequently distributed as Shift_JIS/CP932, so a
 * strict UTF-8 pass runs first and CP932 is retried only when the bytes are not
 * valid UTF-8. The stream is reopened for the retry and the budget is enforced
 * while reading, so an oversized pick fails with a readable message instead of
 * an out-of-memory crash.
 */
object BoundedTextReader {
    private const val CHUNK = 8_192

    private val cp932: Charset? = runCatching { Charset.forName("windows-31j") }
        .recoverCatching { Charset.forName("Shift_JIS") }
        .getOrNull()

    fun read(open: () -> InputStream?, maxChars: Int, label: String): String {
        var utf8Failure: CharacterCodingException? = null
        try {
            return decode(open(), Charsets.UTF_8, maxChars, label)
        } catch (error: CharacterCodingException) {
            utf8Failure = error
        }
        val fallback = cp932 ?: throw utf8Failure
        return try {
            decode(open(), fallback, maxChars, label)
        } catch (error: CharacterCodingException) {
            throw IllegalArgumentException(
                "$label bukan teks UTF-8 maupun Shift_JIS yang valid.",
                utf8Failure,
            )
        }
    }

    private fun decode(
        stream: InputStream?,
        charset: Charset,
        maxChars: Int,
        label: String,
    ): String {
        val input = stream ?: error("$label kosong atau tidak dapat dibaca.")
        val decoder = charset.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)
        val builder = StringBuilder()
        val buffer = CharBuffer.allocate(CHUNK)
        input.use { raw ->
            InputStreamReader(raw, decoder).use { reader ->
                while (true) {
                    buffer.clear()
                    val read = reader.read(buffer)
                    if (read < 0) break
                    if (read == 0) continue
                    builder.append(buffer.array(), 0, read)
                    require(builder.length <= maxChars) {
                        "$label terlalu besar untuk versi alpha."
                    }
                }
            }
        }
        require(builder.isNotEmpty()) { "$label kosong atau tidak dapat dibaca." }
        return builder.toString()
    }
}
