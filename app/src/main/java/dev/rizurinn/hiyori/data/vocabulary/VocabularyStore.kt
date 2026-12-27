package dev.rizurinn.hiyori.data.vocabulary

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import dev.rizurinn.hiyori.data.ActivityDay
import java.io.File
import java.time.LocalDate

/**
 * Durable mined-vocabulary store in `noBackupFilesDir`.
 *
 * It replaces the SharedPreferences card list of the alpha (which is migrated on
 * first open, once, without loss) and keeps the full cue context: sentence,
 * media title, cue start/end so a card can be replayed, pitch contour and the
 * three-state learning status.
 */
class VocabularyStore(
    context: Context,
    private val legacyCardsJson: () -> String? = { null },
) {
    private val file: File = File(context.noBackupFilesDir, "vocabulary.db")
    private val db: SQLiteDatabase = SQLiteDatabase.openOrCreateDatabase(file, null)

    init {
        db.execSQL(
            """
            CREATE TABLE IF NOT EXISTS vocabulary (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              expression TEXT NOT NULL,
              reading TEXT NOT NULL DEFAULT '',
              pitch_json TEXT NOT NULL DEFAULT '',
              meaning TEXT NOT NULL DEFAULT '',
              sentence TEXT NOT NULL DEFAULT '',
              source_title TEXT NOT NULL DEFAULT '',
              start_ms INTEGER NOT NULL DEFAULT 0,
              end_ms INTEGER NOT NULL DEFAULT 0,
              language TEXT NOT NULL DEFAULT 'JAPANESE',
              learning_state INTEGER NOT NULL DEFAULT 0,
              created_at INTEGER NOT NULL DEFAULT 0,
              updated_at INTEGER NOT NULL DEFAULT 0
            )
            """.trimIndent(),
        )
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_vocab_expr ON vocabulary(expression)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_vocab_state ON vocabulary(learning_state)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_vocab_created ON vocabulary(created_at DESC)")
        db.execSQL(
            """
            CREATE TABLE IF NOT EXISTS meta (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
            """.trimIndent(),
        )
        db.execSQL(
            "CREATE TABLE IF NOT EXISTS activity (day TEXT PRIMARY KEY, watch_ms INTEGER NOT NULL, lines INTEGER NOT NULL)",
        )
        addColumn("ai_translation TEXT NOT NULL DEFAULT ''")
        addColumn("anki_state INTEGER NOT NULL DEFAULT 0")
        migrateLegacyOnce()
    }

    private fun addColumn(definition: String) {
        val name = definition.substringBefore(' ')
        val exists = db.rawQuery("SELECT * FROM vocabulary LIMIT 0", null).use { it.getColumnIndex(name) >= 0 }
        if (!exists) db.execSQL("ALTER TABLE vocabulary ADD COLUMN $definition")
    }

    fun list(): List<VocabularyRecord> {
        val records = ArrayList<VocabularyRecord>()
        db.rawQuery("SELECT * FROM vocabulary ORDER BY created_at DESC, id DESC", null).use { cursor ->
            while (cursor.moveToNext()) records += cursor.toRecord()
        }
        return records
    }

    /** Inserts or updates; returns the stored row (with its id). */
    fun upsert(record: VocabularyRecord, now: Long = System.currentTimeMillis()): VocabularyRecord {
        val createdAt = if (record.createdAt > 0) record.createdAt else now
        val values = ContentValues().apply {
            put("expression", record.expression)
            put("reading", record.reading)
            put("pitch_json", record.pitchAccent.joinToString(","))
            put("meaning", record.meaning)
            put("sentence", record.sentence)
            put("source_title", record.sourceTitle)
            put("start_ms", record.startMs)
            put("end_ms", record.endMs)
            put("language", record.language)
            put("learning_state", LearningState.clamp(record.learningState))
            put("created_at", createdAt)
            put("updated_at", now)
            put("ai_translation", record.aiTranslation)
        }
        val id = when {
            record.id > 0 && exists(record.id) -> {
                values.remove("created_at")
                db.update("vocabulary", values, "id = ?", arrayOf(record.id.toString()))
                record.id
            }
            // Mining the same word from the same line twice updates the card
            // instead of piling up duplicates in the saved list.
            record.id <= 0 -> {
                val existing = findId(record.expression, record.sentence, record.language)
                if (existing > 0) {
                    values.remove("created_at")
                    // Mining a known word again must not make it new, nor drop a translation it already has.
                    values.remove("learning_state")
                    if (record.aiTranslation.isBlank()) values.remove("ai_translation")
                    db.update("vocabulary", values, "id = ?", arrayOf(existing.toString()))
                    existing
                } else {
                    db.insertOrThrow("vocabulary", null, values)
                }
            }
            else -> db.insertOrThrow("vocabulary", null, values)
        }
        val storedCreatedAt = if (id > 0 && id != record.id) createdAtOf(id) else createdAt
        return record.copy(id = id, createdAt = storedCreatedAt, updatedAt = now)
    }

    fun delete(id: Long): Boolean = db.delete("vocabulary", "id = ?", arrayOf(id.toString())) > 0

    fun setState(id: Long, state: Int, now: Long = System.currentTimeMillis()): Boolean {
        val values = ContentValues().apply {
            put("learning_state", LearningState.clamp(state))
            put("updated_at", now)
        }
        return db.update("vocabulary", values, "id = ?", arrayOf(id.toString())) > 0
    }

    /** Backup/restore: replaces the table with [records] in one transaction. */
    fun replaceAll(records: List<VocabularyRecord>, now: Long = System.currentTimeMillis()): Int {
        db.beginTransaction()
        try {
            db.delete("vocabulary", null, null)
            records.forEachIndexed { index, record ->
                upsert(record.copy(id = 0, createdAt = record.createdAt + index), now)
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return count()
    }

    /** Backup restore: cards already here keep their own state. Returns how many were new. */
    fun addMissing(records: List<VocabularyRecord>): Int {
        val before = count()
        db.beginTransaction()
        try {
            records.forEach { if (findId(it.expression, it.sentence, it.language) < 0) upsert(it.copy(id = 0)) }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return count() - before
    }

    /** Applies study progress per word; words AnkiDroid does not mention stay as they are. */
    fun applyReviews(states: Map<String, Int>): Int {
        var changed = 0
        db.beginTransaction()
        try {
            val rows = db.rawQuery("SELECT id, expression, learning_state, anki_state FROM vocabulary", null).use { cursor ->
                buildList {
                    while (cursor.moveToNext()) {
                        states[cursor.getString(1)]?.let { add(listOf(cursor.getLong(0), cursor.getLong(2), cursor.getLong(3), it.toLong())) }
                    }
                }
            }
            for ((id, current, last, anki) in rows) {
                if (anki == last) continue
                val state = LearningState.afterReview(current.toInt(), last.toInt(), anki.toInt())
                if (state != current.toInt()) changed++
                db.execSQL("UPDATE vocabulary SET learning_state = ?, anki_state = ? WHERE id = ?", arrayOf(state, anki, id))
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return changed
    }

    fun addActivity(day: LocalDate, watchMs: Long, lines: Int) = db.execSQL(
        "INSERT INTO activity(day, watch_ms, lines) VALUES (?, ?, ?) " +
            "ON CONFLICT(day) DO UPDATE SET watch_ms = watch_ms + excluded.watch_ms, lines = lines + excluded.lines",
        arrayOf(day.toString(), watchMs, lines),
    )

    /** Backup restore: the larger count of each day wins, so restoring twice does not double it. */
    fun mergeActivity(days: List<ActivityDay>) = days.forEach {
        db.execSQL(
            "INSERT INTO activity(day, watch_ms, lines) VALUES (?, ?, ?) " +
                "ON CONFLICT(day) DO UPDATE SET watch_ms = MAX(watch_ms, excluded.watch_ms), lines = MAX(lines, excluded.lines)",
            arrayOf(it.day.toString(), it.watchMs, it.lines),
        )
    }

    fun activity(): List<ActivityDay> = db.rawQuery("SELECT day, watch_ms, lines FROM activity ORDER BY day", null).use {
        buildList { while (it.moveToNext()) add(ActivityDay(LocalDate.parse(it.getString(0)), it.getLong(1), it.getInt(2))) }
    }

    fun count(): Int = db.rawQuery("SELECT COUNT(*) FROM vocabulary", null).use { cursor ->
        if (cursor.moveToFirst()) cursor.getInt(0) else 0
    }

    fun close() = db.close()

    private fun exists(id: Long): Boolean =
        db.rawQuery("SELECT 1 FROM vocabulary WHERE id = ? LIMIT 1", arrayOf(id.toString())).use {
            it.moveToFirst()
        }

    private fun findId(expression: String, sentence: String, language: String): Long =
        db.rawQuery(
            "SELECT id FROM vocabulary WHERE expression = ? AND sentence = ? AND language = ? LIMIT 1",
            arrayOf(expression, sentence, language),
        ).use { if (it.moveToFirst()) it.getLong(0) else -1L }

    private fun createdAtOf(id: Long): Long =
        db.rawQuery("SELECT created_at FROM vocabulary WHERE id = ? LIMIT 1", arrayOf(id.toString()))
            .use { if (it.moveToFirst()) it.getLong(0) else 0L }

    private fun migrateLegacyOnce() {
        if (meta("legacy_migrated", "0") == "1") return
        val legacy = runCatching { legacyCardsJson() }.getOrNull()
        val records = VocabularyCodec.fromLegacyCards(legacy)
        if (records.isNotEmpty() && count() == 0) {
            db.beginTransaction()
            try {
                records.forEach { upsert(it) }
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
        }
        setMeta("legacy_migrated", "1")
    }

    private fun meta(key: String, fallback: String): String =
        db.rawQuery("SELECT value FROM meta WHERE key = ?", arrayOf(key)).use {
            if (it.moveToFirst()) it.getString(0) else fallback
        }

    private fun setMeta(key: String, value: String) {
        db.execSQL("INSERT OR REPLACE INTO meta(key, value) VALUES (?, ?)", arrayOf(key, value))
    }

    private fun android.database.Cursor.toRecord(): VocabularyRecord = VocabularyRecord(
        id = getLong(getColumnIndexOrThrow("id")),
        expression = getString(getColumnIndexOrThrow("expression")),
        reading = getString(getColumnIndexOrThrow("reading")),
        pitchAccent = getString(getColumnIndexOrThrow("pitch_json"))
            .split(',')
            .mapNotNull { it.trim().toIntOrNull() },
        meaning = getString(getColumnIndexOrThrow("meaning")),
        sentence = getString(getColumnIndexOrThrow("sentence")),
        sourceTitle = getString(getColumnIndexOrThrow("source_title")),
        startMs = getLong(getColumnIndexOrThrow("start_ms")),
        endMs = getLong(getColumnIndexOrThrow("end_ms")),
        language = getString(getColumnIndexOrThrow("language")),
        learningState = getInt(getColumnIndexOrThrow("learning_state")),
        createdAt = getLong(getColumnIndexOrThrow("created_at")),
        updatedAt = getLong(getColumnIndexOrThrow("updated_at")),
        aiTranslation = getString(getColumnIndexOrThrow("ai_translation")),
    )
}
