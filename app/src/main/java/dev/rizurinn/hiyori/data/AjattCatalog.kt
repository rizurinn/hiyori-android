package dev.rizurinn.hiyori.data

import java.io.File
import java.text.Normalizer

/** AJATT publishes title aliases in a static table. Never send the video title or a key. */
internal class AjattCatalog(private val root: File, private val fetch: (String) -> String = ::readPage) {
    private data class Title(val name: String, val url: String, val aliases: List<String>, val codes: List<String>)
    @Volatile private var titles = emptyList<Title>()
    @Volatile private var expires = 0L
    private val file = File(root, "ajatt-index-v2.tsv")

    /** Memory, then the parsed index on disk. May be stale: only [refresh] looks at its age. */
    private fun cached(): List<Title> = synchronized(file) {
        if (titles.isEmpty() && file.isFile) {
            titles = runCatching { file.readLines().mapNotNull(::decode) }.getOrDefault(emptyList())
            val age = System.currentTimeMillis() - file.lastModified()
            if (titles.isNotEmpty() && age in 0 until TTL) expires = file.lastModified() + TTL
        }
        titles
    }

    /** Downloads the 3.7 MB index when it is missing or older than [TTL]. Slow: call off the UI thread. */
    @Synchronized fun refresh() {
        cached()
        val now = System.currentTimeMillis()
        if (now < expires) return
        try {
            val fresh = parse(fetch(BASE))
            if (fresh.isEmpty()) throw SubtitleWebException(SubtitleWebClient.CODE_BAD_RESPONSE, "Katalog AJATT tidak terbaca.")
            titles = fresh
            expires = now + TTL
            runCatching {
                root.mkdirs()
                File(root, "ajatt-index-v1.html").delete()
                val tmp = File.createTempFile("index-", ".tmp", root)
                try { tmp.writeText(fresh.joinToString("\n", transform = ::encode)); tmp.renameTo(file) } finally { tmp.delete() }
            }
        } catch (e: Exception) {
            if (titles.isEmpty()) throw e
            expires = now + 60_000L
        }
    }

    // Codes and aliases are letters and digits only, so tabs and spaces are free as separators.
    private fun encode(title: Title) = listOf(
        title.name.replace(Regex("\\s"), " "), title.url, title.codes.joinToString(" "), title.aliases.joinToString(" "),
    ).joinToString("\t")

    private fun decode(line: String): Title? {
        val parts = line.split('\t')
        if (parts.size != 4) return null
        fun words(text: String) = text.split(' ').filter { it.isNotEmpty() }
        return Title(parts[0], parts[1], words(parts[3]), words(parts[2]))
    }

    private fun parse(page: String): List<Title> = page.splitToSequence("</tr>").mapNotNull { row ->
        val link = TITLE.find(row) ?: return@mapNotNull null
        val name = clean(link.groupValues[2])
        val aliases = listOf(name) + ALIAS.findAll(row).map { clean(it.groupValues[1]) }.toList()
        Title(name, BASE + link.groupValues[1], aliases.map(::normalized), shortCodes(name))
    }.distinctBy { it.url }.toList()

    fun search(query: String): List<SubtitleHit> {
        val key = normalized(query)
        if (key.isEmpty()) return emptyList()
        val hits = match(key, cached())
        if (hits.isNotEmpty()) return hits
        refresh() // Nothing loaded yet, or a title newer than the stored index.
        return match(key, titles)
    }

    private fun match(key: String, from: List<Title>): List<SubtitleHit> =
        from.asSequence().filter { key in it.codes || it.aliases.any { alias -> key in alias } }
            .sortedBy { when {
                key in it.aliases || key in it.codes -> 0
                it.aliases.any { alias -> alias.startsWith(key) } -> 1
                else -> 2
            } }.take(60).map { SubtitleHit("ajatt", it.name, it.name, it.url, false, "ja", isDirectory = true) }.toList()

    fun files(hit: SubtitleHit): List<SubtitleHit> {
        require(hit.url.startsWith(BASE) && PATH.matches(hit.url.removePrefix(BASE))) { "Judul AJATT tidak valid." }
        return DOWNLOAD.findAll(fetch(hit.url)).mapNotNull { match ->
            val url = match.groupValues[1]
            val name = clean(match.groupValues[2])
            if (!EXTENSION.containsMatchIn(name)) return@mapNotNull null
            SubtitleHit("ajatt", hit.entryName, name, url, false, "ja")
        }.distinctBy { it.url }.sortedBy { it.fileName }.toList()
    }

    companion object {
        private const val BASE = "https://subtitles.ajatt.top/"
        private const val MAX_CHARS = 8_000_000
        private const val TTL = 6 * 60 * 60 * 1000L
        private const val SLUG = "(?:anime_tv|anime_movie|unsorted)/[^/\"?#]+[.]html"
        private val PATH = Regex(SLUG)
        private val TITLE = Regex("""<a\s+href="($SLUG)"[^>]*>([^<]+)</a>""")
        private val ALIAS = Regex("""class="(?:english|japanese)_name">([^<]+)</td>""")
        private val DOWNLOAD = Regex("""<a\s+href="(https://raw[.]githubusercontent[.]com/Ajatt-Tools/kitsunekko-mirror/(?:refs/heads/)?main/subtitles/[^"]+)"\s+download="([^"]+)"""")
        private val EXTENSION = Regex("""\.(ass|ssa|srt|vtt)$""", RegexOption.IGNORE_CASE)
        private fun clean(text: String) = text.trim().replace("&amp;", "&").replace("&#39;", "'")
            .replace("&#x27;", "'").replace("&quot;", "\"")
        // Release groups often abbreviate romaji names, excluding particles.
        private val part = Regex("""(?i)\s+(part|season)\s+(\d+)$""")
        private val tokens = Regex("""[a-z0-9]+""")
        private val skip = setOf("wa", "no", "to", "ni", "wo", "o", "ga", "de", "kun", "san", "chan")
        private fun shortCodes(name: String): List<String> {
            val words = tokens.findAll(name.replace(part, "").lowercase()).map { it.value }.toList()
            val suffix = part.find(name)?.value?.let(::normalized).orEmpty()
            return listOf(words, words.filterNot { it in skip }).mapNotNull { group ->
                group.takeIf { it.size >= 3 }?.joinToString("") { it.take(1) }?.plus(suffix)
            }.distinct()
        }
        private fun normalized(s: String) = Normalizer.normalize(s, Normalizer.Form.NFKC).lowercase().filter { it.isLetterOrDigit() }
        private fun readPage(url: String): String {
            val connection = HiyoriHttp(7000, 15000).open(url)
            return try {
                val status = connection.responseCode
                if (status !in 200..299) throw SubtitleWebException(SubtitleWebClient.CODE_HTTP, "AJATT HTTP $status")
                BoundedTextReader.read({ connection.inputStream }, MAX_CHARS, "AJATT")
            } finally { connection.disconnect() }
        }
    }
}
