package dev.rizurinn.hiyori.data

import org.json.JSONArray
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException
import java.net.URLEncoder
import java.util.concurrent.CompletableFuture
import java.util.concurrent.Executor
import java.util.concurrent.Executors

/** One downloadable subtitle file found online (`.ass`, `.srt`, `.vtt`, or an archive). */
data class SubtitleHit(
    val source: String,
    val entryName: String,
    val fileName: String,
    val url: String,
    val isArchive: Boolean,
    val language: String,
) {
    val isJapanese: Boolean get() = language.startsWith("ja")

    fun toPayload(): Map<String, Any?> = mapOf(
        "source" to source,
        "entryName" to entryName,
        "fileName" to fileName,
        "url" to url,
        "isArchive" to isArchive,
        "language" to language,
    )

    companion object {
        fun fromMap(map: Map<*, *>): SubtitleHit = SubtitleHit(
            source = map["source"]?.toString().orEmpty(),
            entryName = map["entryName"]?.toString().orEmpty(),
            fileName = map["fileName"]?.toString().orEmpty(),
            url = map["url"]?.toString().orEmpty(),
            isArchive = map["isArchive"] == true,
            language = map["language"]?.toString().orEmpty(),
        )
    }
}

/** A subtitle file downloaded into local storage and ready to parse. */
data class DownloadedSubtitle(val file: File, val hit: SubtitleHit)

/** Search or download failed; [code] is a stable wire name for the Flutter side. */
class SubtitleWebException(val code: String, message: String) : Exception(message)

/**
 * Minimal `HttpURLConnection` client for Japanese subtitle repositories.
 *
 * Deliberately dependency-free so the 6 MB APK stays lean: Jimaku exposes a REST
 * API (BYOK header), Kitsunekko is scraped from its public directory listing.
 * Pure Kotlin + org.json, so the parsing paths run on the JVM in unit tests
 * against a loopback HTTP server.
 */
class SubtitleWebClient(
    private val jimakuApiKey: String? = null,
    private val connectTimeoutMs: Int = DEFAULT_CONNECT_TIMEOUT_MS,
    private val readTimeoutMs: Int = DEFAULT_READ_TIMEOUT_MS,
    private val jimakuBaseUrl: String = "https://jimaku.cc",
    private val kitsunekkoBaseUrl: String = DEFAULT_KITSU_NEKKO_URL,
    private val ioExecutor: Executor = DEFAULT_EXECUTOR,
    private val dnsFallback: SubtitleDnsFallback = SubtitleDnsFallback(),
) {
    private val http = HiyoriHttp(connectTimeoutMs, readTimeoutMs, USER_AGENT)
    /** Searches Jimaku (top entries flattened to files) and Kitsunekko (titles). */
    fun search(query: String): List<SubtitleHit> {
        val trimmed = query.trim()
        require(trimmed.isNotEmpty()) { "Kata kunci pencarian kosong." }
        // Both providers in parallel on the IO executor: a slow or dead Jimaku no
        // longer serialises a 6-16s timeout in front of Kitsunekko (the on-device
        // "0 KB/s … habis waktu" report was exactly this sequential wait).
        // Jimaku is BYOK: without a key it is skipped cleanly so Kitsunekko still
        // answers instead of the whole search failing on a 401.
        val jimakuFuture = jimakuApiKey
            ?.takeIf { it.isNotBlank() }
            ?.let { key ->
                CompletableFuture.supplyAsync({ runCatching { searchJimaku(trimmed) } }, ioExecutor)
            }
        val kitsuFuture = CompletableFuture.supplyAsync({ runCatching { searchKitsunekko(trimmed) } }, ioExecutor)
        val jimakuResult = jimakuFuture?.get()
        val kitsuResult = kitsuFuture.get()
        val results = mutableListOf<SubtitleHit>()
        jimakuResult?.getOrDefault(emptyList())?.let(results::addAll)
        results += kitsuResult.getOrDefault(emptyList())
        if (results.isEmpty()) {
            // Both answered but found nothing: an empty result (the Flutter side
            // shows its own empty state). Only a provider failure surfaces here.
            jimakuResult?.exceptionOrNull()?.let { throw it }
            kitsuResult.exceptionOrNull()?.let { throw it }
        }
        return results
    }

    fun searchJimaku(query: String): List<SubtitleHit> = guarded("jimaku") {
        val entries: JSONArray = JSONArray(get(
            url = "$jimakuBaseUrl/api/entries/search?query=${urlEncode(query)}",
            authHeader = jimakuApiKey?.takeIf { it.isNotBlank() },
        ))
        entries.entries()
            .take(MAX_ENTRIES_PER_SEARCH)
            .flatMap { entry ->
                val id = entry.optLong("id")
                if (id <= 0L) return@flatMap emptyList()
                val entryName = entry.stringOr("japanese_name", "english_name", "name")
                runCatching { jimakuFiles(id, entryName) }.getOrElse { emptyList() }
            }
    }

    /** Titles under the Japanese directory whose name matches [query]. */
    fun searchKitsunekko(query: String): List<SubtitleHit> = guarded("kitsunekko") {
        val listingUrl = kitsunekkoListingUrl()
        val html = get(url = listingUrl)
        val normalized = normalizeForSearch(query)
        htmlLinks(html)
            .mapNotNull { (href, rawText) ->
                if (href.isBlank() || isSortLink(href)) return@mapNotNull null
                val name = linkName(href, plainText(rawText))
                if (name.isBlank()) return@mapNotNull null
                if (!normalizeForSearch(name).contains(normalized)) return@mapNotNull null
                val url = resolveUrl(listingUrl, href)
                // The listing links to itself and to its own sort views; neither
                // is a title directory.
                if (url == listingUrl) return@mapNotNull null
                SubtitleHit(
                    source = "kitsunekko",
                    entryName = name,
                    fileName = name,
                    url = url,
                    isArchive = false,
                    language = "ja",
                )
            }
            .distinctBy { it.url }
            .sortedBy { it.entryName.lowercase() }
            .take(MAX_KITSUNEKKO_HITS)
    }

    /** Files of one Kitsunekko title directory, filtered to subtitle formats. */
    fun kitsunekkoFiles(hit: SubtitleHit): List<SubtitleHit> = guarded("kitsunekko") {
        val html = get(url = hit.url)
        htmlLinks(html)
            .mapNotNull { (href, rawText) ->
                if (href.isBlank() || isSortLink(href) || isDirLink(href)) return@mapNotNull null
                val name = plainText(rawText).ifBlank { href.substringAfterLast('/').trim() }
                if (!SUBTITLE_OR_ARCHIVE_NAME.containsMatchIn(name)) return@mapNotNull null
                SubtitleHit(
                    source = "kitsunekko",
                    entryName = hit.entryName,
                    fileName = name,
                    url = resolveUrl(hit.url, href),
                    isArchive = name.lowercase().endsWith(".zip"),
                    language = "ja",
                )
            }
            .distinctBy { it.url }
            .toList()
    }

    /** Streams [hit] into [directory] (created on demand) with a size cap. */
    fun download(hit: SubtitleHit, directory: File): DownloadedSubtitle {
        require(hit.url.startsWith("http")) { "URL subtitle tidak valid." }
        directory.mkdirs()
        val target = uniqueFile(directory, hit.fileName)
        try {
            val connection = open(hit.url, authHeader = jimakuAuthFor(hit))
            try {
                if (connection.responseCode !in 200..299) {
                    throw SubtitleWebException(CODE_HTTP, "Unduhan gagal: HTTP ${connection.responseCode}.")
                }
                val declared = connection.contentLengthLong
                if (declared > MAX_DOWNLOAD_BYTES) {
                    throw SubtitleWebException(CODE_TOO_LARGE, "Berkas subtitle terlalu besar (> ${MAX_DOWNLOAD_BYTES / (1 shl 20)} MB).")
                }
                connection.inputStream.use { input ->
                    target.outputStream().use { output ->
                        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                        var total = 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            total += read
                            if (total > MAX_DOWNLOAD_BYTES) {
                                throw SubtitleWebException(CODE_TOO_LARGE, "Berkas subtitle terlalu besar (> ${MAX_DOWNLOAD_BYTES / (1 shl 20)} MB).")
                            }
                            output.write(buffer, 0, read)
                        }
                        if (total == 0L) {
                            throw SubtitleWebException(CODE_BAD_RESPONSE, "Berkas subtitle kosong.")
                        }
                    }
                }
            } finally {
                connection.disconnect()
            }
        } catch (error: FileNotFoundException) {
            target.delete()
            throw SubtitleWebException(CODE_HTTP, "URL subtitle tidak ditemukan.")
        } catch (error: SocketTimeoutException) {
            target.delete()
            throw SubtitleWebException(CODE_TIMEOUT, "Koneksi habis waktu saat mengunduh subtitle.")
        } catch (error: UnknownHostException) {
            target.delete()
            throw SubtitleWebException(CODE_OFFLINE, "DNS gagal menghubungi '${hostOf(hit.url)}'; kemungkinan diblokir ISP atau offline.")
        } catch (error: IOException) {
            target.delete()
            throw SubtitleWebException(CODE_OFFLINE, "Jaringan gagal: ${error.message ?: "kesalahan IO"}.")
        } catch (error: Throwable) {
            target.delete()
            throw error
        }
        return DownloadedSubtitle(target, hit)
    }

    /** Extracts `.ass`/`.srt`/`.vtt` entries from a downloaded archive, deleting the zip. */
    fun extractSubtitles(archive: File, directory: File): List<File> {
        val extracted = mutableListOf<File>()
        try {
            java.util.zip.ZipInputStream(archive.inputStream().buffered()).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    val name = entry.name.substringAfterLast('/')
                    if (!entry.isDirectory && SUBTITLE_NAME.containsMatchIn(name)) {
                        val target = uniqueFile(directory, name)
                        target.outputStream().use { output -> zip.copyTo(output) }
                        extracted += target
                    }
                }
            }
        } finally {
            archive.delete()
        }
        if (extracted.isEmpty()) {
            throw SubtitleWebException(CODE_BAD_RESPONSE, "Arsip tidak berisi berkas .ass/.srt/.vtt.")
        }
        return extracted
    }

    private fun jimakuFiles(id: Long, entryName: String): List<SubtitleHit> {
        val files: JSONArray = JSONArray(get(
            url = "$jimakuBaseUrl/api/entries/$id/files",
            authHeader = jimakuApiKey?.takeIf { it.isNotBlank() },
        ))
        return files.entries()
            .mapNotNull { file ->
                val name = file.stringOr("name", "filename")
                val url = file.stringOr("url")
                if (name.isBlank() || url.isBlank() || name.lowercase().endsWith(".zip")) return@mapNotNull null
                if (!SUBTITLE_NAME.containsMatchIn(name)) return@mapNotNull null
                SubtitleHit(
                    source = "jimaku",
                    entryName = entryName,
                    fileName = name,
                    url = url,
                    isArchive = false,
                    language = "ja",
                )
            }
    }

    private fun jimakuAuthFor(hit: SubtitleHit): String? =
        jimakuApiKey?.takeIf { it.isNotBlank() && hit.source == "jimaku" }

    private fun kitsunekkoListingUrl(): String {
        val configured = kitsunekkoBaseUrl.trim().ifBlank { DEFAULT_KITSU_NEKKO_URL }
        if (configured.contains("dirlist.php", ignoreCase = true)) return configured
        return "${configured.trimEnd('/')}/dirlist.php?dir=${urlEncode(KITSUNEKKO_DIR)}"
    }

    private fun get(url: String, authHeader: String? = null): String {
        val connection = open(url, authHeader)
        try {
            return when (connection.responseCode) {
                in 200..299 -> http.readText(connection)
                401, 403 -> throw SubtitleWebException(CODE_AUTH, "Butuh API key Jimaku yang valid (atur di Pengaturan).")
                429 -> throw SubtitleWebException(CODE_HTTP, "Penyedia subtitle membatasi laju permintaan; coba lagi nanti.")
                else -> throw SubtitleWebException(CODE_HTTP, "Pencarian gagal: HTTP ${connection.responseCode}.")
            }
        } catch (error: SocketTimeoutException) {
            throw SubtitleWebException(CODE_TIMEOUT, "Koneksi habis waktu (timeout ${readTimeoutMs}ms) ke '${hostOf(url)}'.")
        } catch (error: UnknownHostException) {
            // DNS failure: either no connectivity or the ISP/DNS blocks the host —
            // name the host and say whether DoH could still see it, so the user can
            // tell an ISP block apart from being fully offline.
            val host = hostOf(url)
            val viaDoh = runCatching { dnsFallback.resolveOverHttpsOnly(host) }.getOrNull()
            throw SubtitleWebException(
                CODE_OFFLINE,
                if (viaDoh == null) {
                    "Host '$host' tidak bisa diresolving (DNS sistem gagal, DNS-over-HTTPS juga gagal). Periksa koneksi internet."
                } else {
                    "DNS ISP memblokir '$host' (DNS-over-HTTPS menemukan $viaDoh). Aktifkan DNS pribadi (private DNS) di Android atau pakai jaringan lain."
                },
            )
        } catch (error: IOException) {
            throw SubtitleWebException(CODE_OFFLINE, "Jaringan gagal ke '${hostOf(url)}': ${error.message ?: "kesalahan IO"}.")
        } finally {
            connection.disconnect()
        }
    }

    private fun open(url: String, authHeader: String?): HttpURLConnection {
        val headers = buildMap {
            put("Accept", "*/*")
            authHeader?.takeIf { it.isNotBlank() }?.let { put("Authorization", it) }
        }
        return http.open(url, headers = headers)
    }

    private inline fun <T> guarded(source: String, block: () -> T): T = try {
        block()
    } catch (error: SubtitleWebException) {
        throw error
    } catch (error: SocketTimeoutException) {
        throw SubtitleWebException(CODE_TIMEOUT, "Koneksi habis waktu (timeout) ke $source.")
    } catch (error: UnknownHostException) {
        throw SubtitleWebException(CODE_OFFLINE, "DNS gagal menghubungi $source (${error.message ?: "host tidak dikenal"}); kemungkinan diblokir ISP atau offline.")
    } catch (error: SecurityException) {
        throw SubtitleWebException(CODE_OFFLINE, "Akses jaringan ditolak sistem ke $source: ${error.message}.")
    } catch (error: IOException) {
        throw SubtitleWebException(CODE_OFFLINE, "Jaringan gagal ke $source: ${error.message ?: "kesalahan IO"}.")
    } catch (error: Throwable) {
        throw SubtitleWebException(CODE_BAD_RESPONSE, "Jawaban $source tidak bisa dibaca: ${error.message ?: "format tak dikenal"}.")
    }

    private fun JSONArray.entries(): List<org.json.JSONObject> = buildList {
        for (index in 0 until length()) add(getJSONObject(index))
    }

    private fun org.json.JSONObject.stringOr(vararg keys: String): String {
        for (key in keys) {
            val value = optString(key, "")
            if (value.isNotBlank()) return value
        }
        return ""
    }

    private fun urlEncode(value: String): String = java.net.URLEncoder.encode(value, Charsets.UTF_8.name())

    private fun hostOf(url: String): String = try {
        URL(url).host
    } catch (error: Exception) {
        url
    }

    /** Readable name of a directory link: anchor text first, else the decoded dir slug. */
    private fun linkName(href: String, anchorText: String): String {
        val anchor = anchorText.trim()
        if (anchor.isNotEmpty()) return anchor
        dirParamName(href)?.let { return it }
        return runCatching {
            java.net.URLDecoder.decode(href.trimEnd('/').substringAfterLast('/'), Charsets.UTF_8.name())
        }.getOrDefault(href.trimEnd('/').substringAfterLast('/')).trim()
    }

    /** Last path segment of the `dir=` query parameter, e.g. `Spy x Family Part 2`. */
    private fun dirParamName(href: String): String? {
        val raw = href.substringAfter("dir=", "").substringBefore('&')
        if (raw.isBlank()) return null
        val decoded = runCatching { java.net.URLDecoder.decode(raw, Charsets.UTF_8.name()) }.getOrDefault(raw)
        val trimmed = decoded.trim().trim('/')
        if (trimmed.isEmpty()) return null
        return trimmed.substringAfterLast('/').trim().takeIf { it.isNotBlank() }
    }

    private fun isSortLink(href: String): Boolean = href.contains("sort=", ignoreCase = true)

    private fun isDirLink(href: String): Boolean = href.contains("dirlist.php", ignoreCase = true)

    private fun normalizeForSearch(value: String): String =
        value.lowercase().filterNot { it.isWhitespace() }

    /** Anchors with nested markup (`<strong>Spy x Family</strong>`) and entities decoded. */
    private fun htmlLinks(html: String): List<Pair<String, String>> =
        HTML_LINK.findAll(html).map { match ->
            val href = match.groupValues[1].ifBlank { match.groupValues[2] }
            href to match.groupValues[3]
        }.toList()

    private fun plainText(raw: String): String {
        var text = TAG.replace(raw, " ")
        for ((entity, replacement) in ENTITIES) text = text.replace(entity, replacement)
        return text.replace(WHITESPACE_RUN, " ").trim()
    }

    companion object {
        const val CODE_OFFLINE = "SUBTITLE_OFFLINE"
        const val CODE_TIMEOUT = "SUBTITLE_TIMEOUT"
        const val CODE_HTTP = "SUBTITLE_HTTP"
        const val CODE_AUTH = "SUBTITLE_AUTH"
        const val CODE_BAD_RESPONSE = "SUBTITLE_BAD_RESPONSE"
        const val CODE_TOO_LARGE = "SUBTITLE_TOO_LARGE"
        const val USER_AGENT = "Hiyori/2.0 (Android; Japanese immersion player)"
        // Real-device finding (Galaxy A05s): Jimaku outages used to hang the search
        // for 30+s before falling through to Kitsunekko. Tight windows keep the
        // fallthrough fast while still absorbing slow mobile networks.
        const val DEFAULT_CONNECT_TIMEOUT_MS = 6_000
        const val DEFAULT_READ_TIMEOUT_MS = 10_000
        const val MAX_DOWNLOAD_BYTES: Long = 20L * 1024 * 1024
        private const val MAX_ENTRIES_PER_SEARCH = 5
        private const val MAX_KITSUNEKKO_HITS = 40
        const val DEFAULT_KITSU_NEKKO_URL = "https://kitsunekko.net/dirlist.php?dir=subtitles%2Fjapanese%2F"
        private const val KITSUNEKKO_DIR = "subtitles/japanese/"
        private val SUBTITLE_NAME = Regex("""\.(ass|srt|vtt)$""", RegexOption.IGNORE_CASE)
        /** Kitsunekko title pages also offer `.zip` packs, surfaced with `isArchive`. */
        private val SUBTITLE_OR_ARCHIVE_NAME = Regex("""\.(ass|srt|vtt|zip)$""", RegexOption.IGNORE_CASE)

        /**
         * Anchors on kitsunekko's dirlist pages. The label is usually wrapped in
         * `<strong>`, so a `[^<]*` body silently dropped every title (2 matches
         * out of 2611 links on the live page). DOT_MATCHES_ALL keeps multi-line
         * anchors, single-quoted hrefs are the sort/nav links.
         */
        private val HTML_LINK = Regex(
            """<a\s+[^>]*?href\s*=\s*(?:"([^"]*)"|'([^']*)')[^>]*>(.*?)</a>""",
            setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL),
        )
        private val TAG = Regex("""<[^>]*>""")
        private val WHITESPACE_RUN = Regex("""\s+""")

        /** `&amp;` last: decoding it first would turn `&amp;lt;` into a fake tag. */
        private val ENTITIES = listOf(
            "&nbsp;" to " ",
            "&lt;" to "<",
            "&gt;" to ">",
            "&quot;" to "\"",
            "&#39;" to "'",
            "&#039;" to "'",
            "&#x27;" to "'",
            "&amp;" to "&",
        )

        /** Shared pool behind parallel provider queries; daemon threads never block exit. */
        val DEFAULT_EXECUTOR: Executor = Executors.newFixedThreadPool(2) { runnable ->
            Thread(runnable, "hiyori-subtitle-search").apply { isDaemon = true }
        }

        /** Distinct file name inside [directory], never overwriting a previous download. */
        fun uniqueFile(directory: File, rawName: String): File {
            val safe = rawName.substringAfterLast('/').replace(Regex("""[\\:*?"<>|]"""), "_").ifBlank { "subtitle.ass" }
            var candidate = File(directory, safe)
            var index = 1
            val dot = safe.lastIndexOf('.')
            val base = if (dot > 0) safe.substring(0, dot) else safe
            val ext = if (dot > 0) safe.substring(dot) else ""
            while (candidate.exists()) {
                candidate = File(directory, "$base-${index++}$ext")
            }
            return candidate
        }

        /** Joins a possibly-relative href with the page URL it was found on. */
        fun resolveUrl(pageUrl: String, href: String): String = try {
            val trimmed = href.trim()
            val encoded = if (trimmed.startsWith("http://", true) || trimmed.startsWith("https://", true)) {
                trimmed
            } else {
                encodeRelative(trimmed)
            }
            URL(URL(pageUrl), encoded).toString()
        } catch (error: Exception) {
            href
        }

        /**
         * kitsunekko serves relative file hrefs with literal spaces and brackets
         * (`subtitles/japanese/Spy x Family Part 2 /A [jpn].srt`); HttpURLConnection
         * sends those raw and the server answers 400. Encode the path per segment
         * and leave the query (`dir=...` is already percent-encoded) alone.
         */
        private fun encodeRelative(href: String): String {
            val queryIndex = href.indexOf('?')
            val path = if (queryIndex >= 0) href.substring(0, queryIndex) else href
            val query = if (queryIndex >= 0) href.substring(queryIndex) else ""
            return path.split('/').joinToString("/") { encodeSegment(it) } + query
        }

        private fun encodeSegment(segment: String): String {
            if (segment.isEmpty()) return segment
            val out = StringBuilder(segment.length + 8)
            var index = 0
            while (index < segment.length) {
                val ch = segment[index]
                if (ch == '%' && index + 2 < segment.length &&
                    segment[index + 1].isHexDigit() && segment[index + 2].isHexDigit()
                ) {
                    out.append(segment, index, index + 3)
                    index += 3
                    continue
                }
                if (ch == ' ') {
                    out.append("%20")
                    index++
                    continue
                }
                if (ch.code < 0x80) {
                    if (ch.isLetterOrDigit() || ch in "-._~") out.append(ch) else out.append(percent(ch.code))
                    index++
                    continue
                }
                val codePoint = segment.codePointAt(index)
                val chunk = String(Character.toChars(codePoint))
                for (byte in chunk.toByteArray(Charsets.UTF_8)) out.append(percent(byte.toInt() and 0xFF))
                index += Character.charCount(codePoint)
            }
            return out.toString()
        }

        private fun percent(value: Int): String = "%" + value.toString(16).uppercase().padStart(2, '0')

        private fun Char.isHexDigit(): Boolean =
            this in '0'..'9' || this in 'a'..'f' || this in 'A'..'F'
    }
}
