package dev.rizurinn.hiyori.data

import org.json.JSONArray
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException

/** One downloadable subtitle file found online (`.ass`, `.srt`, `.vtt`, or an archive). */
data class SubtitleHit(
    val source: String,
    val entryName: String,
    val fileName: String,
    val url: String,
    val isArchive: Boolean,
    val language: String,
    val isDirectory: Boolean = false,
) {
    val isJapanese: Boolean get() = language.startsWith("ja")

    fun toPayload(): Map<String, Any?> = mapOf(
        "source" to source,
        "entryName" to entryName,
        "fileName" to fileName,
        "url" to url,
        "isArchive" to isArchive,
        "language" to language,
        "isDirectory" to isDirectory,
    )

    companion object {
        fun fromMap(map: Map<*, *>): SubtitleHit = SubtitleHit(
            source = map["source"]?.toString().orEmpty(),
            entryName = map["entryName"]?.toString().orEmpty(),
            fileName = map["fileName"]?.toString().orEmpty(),
            url = map["url"]?.toString().orEmpty(),
            isArchive = map["isArchive"] == true,
            language = map["language"]?.toString().orEmpty(),
            isDirectory = map["isDirectory"] == true,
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
 * API (BYOK header); [download] also serves the AJATT catalogue files.
 * Pure Kotlin + org.json, so the parsing paths run on the JVM in unit tests
 * against a loopback HTTP server.
 */
class SubtitleWebClient(
    private val jimakuApiKey: String? = null,
    private val connectTimeoutMs: Int = DEFAULT_CONNECT_TIMEOUT_MS,
    private val readTimeoutMs: Int = DEFAULT_READ_TIMEOUT_MS,
    private val jimakuBaseUrl: String = "https://jimaku.cc",
    private val dnsFallback: SubtitleDnsFallback = SubtitleDnsFallback(),
) {
    private val http = HiyoriHttp(connectTimeoutMs, readTimeoutMs, USER_AGENT)
    fun searchJimaku(query: String, episode: Int? = null): List<SubtitleHit> = guarded("jimaku") {
        val entries: JSONArray = JSONArray(get(
            url = "$jimakuBaseUrl/api/entries/search?query=${urlEncode(query)}",
            authHeader = jimakuApiKey?.takeIf { it.isNotBlank() },
        ))
        var failure: SubtitleWebException? = null
        val results = entries.entries()
            .take(MAX_ENTRIES_PER_SEARCH)
            .flatMap { entry ->
                val id = entry.optLong("id")
                if (id <= 0L) return@flatMap emptyList()
                val entryName = entry.stringOr("japanese_name", "english_name", "name")
                try {
                    jimakuFiles(id, entryName, episode)
                } catch (error: SubtitleWebException) {
                    if (error.code == CODE_AUTH || error.code == CODE_LIMIT) throw error
                    failure = error
                    emptyList()
                } catch (_: org.json.JSONException) {
                    // A malformed file list should not discard other matching entries.
                    emptyList()
                }
            }
        if (results.isEmpty()) failure?.let { throw it }
        results
    }

    /** Streams [hit] into [directory] (created on demand) with a size cap. */
    fun download(hit: SubtitleHit, directory: File): DownloadedSubtitle {
        require(!hit.isDirectory && (hit.url.startsWith("https://") || hit.url.startsWith("http://"))) { "URL subtitle tidak valid." }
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
            var bytes = 0L
            java.util.zip.ZipFile(archive).use { zip ->
                for (entry in zip.entries().asSequence()) {
                    val name = entry.name.substringAfterLast('/')
                    if (entry.isDirectory || !SUBTITLE_NAME.containsMatchIn(name)) continue
                    if (extracted.size >= 500) throw SubtitleWebException(CODE_TOO_LARGE, "Terlalu banyak episode.")
                    val target = uniqueFile(directory, name)
                    extracted += target
                    zip.getInputStream(entry).use { input ->
                        target.outputStream().use { output ->
                            val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                            while (true) {
                                val count = input.read(buffer)
                                if (count < 0) break
                                bytes += count
                                if (bytes > MAX_DOWNLOAD_BYTES) {
                                    throw SubtitleWebException(CODE_TOO_LARGE, "Isi ZIP melebihi 20 MB.")
                                }
                                output.write(buffer, 0, count)
                            }
                        }
                    }
                }
            }
        } catch (e: Exception) {
            extracted.forEach { it.delete() }
            throw e
        } finally {
            archive.delete()
        }
        if (extracted.isEmpty()) {
            throw SubtitleWebException(CODE_BAD_RESPONSE, "Arsip tidak berisi berkas .ass/.srt/.vtt.")
        }
        return extracted
    }

    private fun jimakuFiles(id: Long, entryName: String, episode: Int?): List<SubtitleHit> {
        val files: JSONArray = JSONArray(get(
            url = "$jimakuBaseUrl/api/entries/$id/files" + (episode?.let { "?episode=$it" } ?: ""),
            authHeader = jimakuApiKey?.takeIf { it.isNotBlank() },
        ))
        return files.entries()
            .mapNotNull { file ->
                val name = file.stringOr("name", "filename")
                val url = file.stringOr("url")
                if (url.isBlank() || !SUBTITLE_OR_ARCHIVE_NAME.containsMatchIn(name)) return@mapNotNull null
                SubtitleHit(
                    source = "jimaku",
                    entryName = entryName,
                    fileName = name,
                    url = url,
                    isArchive = name.endsWith(".zip", ignoreCase = true),
                    language = "ja",
                )
            }
    }

    private fun jimakuAuthFor(hit: SubtitleHit): String? =
        jimakuApiKey?.takeIf {
            if (hit.source != "jimaku" || it.isBlank()) return@takeIf false
            val origin = URL(jimakuBaseUrl)
            val target = URL(hit.url)
            target.protocol == origin.protocol && target.host.equals(origin.host, true) && target.port == origin.port
        }

    private fun get(url: String, authHeader: String? = null): String {
        val connection = open(url, authHeader)
        try {
            return when (connection.responseCode) {
                in 200..299 -> http.readText(connection)
                401, 403 -> if (authHeader != null) {
                    throw SubtitleWebException(CODE_AUTH, "Kunci Jimaku ditolak. Periksa Pengaturan.")
                } else throw SubtitleWebException(CODE_HTTP, "Akses ditolak (HTTP ${connection.responseCode}).")
                429 -> throw SubtitleWebException(CODE_LIMIT, "Batas permintaan (429). Coba lagi nanti.")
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
        return http.open(url, headers = headers).apply {
            if (authHeader != null) instanceFollowRedirects = false
        }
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

    companion object {
        const val CODE_OFFLINE = "SUBTITLE_OFFLINE"
        const val CODE_TIMEOUT = "SUBTITLE_TIMEOUT"
        const val CODE_HTTP = "SUBTITLE_HTTP"
        const val CODE_LIMIT = "SUBTITLE_LIMIT"
        const val CODE_AUTH = "SUBTITLE_AUTH"
        const val CODE_BAD_RESPONSE = "SUBTITLE_BAD_RESPONSE"
        const val CODE_TOO_LARGE = "SUBTITLE_TOO_LARGE"
        const val USER_AGENT = "Hiyori/2.0 (Android; Japanese immersion player)"
        // Real-device finding (Galaxy A05s): Jimaku outages used to hang the search
        // for 30+s. Tight windows fail fast while still absorbing slow mobile networks.
        const val DEFAULT_CONNECT_TIMEOUT_MS = 6_000
        const val DEFAULT_READ_TIMEOUT_MS = 10_000
        const val MAX_DOWNLOAD_BYTES: Long = 20L * 1024 * 1024
        private const val MAX_ENTRIES_PER_SEARCH = 5
        private val SUBTITLE_NAME = Regex("""\.(ass|ssa|srt|vtt)$""", RegexOption.IGNORE_CASE)
        /** Season packs arrive as `.zip`, surfaced with `isArchive`. */
        private val SUBTITLE_OR_ARCHIVE_NAME = Regex("""\.(ass|ssa|srt|vtt|zip)$""", RegexOption.IGNORE_CASE)

        /** Distinct file name inside [directory], never overwriting a previous download. */
        fun uniqueFile(directory: File, rawName: String): File {
            val safe = rawName.substringAfterLast('/').replace(Regex("""[\\:*?"<>|]"""), "_").ifBlank { "subtitle.ass" }
            val leaf = if (safe.toByteArray().size <= 210) safe else safe.take(45) + "." + safe.substringAfterLast('.').take(4)
            var candidate = File(directory, leaf)
            var index = 1
            val dot = leaf.lastIndexOf('.')
            val base = if (dot > 0) leaf.substring(0, dot) else leaf
            val ext = if (dot > 0) leaf.substring(dot) else ""
            while (candidate.exists()) {
                candidate = File(directory, "$base-${index++}$ext")
            }
            return candidate
        }
    }
}
