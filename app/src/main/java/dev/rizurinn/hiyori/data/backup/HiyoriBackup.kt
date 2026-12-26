package dev.rizurinn.hiyori.data.backup

import dev.rizurinn.hiyori.data.ActivityDay
import dev.rizurinn.hiyori.data.AiCacheDb
import dev.rizurinn.hiyori.data.LocalStore
import dev.rizurinn.hiyori.data.vocabulary.VocabularyCodec
import dev.rizurinn.hiyori.data.vocabulary.VocabularyStore
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.time.LocalDate
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

/**
 * Everything the learner made, in one `.zip`: cards, study activity, AI translations, attached subtitles
 * and settings. Videos and dictionaries are left out; they are large and can be fetched again.
 *
 * Restoring adds to what is already on the phone and never deletes, so running it twice is harmless.
 */
class HiyoriBackup(
    private val store: LocalStore,
    private val vocabulary: VocabularyStore,
    private val aiCache: AiCacheDb,
    private val subtitles: File,
) {
    class Restored(val cards: Int, val translations: Int, val keysMissing: Boolean)

    fun write(output: OutputStream, includeKeys: Boolean) {
        ZipOutputStream(output.buffered()).use { zip ->
            fun entry(name: String, write: () -> Unit) {
                zip.putNextEntry(ZipEntry(name))
                write()
                zip.closeEntry()
            }
            fun text(name: String, value: String) = entry(name) { zip.write(value.toByteArray()) }
            text(
                MANIFEST,
                JSONObject().put("format", FORMAT).put("version", VERSION).put("createdAt", System.currentTimeMillis())
                    .put("includesKeys", includeKeys).toString(),
            )
            text(CARDS, VocabularyCodec.toJson(vocabulary.list()))
            val days = JSONArray()
            vocabulary.activity().forEach { days.put(JSONArray(listOf(it.day.toString(), it.watchMs, it.lines))) }
            text(ACTIVITY, days.toString())
            entry(AI_CACHE) {
                aiCache.forEach { key, value ->
                    val line = JSONArray(listOf(key, value.translation, value.nuance, AiCacheDb.encodeGrammar(value.grammar), value.createdAt))
                    zip.write((line.toString() + "\n").toByteArray())
                }
            }
            subtitles.listFiles().orEmpty().filter { it.isFile }.forEach { file ->
                entry(SUBTITLES + file.name) { file.inputStream().use { it.copyTo(zip) } }
            }
            text(SETTINGS, store.exportSettings(includeKeys).toString())
        }
    }

    /** [open] is called twice: the whole archive is checked before anything is written. */
    fun restore(open: () -> InputStream): Restored {
        open().use(::verify)
        return open().use(::apply)
    }

    private fun apply(input: InputStream): Restored {
        var cards = 0
        var translations = 0
        var keysMissing = false
        ZipInputStream(input.buffered()).use { zip ->
            while (true) {
                val entry = zip.nextEntry ?: break
                when {
                    entry.name == CARDS -> cards = vocabulary.addMissing(VocabularyCodec.fromJson(readText(zip)))
                    entry.name == ACTIVITY -> {
                        val days = JSONArray(readText(zip))
                        vocabulary.mergeActivity(
                            (0 until days.length()).map { days.getJSONArray(it) }.map {
                                ActivityDay(LocalDate.parse(it.getString(0)), it.getLong(1), it.getInt(2))
                            },
                        )
                    }
                    entry.name == AI_CACHE -> translations = aiCache.addMissing(
                        zip.bufferedReader().lineSequence().filter(String::isNotBlank).map(::JSONArray).map {
                            it.getString(0) to AiCacheDb.Entry(
                                it.getString(1), it.getString(2), AiCacheDb.decodeGrammar(it.getString(3)), it.getLong(4),
                            )
                        },
                    )
                    entry.name.startsWith(SUBTITLES) && !entry.isDirectory -> {
                        // The name alone: a path inside the archive must not reach outside this folder.
                        val target = File(subtitles.apply { mkdirs() }, File(entry.name).name)
                        if (!target.exists()) copyBounded(zip, target)
                    }
                    entry.name == SETTINGS -> keysMissing = store.importSettings(JSONObject(readText(zip)), subtitles)
                }
            }
        }
        return Restored(cards, translations, keysMissing)
    }

    private fun copyBounded(input: InputStream, target: File) {
        val part = File(target.path + ".part")
        try {
            part.outputStream().use { output ->
                val buffer = ByteArray(8_192)
                var total = 0L
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    total += read
                    require(total <= MAX_SUBTITLE_BYTES) { "Subtitle di dalam cadangan terlalu besar." }
                    output.write(buffer, 0, read)
                }
            }
            check(part.renameTo(target)) { "Subtitle tidak dapat dipulihkan." }
        } finally {
            part.delete()
        }
    }

    companion object {
        private const val FORMAT = "hiyori-backup"
        private const val VERSION = 1
        private const val MANIFEST = "manifest.json"
        private const val CARDS = "cards.json"
        private const val ACTIVITY = "activity.json"
        private const val AI_CACHE = "ai_cache.jsonl"
        private const val SETTINGS = "settings.json"
        private const val SUBTITLES = "subtitles/"
        private const val NOT_A_BACKUP = "Berkas ini bukan cadangan Hiyori."
        private const val INCOMPLETE = "Cadangan rusak atau tidak lengkap. Tidak ada yang dipulihkan."
        private const val MAX_TEXT_CHARS = 64_000_000
        private const val MAX_SUBTITLE_BYTES = 20_000_000L

        /** Fails unless [input] is a complete backup: readable to the end, from the manifest to the settings. */
        internal fun verify(input: InputStream) {
            var last = ""
            try {
                ZipInputStream(input.buffered()).use { zip ->
                    while (true) {
                        val entry = zip.nextEntry ?: break
                        if (last.isEmpty()) {
                            val manifest = if (entry.name == MANIFEST) runCatching { JSONObject(readText(zip)) }.getOrNull() else null
                            require(manifest?.optString("format") == FORMAT) { NOT_A_BACKUP }
                            require(manifest!!.optInt("version") <= VERSION) { "Cadangan ini dibuat oleh versi Hiyori yang lebih baru." }
                        }
                        last = entry.name
                        val buffer = ByteArray(8_192)
                        while (zip.read(buffer) >= 0) Unit
                    }
                }
            } catch (error: IOException) {
                throw IllegalArgumentException(INCOMPLETE, error)
            }
            require(last.isNotEmpty()) { NOT_A_BACKUP }
            require(last == SETTINGS) { INCOMPLETE }
        }

        internal fun readText(input: InputStream): String {
            val reader = input.reader()
            val text = StringBuilder()
            val buffer = CharArray(8_192)
            while (true) {
                val read = reader.read(buffer)
                if (read < 0) return text.toString()
                text.append(buffer, 0, read)
                require(text.length <= MAX_TEXT_CHARS) { "Isi cadangan terlalu besar." }
            }
        }
    }
}
