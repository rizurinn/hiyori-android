package dev.rizurinn.hiyori.data.dictionary

import dev.rizurinn.hiyori.data.PartOfSpeech
import dev.rizurinn.hiyori.data.wireName

/** One importable dictionary row, independent of SQLite. */
data class DictionaryTermRow(
    val expression: String,
    val reading: String,
    /** Shared wire vocabulary (`noun`, `verb`, `i-adj`, `other`). */
    val partOfSpeech: String,
    val pitchJson: String?,
    val glossaryJson: String,
    val frequencyRank: Int,
)

/** Where imported terms go; the SQLite DAO and the tests' recording sink implement it. */
interface DictionaryTermSink {
    fun insertBatch(dictionaryId: Long, rows: List<DictionaryTermRow>): Int

    fun applyMeta(dictionaryId: Long, expression: String, pitchJson: String?, frequencyRank: Int?): Int
}

data class ImportSummary(
    val termsImported: Int,
    val metaApplied: Int,
    val skippedLines: Int,
    val batches: Int,
)

/**
 * Streaming Yomichan dictionary importer.
 *
 * Published banks (`term_bank_*.json`) are one JSON array of rows on a single line, a few MB
 * each; hand-made ones may hold one row per line. Both are read one bank at a time and flushed
 * in transactions of [batchSize]. Nothing is unzipped to disk.
 *
 * Row shapes (Yomichan schema):
 * ```
 * term_bank     ["食べる","たべる","v1",["to eat"],1,"",123]
 * term_meta_bank ["食べる","pitch",{"reading":"たべる","pitches":[1]}]
 * term_meta_bank ["食べる","freq",1234]
 * ```
 */
class YomichanImporter(
    private val sink: DictionaryTermSink,
    private val batchSize: Int = 500,
) {

    fun import(
        files: List<BankFile>,
        dictionaryId: Long,
        onProgress: (ImportProgress) -> Unit = {},
    ): ImportSummary {
        var terms = 0
        var metaApplied = 0
        var skipped = 0
        var batches = 0
        var processed = 0

        val pending = ArrayList<DictionaryTermRow>(batchSize)
        var filesDone = 0
        fun report() = onProgress(ImportProgress(processed, terms, metaApplied, filesDone.toFloat() / files.size))

        fun flush() {
            if (pending.isEmpty()) return
            terms += sink.insertBatch(dictionaryId, pending)
            batches++
            pending.clear()
        }

        for (file in files.filter { it.kind == BankKind.TERM }) {
            file.readLines { line ->
                for (row in rowsOf(line)) {
                    processed++
                    val parsed = row?.let(::parseTerm)
                    if (parsed == null) {
                        skipped++
                    } else {
                        pending += parsed
                        if (pending.size >= batchSize) flush()
                    }
                }
            }
            filesDone++
            report()
        }
        flush()

        for (file in files.filter { it.kind == BankKind.META }) {
            file.readLines { line ->
                for (row in rowsOf(line)) {
                    processed++
                    val applied = row?.let(::parseMeta)?.let { (expression, pitch, frequency) ->
                        sink.applyMeta(dictionaryId, expression, pitch, frequency)
                    } ?: 0
                    if (applied == 0) skipped++ else metaApplied += applied
                }
            }
            filesDone++
            report()
        }

        onProgress(ImportProgress(processed, terms, metaApplied, 1f))
        return ImportSummary(termsImported = terms, metaApplied = metaApplied, skippedLines = skipped, batches = batches)
    }

    /** Rows on one line: a whole bank, a single row, or one null for text that is neither. */
    private fun rowsOf(raw: String): List<List<Any?>?> {
        val parsed = MiniJson.arrayOrNull(sanitize(raw)) ?: return listOf(null)
        return if (parsed.firstOrNull() is List<*>) parsed.map { it as? List<Any?> } else listOf(parsed)
    }

    private fun parseTerm(fields: List<Any?>): DictionaryTermRow? {
        if (fields.size < 2) return null
        val expression = fields.getOrNull(0) as? String ?: return null
        val reading = fields.getOrNull(1) as? String ?: return null
        if (expression.isEmpty()) return null

        val score = (fields.getOrNull(4) as? Double)?.toInt()
        val glossary = fields.getOrNull(5)
        val definitions = asStringList(glossary)
        if (definitions.isEmpty()) return null
        // "v1 vt" and ["v1","vt"] both occur. "forms" rows list spellings, not meanings.
        val tags = (asStringList(fields.getOrNull(2)) + asStringList(fields.getOrNull(3)))
            .flatMap { it.split(' ') }.distinct()
        if ("forms" in tags) return null

        val glossaryJson = buildString {
            append("{\"senses\":[{\"pos\":[")
            append(tags.joinToString(",") { "\"" + escape(it) + "\"" })
            append("],\"gloss\":[")
            append(definitions.joinToString(",") { "\"" + escape(it) + "\"" })
            append("]}]}")
        }
        val pos = tags.firstNotNullOfOrNull { tag ->
            PartOfSpeech.fromJmdictTag(tag).takeIf { it != PartOfSpeech.OTHER }
        } ?: PartOfSpeech.OTHER

        return DictionaryTermRow(
            expression = expression,
            reading = reading,
            partOfSpeech = pos.wireName(),
            pitchJson = null,
            glossaryJson = glossaryJson,
            // Yomichan scores grow with importance, ranks shrink with it.
            frequencyRank = when {
                score == null -> 999_999
                score > 0 -> 100
                else -> 999_999 - score
            },
        )
    }

    private fun parseMeta(fields: List<Any?>): Triple<String, String?, Int?>? {
        val expression = fields.getOrNull(0) as? String ?: return null
        val mode = fields.getOrNull(1) as? String ?: return null
        val payload = fields.getOrNull(2)
        return when (mode) {
            "pitch" -> Triple(expression, pitchJsonOf(payload), null)
            "freq" -> Triple(expression, null, frequencyOf(payload))
            else -> null
        }
    }

    private fun pitchJsonOf(payload: Any?): String? {
        val positions = when (payload) {
            is Double -> listOf(payload.toInt())
            is List<*> -> payload.mapNotNull { element ->
                when (element) {
                    is Double -> element.toInt()
                    is Map<*, *> -> (element["position"] as? Double)?.toInt()
                    else -> null
                }
            }
            is Map<*, *> -> (payload["pitches"] as? List<*>)?.mapNotNull { (it as? Double)?.toInt() }
                ?: emptyList()
            else -> emptyList()
        }
        if (positions.isEmpty()) return null
        return positions.distinct().joinToString(",", prefix = "[", postfix = "]")
    }

    private fun frequencyOf(payload: Any?): Int? = when (payload) {
        is Double -> payload.toInt()
        else -> null
    }

    private fun asStringList(value: Any?): List<String> = when (value) {
        is String -> if (value.isBlank()) emptyList() else
            value.split('\n').map { it.trim() }.filter { it.isNotEmpty() }
        is List<*> -> value.mapNotNull { it as? String }.filter { it.isNotBlank() }
        else -> emptyList()
    }

    private fun escape(text: String): String = text
        .replace("\\", "\\\\")
        .replace("\"", "\\\"")
        .replace("\n", "\\n")

    /** Yomichan banks are comma separated arrays terminated by a trailing comma. */
    private fun sanitize(raw: String): String = raw.trim().removeSuffix(",").trim()
}

enum class BankKind { TERM, META }

/** A bank entry exposed as lines so the importer stays independent of ZIP and IO. */
class BankFile(val name: String, val kind: BankKind, private val read: ((String) -> Unit) -> Unit) {
    fun readLines(consumer: (String) -> Unit) = read(consumer)

    companion object {
        fun ofLines(name: String, kind: BankKind, lines: List<String>) =
            BankFile(name, kind) { consumer -> lines.forEach(consumer) }

        /** Streams a ZIP entry line by line; the caller owns the reader. */
        fun ofReader(name: String, kind: BankKind, reader: ((String) -> Unit) -> Unit) =
            BankFile(name, kind, reader)

        fun kindOf(entryName: String): BankKind? = when {
            entryName.substringAfterLast('/').startsWith("term_meta_bank_") -> BankKind.META
            entryName.substringAfterLast('/').startsWith("term_bank_") -> BankKind.TERM
            else -> null
        }

        /** True when the archive holds at least one Yomichan term bank. */
        fun isYomichanArchive(entryNames: List<String>): Boolean =
            entryNames.any { kindOf(it) == BankKind.TERM }
    }
}

data class ImportProgress(
    val linesProcessed: Int,
    val termsImported: Int,
    val metaApplied: Int,
    val fraction: Float,
)
