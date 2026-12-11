package dev.rizurinn.hiyori.data.dictionary

import android.content.ContentValues
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import dev.rizurinn.hiyori.data.PartOfSpeech

/**
 * SQLite access for the offline dictionary.
 *
 * The schema and pragmas are the ones fixed by the M3 spec: WAL journal, 4 MB page
 * cache, memory temp store, external-content FTS4 over `expression`/`reading`, and
 * the two exact-lookup indexes. All queries are bounded (`LIMIT`) and run on the
 * caller's IO thread.
 */
class DictionaryDao(private val db: SQLiteDatabase) : DictionaryTermSink {

    fun ensureSchema() {
        db.execSQL(
            """
            CREATE TABLE IF NOT EXISTS dictionaries (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              title TEXT NOT NULL,
              revision TEXT,
              priority INTEGER DEFAULT 0,
              enabled INTEGER DEFAULT 1
            )
            """.trimIndent(),
        )
        db.execSQL(
            """
            CREATE TABLE IF NOT EXISTS terms (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              dict_id INTEGER NOT NULL,
              expression TEXT NOT NULL,
              reading TEXT NOT NULL,
              pos TEXT,
              pitch_json TEXT,
              glossary_json TEXT NOT NULL,
              frequency_rank INTEGER DEFAULT 999999,
              FOREIGN KEY(dict_id) REFERENCES dictionaries(id) ON DELETE CASCADE
            )
            """.trimIndent(),
        )
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_terms_expr ON terms(expression)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_terms_read ON terms(reading)")
        db.execSQL(
            """CREATE VIRTUAL TABLE IF NOT EXISTS terms_fts USING fts4(
               expression, reading, content="terms", tokenize=unicode61)""".trimIndent(),
        )
    }

    fun configurePragmas() {
        db.execSQL("PRAGMA journal_mode=WAL")
        db.execSQL("PRAGMA synchronous=NORMAL")
        db.execSQL("PRAGMA cache_size=-4000")
        db.execSQL("PRAGMA temp_store=MEMORY")
        db.execSQL("PRAGMA foreign_keys=ON")
    }

    fun dictionaries(): List<DictionaryInfo> {
        val result = ArrayList<DictionaryInfo>()
        db.rawQuery(
            """
            SELECT d.id, d.title, d.revision, d.priority, d.enabled, COUNT(t.id)
            FROM dictionaries d LEFT JOIN terms t ON t.dict_id = d.id
            GROUP BY d.id ORDER BY d.priority DESC, d.id ASC
            """.trimIndent(),
            null,
        ).use { cursor ->
            while (cursor.moveToNext()) {
                result += DictionaryInfo(
                    id = cursor.getLong(0),
                    title = cursor.getString(1),
                    revision = cursor.getNullableString(2),
                    priority = cursor.getInt(3),
                    enabled = cursor.getInt(4) != 0,
                    termCount = cursor.getInt(5),
                )
            }
        }
        return result
    }

    fun insertDictionary(title: String, revision: String?, priority: Int): Long {
        val values = ContentValues().apply {
            put("title", title)
            put("revision", revision)
            put("priority", priority)
            put("enabled", 1)
        }
        return db.insertOrThrow("dictionaries", null, values)
    }

    fun setEnabled(id: Long, enabled: Boolean) {
        val values = ContentValues().apply { put("enabled", if (enabled) 1 else 0) }
        db.update("dictionaries", values, "id = ?", arrayOf(id.toString()))
    }

    fun deleteDictionary(id: Long) {
        db.delete("dictionaries", "id = ?", arrayOf(id.toString()))
        db.delete("terms", "dict_id = ?", arrayOf(id.toString()))
        rebuildFts()
    }

    override fun insertBatch(dictionaryId: Long, rows: List<DictionaryTermRow>): Int {
        if (rows.isEmpty()) return 0
        db.beginTransaction()
        try {
            db.compileStatement(
                "INSERT INTO terms(dict_id, expression, reading, pos, pitch_json, glossary_json, frequency_rank)" +
                    " VALUES (?,?,?,?,?,?,?)",
            ).use { statement ->
                for (row in rows) {
                    statement.clearBindings()
                    statement.bindLong(1, dictionaryId)
                    statement.bindString(2, row.expression)
                    statement.bindString(3, row.reading)
                    statement.bindString(4, row.partOfSpeech)
                    if (row.pitchJson == null) statement.bindNull(5) else statement.bindString(5, row.pitchJson)
                    statement.bindString(6, row.glossaryJson)
                    statement.bindLong(7, row.frequencyRank.toLong())
                    statement.executeInsert()
                }
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return rows.size
    }

    override fun applyMeta(
        dictionaryId: Long,
        expression: String,
        pitchJson: String?,
        frequencyRank: Int?,
    ): Int {
        if (pitchJson == null && frequencyRank == null) return 0
        val statement = db.compileStatement(
            "UPDATE terms SET pitch_json = COALESCE(?, pitch_json)," +
                " frequency_rank = COALESCE(?, frequency_rank) WHERE dict_id = ? AND expression = ?",
        )
        return statement.use {
            if (pitchJson == null) it.bindNull(1) else it.bindString(1, pitchJson)
            if (frequencyRank == null) it.bindNull(2) else it.bindLong(2, frequencyRank.toLong())
            it.bindLong(3, dictionaryId)
            it.bindString(4, expression)
            it.executeUpdateDelete()
        }
    }

    fun rebuildFts() {
        db.execSQL("INSERT INTO terms_fts(terms_fts) VALUES('rebuild')")
    }

    /** Exact expression/reading lookup, 300 rows max before ranking. */
    fun queryByForms(forms: Collection<String>, rowLimit: Int = 300): List<DictionaryHit> {
        if (forms.isEmpty()) return emptyList()
        val placeholders = forms.joinToString(",") { "?" }
        val args = forms.toList() + forms.toList() + rowLimit.toString()
        return query(
            """
            SELECT t.id, t.dict_id, t.expression, t.reading, t.pos, t.pitch_json, t.glossary_json,
                   t.frequency_rank, d.title, d.priority
            FROM terms t JOIN dictionaries d ON d.id = t.dict_id
            WHERE d.enabled = 1 AND (t.expression IN ($placeholders) OR t.reading IN ($placeholders))
            LIMIT ?
            """.trimIndent(),
            args.toTypedArray(),
        )
    }

    /** FTS prefix search, used when exact forms find nothing (typing or partial words). */
    fun queryPrefix(prefix: String, rowLimit: Int = 150): List<DictionaryHit> {
        if (prefix.isBlank()) return emptyList()
        // unicode61 keeps a whole kana/kanji run as one token, so a bare prefix query
        // ("たべ*") is what matches; FTS operators must not leak through.
        val token = prefix.filter { it.isLetterOrDigit() || it == 'ー' }.trim()
        if (token.isEmpty()) return emptyList()
        val match = "$token*"
        return query(
            """
            SELECT t.id, t.dict_id, t.expression, t.reading, t.pos, t.pitch_json, t.glossary_json,
                   t.frequency_rank, d.title, d.priority
            FROM terms_fts f
            JOIN terms t ON t.id = f.rowid
            JOIN dictionaries d ON d.id = t.dict_id
            WHERE terms_fts MATCH ? AND d.enabled = 1
            LIMIT ?
            """.trimIndent(),
            arrayOf(match, rowLimit.toString()),
        )
    }

    private fun query(sql: String, args: Array<String>): List<DictionaryHit> {
        val hits = ArrayList<DictionaryHit>(32)
        db.rawQuery(sql, args).use { cursor ->
            while (cursor.moveToNext()) hits += parseHit(cursor)
        }
        return hits
    }

    private fun parseHit(cursor: Cursor): DictionaryHit {
        val glossary = MiniJson.objectOrNull(cursor.getNullableString(6))
        val senses = glossary?.get("senses") as? List<*>
        val meanings = ArrayList<String>()
        val tags = LinkedHashSet<String>()
        senses?.forEach { sense ->
            val map = sense as? Map<*, *> ?: return@forEach
            (map["gloss"] as? List<*>)?.forEach { gloss ->
                if (gloss is String && gloss.isNotBlank()) meanings.add(gloss)
            }
            (map["pos"] as? List<*>)?.forEach { tag ->
                if (tag is String && tag.isNotBlank()) tags += tag
            }
        }
        val reading = cursor.getString(3)
        val pos = PartOfSpeech.fromWire(cursor.getNullableString(4))
        return DictionaryHit(
            termId = cursor.getLong(0),
            dictionaryId = cursor.getLong(1),
            dictionaryTitle = cursor.getString(8),
            expression = cursor.getString(2),
            reading = reading,
            partOfSpeech = pos,
            tags = tags.toList(),
            pitchAccent = parsePitch(cursor.getNullableString(5)),
            meanings = meanings,
            frequencyRank = cursor.getInt(7),
            dictionaryPriority = cursor.getInt(9),
        )
    }

    private fun parsePitch(raw: String?): List<Int> {
        if (raw.isNullOrBlank()) return emptyList()
        return runCatching {
            when (val value = MiniJson.parse(raw)) {
                is List<*> -> value.mapNotNull { (it as? Double)?.toInt() }
                is Double -> listOf(value.toInt())
                is String -> value.split(',').mapNotNull { it.trim().toIntOrNull() }
                else -> emptyList()
            }
        }.getOrDefault(emptyList())
    }

    private fun Cursor.getNullableString(index: Int): String? =
        if (isNull(index)) null else getString(index)
}
