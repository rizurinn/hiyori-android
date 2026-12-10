package dev.rizurinn.hiyori.data

import org.json.JSONArray
import org.json.JSONObject
import java.io.Reader

/** Import/export codec for Hiyori's portable card format. */
object CardExport {
    data class ParseResult(
        val cards: List<MiningCard>,
        val skipped: Int,
    )

    fun toJson(cards: List<MiningCard>): String {
        val root = JSONObject()
            .put("format", "hiyori-cards")
            .put("version", 1)
            .put("cards", JSONArray().also { array -> cards.forEach { array.put(it.toJson()) } })
        return root.toString(2)
    }

    fun fromJson(reader: Reader): List<MiningCard> = fromJson(reader.readText())

    fun fromJson(text: String): List<MiningCard> = parseJson(text).cards

    fun parseJson(text: String): ParseResult {
        val trimmed = text.removePrefix("\uFEFF").trim()
        if (trimmed.isEmpty()) return ParseResult(emptyList(), 0)
        val array = if (trimmed.startsWith("[")) {
            JSONArray(trimmed)
        } else {
            val root = JSONObject(trimmed)
            root.optJSONArray("cards") ?: error("JSON tidak memiliki array cards.")
        }
        val cards = mutableListOf<MiningCard>()
        var skipped = 0
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index)
            val card = item?.toCardOrNull()
            if (card == null) skipped++ else cards += card
        }
        return ParseResult(cards, skipped)
    }

    fun toCsv(cards: List<MiningCard>): String = buildString {
        appendLine(CSV_HEADER.joinToString(","))
        cards.forEach { card ->
            appendLine(
                listOf(
                    card.expression,
                    card.reading,
                    card.meaning,
                    card.sentence,
                    card.language.name,
                    card.sourceTitle,
                    card.timestampMs.toString(),
                ).joinToString(",", transform = ::csvEscape),
            )
        }
    }

    fun fromCsv(reader: Reader): List<MiningCard> = fromCsv(reader.readText())

    fun fromCsv(text: String): List<MiningCard> = parseCsv(text).cards

    fun parseCsv(text: String): ParseResult {
        val rows = parseCsvRows(text.removePrefix("\uFEFF")).filter { row -> row.any { it.isNotBlank() } }
        if (rows.isEmpty()) return ParseResult(emptyList(), 0)
        val first = rows.first().map { it.trim() }
        val hasHeader = first.map { it.lowercase() }.containsAll(listOf("expression", "sentence", "language"))
        val header = if (hasHeader) first else CSV_HEADER
        val dataRows = if (hasHeader) rows.drop(1) else rows
        val indexes = header.mapIndexed { index, name -> name.lowercase() to index }.toMap()
        var skipped = 0
        val cards = dataRows.mapNotNull { row ->
            fun value(name: String): String = indexes[name.lowercase()]?.let { row.getOrNull(it) }.orEmpty()
            val expression = value("expression").trim()
            if (expression.isEmpty()) {
                skipped++
                return@mapNotNull null
            }
            MiningCard(
                expression = expression,
                reading = value("reading"),
                meaning = value("meaning"),
                sentence = value("sentence"),
                language = parseLanguage(value("language")),
                sourceTitle = value("sourceTitle").ifBlank { value("source_title") },
                timestampMs = value("timestampMs").ifBlank { value("timestamp_ms") }.toLongOrNull() ?: 0L,
            )
        }
        return ParseResult(cards, skipped)
    }

    /** Incoming cards win so re-importing an edited card updates its stored content. */
    fun merge(existing: List<MiningCard>, incoming: List<MiningCard>): List<MiningCard> {
        val seen = HashSet<String>()
        return (incoming + existing).filter { card -> seen.add(card.dedupeKey()) }
    }

    fun countNewCards(existing: List<MiningCard>, incoming: List<MiningCard>): Int =
        merge(existing, incoming).size - existing.distinctBy { it.dedupeKey() }.size

    private fun MiningCard.toJson(): JSONObject = JSONObject()
        .put("expression", expression)
        .put("reading", reading)
        .put("meaning", meaning)
        .put("sentence", sentence)
        .put("language", language.name)
        .put("sourceTitle", sourceTitle)
        .put("timestampMs", timestampMs)

    private fun JSONObject.toCardOrNull(): MiningCard? {
        val expression = optString("expression").trim()
        if (expression.isEmpty()) return null
        return MiningCard(
            expression = expression,
            reading = optString("reading"),
            meaning = optString("meaning"),
            sentence = optString("sentence"),
            language = parseLanguage(optString("language")),
            sourceTitle = optString("sourceTitle", optString("source_title")),
            timestampMs = optLong("timestampMs", optLong("timestamp_ms", 0L)),
        )
    }

    private fun parseLanguage(value: String): StudyLanguage = runCatching {
        StudyLanguage.valueOf(value.trim().uppercase())
    }.getOrDefault(StudyLanguage.JAPANESE)

    private fun MiningCard.dedupeKey(): String = listOf(expression, sentence, language.name, timestampMs.toString())
        .joinToString("\u001F") { it.trim().lowercase() }

    private fun csvEscape(value: String): String {
        val needsQuotes = value.any { it == ',' || it == '"' || it == '\n' || it == '\r' }
        val escaped = value.replace("\"", "\"\"")
        return if (needsQuotes) "\"$escaped\"" else escaped
    }

    private fun parseCsvRows(text: String): List<List<String>> {
        val rows = mutableListOf<List<String>>()
        val row = mutableListOf<String>()
        val field = StringBuilder()
        var inQuotes = false
        var index = 0
        while (index < text.length) {
            val char = text[index]
            when {
                inQuotes && char == '"' && index + 1 < text.length && text[index + 1] == '"' -> {
                    field.append('"')
                    index++
                }
                char == '"' -> inQuotes = !inQuotes
                !inQuotes && char == ',' -> {
                    row.add(field.toString())
                    field.clear()
                }
                !inQuotes && (char == '\n' || char == '\r') -> {
                    row.add(field.toString())
                    field.clear()
                    rows.add(row.toList())
                    row.clear()
                    if (char == '\r' && index + 1 < text.length && text[index + 1] == '\n') index++
                }
                else -> field.append(char)
            }
            index++
        }
        require(!inQuotes) { "CSV memiliki tanda kutip yang tidak ditutup." }
        if (field.isNotEmpty() || row.isNotEmpty()) {
            row.add(field.toString())
            rows.add(row.toList())
        }
        return rows
    }

    private val CSV_HEADER = listOf("expression", "reading", "meaning", "sentence", "language", "sourceTitle", "timestampMs")
}
