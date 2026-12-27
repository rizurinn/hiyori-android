package dev.rizurinn.hiyori.data.scan

import dev.rizurinn.hiyori.data.MediaSource
import org.json.JSONArray
import org.json.JSONObject

/** Where videos are looked for and which ones stay out of the library. */
data class ScanSettings(
    val gallery: Boolean = false,
    /** SAF tree URIs. */
    val folders: List<String> = emptyList(),
    val minDurationMs: Long = 60_000L,
    /** Folder paths in the [ScannedVideo.path] form. */
    val excludedFolders: List<String> = emptyList(),
    val keywords: List<String> = emptyList(),
) {
    val enabled: Boolean get() = gallery || folders.isNotEmpty()

    fun excludesFolder(path: String): Boolean = excludedFolders.any {
        path.equals(it, ignoreCase = true) || path.startsWith(it.trimEnd('/') + if (it.endsWith(':')) "" else "/", ignoreCase = true)
    }

    /** A video whose length could not be read is kept: a hidden episode is worse than a stray clip. */
    fun allows(video: ScannedVideo): Boolean =
        (gallery || !video.gallery) &&
            (video.durationMs <= 0L || video.durationMs >= minDurationMs) &&
            keywords.none { video.name.contains(it, ignoreCase = true) } &&
            !excludesFolder(video.path)

    fun toJson(): String = JSONObject()
        .put("gallery", gallery)
        .put("folders", JSONArray(folders))
        .put("minDurationMs", minDurationMs)
        .put("excludedFolders", JSONArray(excludedFolders))
        .put("keywords", JSONArray(keywords))
        .toString()

    companion object {
        fun fromJson(text: String?): ScanSettings {
            val json = runCatching { JSONObject(text.orEmpty()) }.getOrNull() ?: return ScanSettings()
            fun strings(name: String): List<String> = json.optJSONArray(name)?.let { array ->
                (0 until array.length()).map { array.optString(it).trim() }.filter(String::isNotEmpty).distinct()
            }.orEmpty()
            return ScanSettings(
                gallery = json.optBoolean("gallery"),
                folders = strings("folders"),
                minDurationMs = json.optLong("minDurationMs", 60_000L).coerceAtLeast(0L),
                excludedFolders = strings("excludedFolders"),
                keywords = strings("keywords"),
            )
        }
    }
}

data class ScannedVideo(
    val uri: String,
    val name: String,
    /** Volume and path as the storage picker writes them: `primary:Anime/Show/01.mkv`. */
    val path: String,
    val sizeBytes: Long = 0L,
    val durationMs: Long = 0L,
    val gallery: Boolean = false,
    val subtitleUri: String? = null,
    val subtitleName: String? = null,
) {
    val folder: String get() = path.substringBeforeLast('/', "").substringAfter(':').substringAfterLast('/')

    fun toJson(): JSONObject = JSONObject()
        .put("uri", uri).put("name", name).put("path", path).put("size", sizeBytes).put("duration", durationMs)
        .put("gallery", gallery).putOpt("subtitleUri", subtitleUri).putOpt("subtitleName", subtitleName)

    companion object {
        fun fromJson(json: JSONObject) = ScannedVideo(
            uri = json.getString("uri"),
            name = json.getString("name"),
            path = json.getString("path"),
            sizeBytes = json.optLong("size"),
            durationMs = json.optLong("duration"),
            gallery = json.optBoolean("gallery"),
            subtitleUri = json.optString("subtitleUri").ifEmpty { null },
            subtitleName = json.optString("subtitleName").ifEmpty { null },
        )
    }
}

object ScanLibrary {
    private val videoExtensions = setOf("mkv", "mp4", "m4v", "webm", "avi", "mov", "m2ts", "wmv", "flv", "ogm")

    /**
     * Android calls every `.ts` and `.mts` file an MPEG transport stream, TypeScript sources and `.d.ts`
     * files included. A recording is never smaller than a megabyte, source code never that large.
     */
    fun isVideo(name: String, mime: String, sizeBytes: Long): Boolean =
        when (val extension = name.substringAfterLast('.', "").lowercase()) {
            "ts", "mts" -> sizeBytes >= 1_000_000L && !name.endsWith(".d.ts", ignoreCase = true)
            else -> mime.startsWith("video/") || extension in videoExtensions
        }

    /** The same file reached through a folder and through the gallery is listed once; the first one wins. */
    fun distinct(videos: List<ScannedVideo>): List<ScannedVideo> =
        videos.distinctBy { if (it.sizeBytes > 0) "${it.name.lowercase()}|${it.sizeBytes}" else it.uri }

    class Reconciled(val videos: List<ScannedVideo>, val relinks: Map<String, ScannedVideo>)

    /**
     * Joins scan results with entries the learner opened before. [sizeOf] gives the size behind an old
     * entry (0 when unknown), or null when it can no longer be read.
     *
     * A readable entry keeps its URI. An unreadable one (restored backup, revoked permission) moves to
     * the scanned file of the same name and length. The name alone is not enough: every series has an
     * "01.mkv", and a deleted episode must not hand its subtitle and position to another one.
     */
    fun reconcile(
        found: List<ScannedVideo>,
        history: List<MediaSource>,
        sizeOf: (String) -> Long?,
    ): Reconciled {
        val videos = found.toMutableList()
        val relinks = LinkedHashMap<String, ScannedVideo>()
        val known = found.mapTo(HashSet()) { it.uri }
        val opened = history.mapTo(HashSet()) { it.uri }
        val byName = found.groupBy { it.name.lowercase() }
        for (source in history) {
            if (source.uri in known) continue
            val same = byName[source.title.lowercase()] ?: continue
            val size = sizeOf(source.uri)
            if (size == null) {
                same.singleOrNull { sameLength(it.durationMs, source.durationMs) }
                    ?.takeIf { it !in relinks.values && it.uri !in opened }
                    ?.let { relinks[source.uri] = it }
            } else if (size > 0) {
                val index = videos.indexOfFirst { it in same && it.sizeBytes == size }
                if (index >= 0) videos[index] = videos[index].copy(uri = source.uri)
            }
        }
        return Reconciled(videos, relinks)
    }

    private fun sameLength(a: Long, b: Long): Boolean = a > 0L && b > 0L && kotlin.math.abs(a - b) <= 1_000L

    private val digits = Regex("""\d+""")

    /** Episode 2 before episode 10. */
    fun naturalKey(path: String): String =
        digits.replace(path.lowercase()) { it.value.trimStart('0').padStart(12, '0') }

    /** Maps `raw:/storage/…`, `home:` and plain file paths to the `volume:path` form. */
    fun normalizePath(documentId: String): String {
        val raw = documentId.removePrefix("raw:")
        return when {
            raw.startsWith("/storage/emulated/0") -> "primary:" + raw.removePrefix("/storage/emulated/0").trimStart('/')
            raw.startsWith("/storage/") -> raw.removePrefix("/storage/").let { it.substringBefore('/') + ":" + it.substringAfter('/', "") }
            raw.startsWith("home:") -> "primary:Documents/" + raw.removePrefix("home:")
            else -> raw
        }.trimEnd('/')
    }
}
