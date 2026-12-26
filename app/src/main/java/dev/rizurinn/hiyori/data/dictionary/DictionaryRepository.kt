package dev.rizurinn.hiyori.data.dictionary

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import dev.rizurinn.hiyori.data.Deinflector
import dev.rizurinn.hiyori.data.HiyoriHttp
import dev.rizurinn.hiyori.data.JapaneseSegmenter
import dev.rizurinn.hiyori.data.MorphemeToken
import dev.rizurinn.hiyori.data.PartOfSpeech
import dev.rizurinn.hiyori.data.lexicon.MappedLexicon
import java.io.File
import java.io.IOException
import java.util.zip.ZipException
import java.util.zip.ZipFile

/**
 * Owns the offline dictionary: bundled asset installation, the SQLite FTS database,
 * the memory-mapped lexicon and the segmenter built on top of it.
 *
 * Every method blocks; the bridge calls them on a single IO executor so the UI thread
 * never touches a 40 MB database or a 21 MB mapped lexicon.
 */
class DictionaryRepository(private val context: Context) {

    private var database: SQLiteDatabase? = null
    private var dao: DictionaryDao? = null
    private var lexicon: MappedLexicon? = null
    private var segmenter: JapaneseSegmenter? = null

    private val lookupCache = object : LinkedHashMap<String, List<DictionaryHit>>(32, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, List<DictionaryHit>>?) =
            size > LOOKUP_CACHE_SIZE
    }

    val store = DictionaryStore(context)

    private var packagedChecked = false

    /** True while [segmenter] comes from [LexiconLoader.builtIn] instead of the IPADIC lexicon. */
    private var builtInSegmentation = false

    fun isReady(): Boolean = lexicon != null && dao != null

    /** True once the SQLite store is open: imports and lookups work even without the lexicon. */
    fun isDatabaseReady(): Boolean = dao != null

    /**
     * Opens both dictionary stores, installing the packaged copies first when a build still has them.
     *
     * v2.0 ships no bundled blobs: with nothing installed the database is created empty so the
     * Yomichan importer still works, and [tokenize] falls back to per-character segmentation so
     * subtitles stay tappable. [isReady] stays false until the lexicon is downloaded.
     */
    @Synchronized
    fun ensureReady(onProgress: (Float) -> Unit = {}): Boolean {
        if (!packagedChecked) {
            store.installPackaged(DictionaryArtifact.DATABASE, onProgress)
            store.installPackaged(DictionaryArtifact.LEXICON, onProgress)
            packagedChecked = true
        }
        if (!isDatabaseReady()) {
            val database = store.openDatabase()
            val dao = DictionaryDao(database).also {
                it.configurePragmas()
                it.ensureSchema()
            }
            this.database = database
            this.dao = dao
        }
        if (lexicon == null && store.isInstalled(DictionaryArtifact.LEXICON)) {
            lexicon = LexiconLoader.open(store.file(DictionaryArtifact.LEXICON))
        }
        val installed = lexicon
        if (installed != null && builtInSegmentation) {
            segmenter = JapaneseSegmenter(installed)
            builtInSegmentation = false
        }
        if (segmenter == null) {
            segmenter = LexiconLoader.builtIn()
            builtInSegmentation = true
        }
        return isDatabaseReady()
    }

    /** Downloads one artifact and opens the stores; throws [java.io.IOException] when it fails. */
    fun install(
        artifact: DictionaryArtifact,
        url: String,
        onProgress: (Float) -> Unit = {},
    ): Boolean {
        DictionaryDownloader(store).download(artifact, url, onProgress)
        if (artifact == DictionaryArtifact.LEXICON) closeLexicon()
        return ensureReady(onProgress)
    }

    @Synchronized
    private fun closeLexicon() {
        lexicon?.close()
        lexicon = null
        segmenter = null
        builtInSegmentation = false
    }

    fun tokenize(text: String): List<MorphemeToken> {
        val segmenter = segmenter ?: return emptyList()
        return segmenter.tokenize(text)
    }

    /** [lemma] is the tokenizer's dictionary form; it covers stems the deinflector cannot undo. */
    fun lookup(surface: String, partOfSpeech: PartOfSpeech?, lemma: String = ""): List<DictionaryHit> {
        val dao = dao ?: return emptyList()
        val key = surface + '|' + lemma + '|' + (partOfSpeech?.name ?: "")
        synchronized(lookupCache) { lookupCache[key]?.let { return it } }

        val lemmas = (listOf(lemma).filter { it.isNotBlank() } + Deinflector.deinflect(surface).map { it.term }).distinct()
        val forms = (listOf(surface) + lemmas).distinct().take(MAX_QUERY_FORMS)
        var hits = dao.queryByForms(forms)
        if (hits.isEmpty() && surface.length > 1) {
            hits = dao.queryPrefix(surface.take(MAX_PREFIX_CHARS))
        }
        val ranked = DictionaryRanker.rank(
            hits,
            DictionaryQuery(surface = surface, lemmas = lemmas, partOfSpeech = partOfSpeech),
        )
        synchronized(lookupCache) { lookupCache[key] = ranked }
        return ranked
    }

    fun dictionaries(): List<DictionaryInfo> = dao?.dictionaries() ?: emptyList()

    fun setDictionaryEnabled(id: Long, enabled: Boolean) {
        dao?.setEnabled(id, enabled)
        synchronized(lookupCache) { lookupCache.clear() }
    }

    /** Streaming import of a Yomichan `.zip`; the archive itself is never parsed into heap. */
    fun importZip(
        uri: Uri,
        title: String?,
        priority: Int = 50,
        onProgress: (ImportProgress) -> Unit = {},
    ): ImportSummary {
        val temp = File(context.cacheDir, "yomichan-import.zip")
        val input = context.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Cannot open the selected archive")
        input.use { DictionaryInstaller.copyRaw(it, temp) }
        return importArchive(temp, title ?: "Imported dictionary", priority, onProgress)
    }

    /** Downloads and installs JMdict (EDRDG licence) as the default dictionary. */
    fun downloadJmdict(onProgress: (Float) -> Unit): ImportSummary {
        val temp = File(context.cacheDir, "jmdict.zip")
        val connection = HiyoriHttp(15_000, 30_000).open(JMDICT_URL)
        try {
            val status = connection.responseCode
            if (status !in 200..299) throw IOException("Unduhan kamus gagal (HTTP $status).")
            connection.inputStream.use { input ->
                DictionaryInstaller.copyRaw(input, temp, connection.contentLengthLong) { onProgress(it * 0.3f) }
            }
        } finally {
            connection.disconnect()
        }
        return importArchive(temp, JMDICT_TITLE, 50) { onProgress(0.3f + it.fraction * 0.65f) }
    }

    private fun importArchive(
        temp: File,
        title: String,
        priority: Int,
        onProgress: (ImportProgress) -> Unit,
    ): ImportSummary {
        val dao = dao ?: throw IllegalStateException("Dictionary is not ready")
        try {
            ZipFile(temp).use { zip ->
                val entryNames = zip.entries().asSequence().map { it.name }.toList()
                require(BankFile.isYomichanArchive(entryNames)) {
                    "Arsip ini bukan kamus Yomichan: tidak ada berkas term_bank_*.json."
                }
                val banks = ArrayList<BankFile>()
                zip.entries().asSequence().forEach { entry ->
                    val kind = BankFile.kindOf(entry.name) ?: return@forEach
                    banks += BankFile.ofReader(entry.name, kind) { consumer ->
                        zip.getInputStream(entry).bufferedReader(Charsets.UTF_8).use { reader ->
                            while (true) {
                                val line = reader.readLine() ?: break
                                consumer(line)
                            }
                        }
                    }
                }
                var dictionaryId = -1L
                try {
                    dictionaryId = dao.insertDictionary(title = title, revision = null, priority = priority)
                    // Off until complete, so an import the system killed is never searched.
                    dao.setEnabled(dictionaryId, false)
                    val summary = YomichanImporter(dao).import(banks, dictionaryId, onProgress)
                    require(summary.termsImported > 0) {
                        "Arsip tidak memuat istilah kamus yang dapat dibaca."
                    }
                    dao.setEnabled(dictionaryId, true)
                    val replaced = dao.dictionaries()
                        .filter { it.id != dictionaryId && it.title == title && title == JMDICT_TITLE }
                    // Deleting rebuilds the search index too; once is enough.
                    if (replaced.isEmpty()) dao.rebuildFts() else replaced.forEach { dao.deleteDictionary(it.id) }
                    synchronized(lookupCache) { lookupCache.clear() }
                    return summary
                } catch (error: Throwable) {
                    // A half-written bank set would leave a dictionary that answers nothing.
                    if (dictionaryId > 0) runCatching { dao.deleteDictionary(dictionaryId) }
                    throw error
                }
            }
        } catch (error: ZipException) {
            throw IllegalStateException("Arsip ZIP rusak atau tidak dapat dibuka.", error)
        } finally {
            temp.delete()
        }
    }

    fun deleteDictionary(id: Long) {
        dao?.deleteDictionary(id)
        synchronized(lookupCache) { lookupCache.clear() }
    }

    @Synchronized
    fun close() {
        lexicon?.close()
        lexicon = null
        segmenter = null
        builtInSegmentation = false
        dao = null
        database?.close()
        database = null
        synchronized(lookupCache) { lookupCache.clear() }
    }

    companion object {
        const val LOOKUP_CACHE_SIZE = 128
        const val JMDICT_TITLE = "JMdict"

        // The legacy edition has plain-text glosses; the default one nests them in structured content.
        private const val JMDICT_URL =
            "https://github.com/yomidevs/jmdict-yomitan/releases/latest/download/JMdict_english_legacy.zip"
        private const val MAX_QUERY_FORMS = 12
        private const val MAX_PREFIX_CHARS = 8
    }
}
