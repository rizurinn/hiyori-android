package dev.rizurinn.hiyori.data

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import org.json.JSONArray
import java.io.File
import java.security.MessageDigest

/**
 * SQLite cache for AI sentence explanations, stored in `noBackupFilesDir` so the
 * blob never rides along in backups.
 *
 * Rows are keyed by `(sentenceHash, model, targetLanguage)` — the same sentence
 * asked of a different model or target language gets its own entry. A cache hit
 * answers instantly offline and never spends API tokens.
 */
class AiCacheDb private constructor(private val db: SQLiteDatabase) {

    class Entry(
        val translation: String,
        val nuance: String,
        val grammar: List<String>,
        val createdAt: Long,
    )

    fun get(key: String): Entry? {
        db.rawQuery(
            "SELECT translation, nuance, grammar, created_at FROM ai_cache WHERE cache_key = ? LIMIT 1",
            arrayOf(key),
        ).use { cursor ->
            if (!cursor.moveToFirst()) return null
            return Entry(
                translation = cursor.getString(0),
                nuance = cursor.getString(1),
                grammar = decodeGrammar(cursor.getString(2)),
                createdAt = cursor.getLong(3),
            )
        }
    }

    fun put(key: String, explanation: AiExplanation, nowMs: Long = System.currentTimeMillis()) {
        db.execSQL(
            """
            INSERT OR REPLACE INTO ai_cache (cache_key, translation, nuance, grammar, created_at)
            VALUES (?, ?, ?, ?, ?)
            """.trimIndent(),
            arrayOf(key, explanation.translation, explanation.nuance, encodeGrammar(explanation.grammar), nowMs),
        )
    }

    fun forEach(action: (String, Entry) -> Unit) {
        db.rawQuery("SELECT cache_key, translation, nuance, grammar, created_at FROM ai_cache", null).use { cursor ->
            while (cursor.moveToNext()) {
                action(
                    cursor.getString(0),
                    Entry(cursor.getString(1), cursor.getString(2), decodeGrammar(cursor.getString(3)), cursor.getLong(4)),
                )
            }
        }
    }

    /** Backup restore: answers already cached here stay. Returns how many were new. */
    fun addMissing(entries: Sequence<Pair<String, Entry>>): Int {
        val before = count()
        db.beginTransaction()
        try {
            for ((key, entry) in entries) {
                db.execSQL(
                    "INSERT OR IGNORE INTO ai_cache (cache_key, translation, nuance, grammar, created_at) VALUES (?, ?, ?, ?, ?)",
                    arrayOf(key, entry.translation, entry.nuance, encodeGrammar(entry.grammar), entry.createdAt),
                )
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return count() - before
    }

    fun clear() {
        db.execSQL("DELETE FROM ai_cache")
    }

    fun count(): Int =
        db.rawQuery("SELECT COUNT(*) FROM ai_cache", null).use { cursor ->
            cursor.moveToFirst()
            cursor.getInt(0)
        }

    fun close() {
        db.close()
    }

    companion object {
        private const val DB_NAME = "ai_cache.sqlite"
        private const val SCHEMA_VERSION = 1

        /** Stable cache key: sha256(sentence|model|targetLang), hex encoded. */
        fun cacheKey(sentence: String, model: String, targetLanguage: String): String {
            val digest = MessageDigest.getInstance("SHA-256")
                .digest("$sentence|$model|$targetLanguage".toByteArray(Charsets.UTF_8))
            return digest.joinToString("") { "%02x".format(it) }
        }

        fun encodeGrammar(points: List<String>): String =
            JSONArray(points).toString()

        fun decodeGrammar(json: String): List<String> {
            if (json.isBlank()) return emptyList()
            return runCatching {
                val array = JSONArray(json)
                (0 until array.length()).mapNotNull { index ->
                    array.optString(index).takeIf { it.isNotBlank() }
                }
            }.getOrDefault(emptyList())
        }

        fun open(context: Context): AiCacheDb {
            val directory = context.noBackupFilesDir.apply { mkdirs() }
            val file = File(directory, DB_NAME)
            val db = SQLiteDatabase.openOrCreateDatabase(file, null)
            db.beginTransaction()
            try {
                db.execSQL(
                    """
                    CREATE TABLE IF NOT EXISTS ai_cache (
                        cache_key TEXT PRIMARY KEY NOT NULL,
                        translation TEXT NOT NULL,
                        nuance TEXT NOT NULL,
                        grammar TEXT NOT NULL,
                        created_at INTEGER NOT NULL
                    )
                    """.trimIndent(),
                )
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
            return AiCacheDb(db)
        }
    }
}
