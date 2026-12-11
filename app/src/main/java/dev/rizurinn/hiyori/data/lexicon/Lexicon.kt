package dev.rizurinn.hiyori.data.lexicon

import dev.rizurinn.hiyori.data.PartOfSpeech
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteOrder
import java.nio.MappedByteBuffer
import java.nio.channels.FileChannel

/** One lexicon term: the surface form the segmenter can emit. */
class LexiconTerm(
    val expression: String,
    val reading: String,
    val partOfSpeech: PartOfSpeech,
    val pitchAccent: List<Int>,
    val dictionaryTermId: Int,
)

/**
 * Read-only word lexicon used by the segmenter.
 *
 * The production implementation is [MappedLexicon]; tests use [InMemoryLexicon].
 */
interface Lexicon {
    val termCount: Int

    fun term(index: Int): LexiconTerm?

    /** True when [key] is a dictionary surface form. */
    fun hasKey(key: String): Boolean

    /** Term indexes stored under the exact [key]. */
    fun lookup(key: String): IntArray

    /**
     * Longest dictionary key starting at [start], capped at [maxChars] characters.
     * Returns the exclusive end offset, or -1 when no key starts there.
     */
    fun longestMatch(text: CharSequence, start: Int, maxChars: Int): Int

    fun close() {}
}

/**
 * Memory-mapped lexicon file (`HYLX` v1).
 *
 * Layout (little-endian), built offline by `tools/build_dictionary_assets.py`:
 * ```
 * header   64 bytes: magic, version, nodeCount, edgeCount, valueCount, maxKeyChars,
 *                   edgeLabelOffset, edgeChildOffset, nodeStartOffset,
 *                   nodeValueStartOffset, valuesOffset
 * edges    edgeLabel: i32[edgeCount] sorted children per node,
 *          edgeChild: i32[edgeCount]
 * nodes    nodeStart: i32[nodeCount + 1] (edge range)
 *          nodeValueStart: i32[nodeCount + 1] (range of term indexes)
 * values   i32[valueCount] term indexes
 * terms    termId: i32[termCount], termOffset: i32[termCount + 1], blob
 * ```
 * Nothing is ever read into the heap as a whole: `trie` and `terms` are
 * [MappedByteBuffer]s, so Android pages in only the blocks a lookup touches.
 */
class MappedLexicon private constructor(
    private val file: RandomAccessFile,
    private val buffer: MappedByteBuffer,
    private val nodeCount: Int,
    private val edgeCount: Int,
    private val valueCount: Int,
    private val maxKeyChars: Int,
    private val edgeLabelOffset: Int,
    private val edgeChildOffset: Int,
    private val nodeStartOffset: Int,
    private val nodeValueStartOffset: Int,
    private val valuesOffset: Int,
    private val termIdOffset: Int,
    private val termOffsetOffset: Int,
    private val termBlobOffset: Int,
    override val termCount: Int,
) : Lexicon {

    private val termCache = object : LinkedHashMap<Int, LexiconTerm>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Int, LexiconTerm>?) = size > 256
    }

    override fun term(index: Int): LexiconTerm? {
        if (index < 0 || index >= termCount) return null
        synchronized(termCache) { termCache[index]?.let { return it } }
        val parsed = readTerm(index)
        synchronized(termCache) { termCache[index] = parsed }
        return parsed
    }

    private fun readTerm(index: Int): LexiconTerm {
        val start = buffer.getInt(termOffsetOffset + index * 4)
        val end = buffer.getInt(termOffsetOffset + (index + 1) * 4)
        var cursor = termBlobOffset + start
        val posByte = buffer.get(cursor).toInt() and 0xFF
        cursor += 1
        val pitchLength = buffer.get(cursor).toInt() and 0xFF
        cursor += 1
        val expressionLength = buffer.getShort(cursor).toInt() and 0xFFFF
        cursor += 2
        val readingLength = end - (cursor - termBlobOffset) - expressionLength - pitchLength
        val expression = readUtf8(cursor, expressionLength)
        cursor += expressionLength
        val reading = readUtf8(cursor, readingLength)
        cursor += readingLength
        val pitch = if (pitchLength == 0) emptyList() else readUtf8(cursor, pitchLength)
            .split(',')
            .mapNotNull { it.toIntOrNull() }
        return LexiconTerm(
            expression = expression,
            reading = reading,
            partOfSpeech = POS_BY_ORDINAL.getOrElse(posByte) { PartOfSpeech.OTHER },
            pitchAccent = pitch,
            dictionaryTermId = buffer.getInt(termIdOffset + index * 4),
        )
    }

    private fun readUtf8(offset: Int, byteLength: Int): String {
        if (byteLength <= 0) return ""
        val bytes = ByteArray(byteLength)
        for (i in 0 until byteLength) bytes[i] = buffer.get(offset + i)
        return String(bytes, Charsets.UTF_8)
    }

    private fun childRange(node: Int): IntRange {
        val start = buffer.getInt(nodeStartOffset + node * 4)
        val end = buffer.getInt(nodeStartOffset + (node + 1) * 4)
        return start until end
    }

    /** Binary search over the node's sorted children; -1 when the char has no edge. */
    private fun child(node: Int, char: Char): Int {
        var low = childRange(node).first
        var high = childRange(node).last
        val target = char.code
        while (low <= high) {
            val mid = (low + high) ushr 1
            val label = buffer.getInt(edgeLabelOffset + mid * 4)
            when {
                label < target -> low = mid + 1
                label > target -> high = mid - 1
                else -> return buffer.getInt(edgeChildOffset + mid * 4)
            }
        }
        return -1
    }

    private fun valueRange(node: Int): IntRange {
        val start = buffer.getInt(nodeValueStartOffset + node * 4)
        val end = buffer.getInt(nodeValueStartOffset + (node + 1) * 4)
        return start until end
    }

    override fun lookup(key: String): IntArray {
        var node = 0
        for (char in key) {
            node = child(node, char)
            if (node < 0) return IntArray(0)
        }
        val range = valueRange(node)
        if (range.isEmpty()) return IntArray(0)
        val result = IntArray(range.count())
        for ((position, index) in range.withIndex()) {
            result[position] = buffer.getInt(valuesOffset + index * 4)
        }
        return result
    }

    override fun hasKey(key: String): Boolean {
        var node = 0
        for (char in key) {
            node = child(node, char)
            if (node < 0) return false
        }
        return valueRange(node).count() > 0
    }

    override fun longestMatch(text: CharSequence, start: Int, maxChars: Int): Int {
        var node = 0
        var cursor = start
        var best = -1
        val limit = minOf(text.length, start + maxChars)
        while (cursor < limit) {
            node = child(node, text[cursor])
            if (node < 0) break
            cursor++
            if (valueRange(node).count() > 0) best = cursor
        }
        return best
    }

    override fun close() {
        runCatching { buffer.clear() }
        runCatching { file.close() }
    }

    companion object {
        private const val MAGIC = 0x48594C58 // "HYLX"

        private val POS_BY_ORDINAL = PartOfSpeech.entries.toTypedArray()

        /** Maps a lexicon file read-only; [File] must exist and be complete. */
        fun open(file: File): MappedLexicon {
            val raf = RandomAccessFile(file, "r")
            return try {
                val buffer = raf.channel.map(FileChannel.MapMode.READ_ONLY, 0, raf.length())
                buffer.order(ByteOrder.LITTLE_ENDIAN)
                require(buffer.getInt(0) == MAGIC) { "Not a Hiyori lexicon: ${file.name}" }
                val version = buffer.getInt(4)
                require(version == 1) { "Unsupported lexicon version $version" }
                val nodeCount = buffer.getInt(8)
                val edgeCount = buffer.getInt(12)
                val valueCount = buffer.getInt(16)
                val maxKeyChars = buffer.getInt(20)
                val edgeLabelOffset = buffer.getLong(24).toInt()
                val edgeChildOffset = buffer.getLong(32).toInt()
                val nodeStartOffset = buffer.getLong(40).toInt()
                val nodeValueStartOffset = buffer.getLong(48).toInt()
                val valuesOffset = buffer.getLong(56).toInt()
                val termCount = buffer.getInt(64)
                val termIdOffset = buffer.getLong(72).toInt()
                val termOffsetOffset = buffer.getLong(80).toInt()
                val termBlobOffset = buffer.getLong(88).toInt()
                MappedLexicon(
                    file = raf,
                    buffer = buffer,
                    nodeCount = nodeCount,
                    edgeCount = edgeCount,
                    valueCount = valueCount,
                    maxKeyChars = maxKeyChars,
                    edgeLabelOffset = edgeLabelOffset,
                    edgeChildOffset = edgeChildOffset,
                    nodeStartOffset = nodeStartOffset,
                    nodeValueStartOffset = nodeValueStartOffset,
                    valuesOffset = valuesOffset,
                    termIdOffset = termIdOffset,
                    termOffsetOffset = termOffsetOffset,
                    termBlobOffset = termBlobOffset,
                    termCount = termCount,
                )
            } catch (error: Throwable) {
                runCatching { raf.close() }
                throw error
            }
        }

        /** Characters a single dictionary key may span; used by the segmenter default. */
        fun maxKeyChars(file: File): Int = RandomAccessFile(file, "r").use { raf ->
            val header = ByteArray(24)
            raf.readFully(header)
            val buffer = java.nio.ByteBuffer.wrap(header).order(ByteOrder.LITTLE_ENDIAN)
            buffer.getInt(20)
        }
    }
}

/** Test/fallback lexicon: plain map, same contract as [MappedLexicon]. */
class InMemoryLexicon(private val terms: List<LexiconTerm>) : Lexicon {
    private val byKey: Map<String, IntArray> = buildMap {
        val grouped = LinkedHashMap<String, MutableList<Int>>()
        terms.forEachIndexed { index, term ->
            grouped.getOrPut(term.expression) { mutableListOf() } += index
        }
        grouped.forEach { (key, value) -> put(key, value.toIntArray()) }
    }

    override val termCount: Int get() = terms.size

    override fun term(index: Int): LexiconTerm? = terms.getOrNull(index)

    override fun hasKey(key: String): Boolean = byKey.containsKey(key)

    override fun lookup(key: String): IntArray = byKey[key] ?: IntArray(0)

    override fun longestMatch(text: CharSequence, start: Int, maxChars: Int): Int {
        var best = -1
        val limit = minOf(text.length, start + maxChars)
        for (end in start + 1..limit) {
            if (byKey.containsKey(text.subSequence(start, end).toString())) best = end
        }
        return best
    }
}
