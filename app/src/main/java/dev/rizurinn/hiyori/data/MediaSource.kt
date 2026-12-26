package dev.rizurinn.hiyori.data

import org.json.JSONArray
import org.json.JSONObject

/** A video the learner has opened, kept so the library can reopen it later. */
data class MediaSource(
    val uri: String,
    val title: String,
    val subtitleName: String? = null,
    val subtitleUri: String? = null,
    val subtitlePath: String? = null,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val updatedAt: Long = 0L,
) {
    val progress: Float
        get() = if (durationMs > 0L) {
            (positionMs.toFloat() / durationMs).coerceIn(0f, 1f)
        } else {
            0f
        }

    val hasSubtitle: Boolean get() = !sanitizeSubtitleName(subtitleName).isNullOrBlank()

    fun toPayload(): Map<String, Any?> = mapOf(
        "uri" to uri,
        "title" to title,
        "subtitleName" to sanitizeSubtitleName(subtitleName),
        "subtitleUri" to sanitizeSubtitleName(subtitleUri),
        "subtitlePath" to sanitizeSubtitleName(subtitlePath),
        "positionMs" to positionMs,
        "durationMs" to durationMs,
        "progress" to progress.toDouble(),
        "hasSubtitle" to hasSubtitle,
        "updatedAt" to updatedAt,
    )

    fun toJson(): JSONObject = JSONObject()
        .put("uri", uri)
        .put("title", title)
        .put("subtitleName", subtitleName ?: JSONObject.NULL)
        .put("subtitleUri", subtitleUri ?: JSONObject.NULL)
        .put("subtitlePath", subtitlePath ?: JSONObject.NULL)
        .put("positionMs", positionMs)
        .put("durationMs", durationMs)
        .put("updatedAt", updatedAt)
}

/**
 * A subtitle reference counts as "attached" only when it names a real file.
 * `JSONObject.optString` hands back the literal string `"null"` for JSON nulls
 * (the on-device "Video + subtitle · null" bug), so that value — and blank —
 * mean no subtitle attached.
 */
fun sanitizeSubtitleName(value: String?): String? = value
    ?.trim()
    ?.takeIf { it.isNotEmpty() && !it.equals("null", ignoreCase = true) }

/**
 * JSON codec and list edits for the persisted library. Deliberately free of
 * Android APIs so the behaviour is covered by plain JVM unit tests.
 */
object MediaSourceStore {
    const val MAX_SOURCES = 60

    fun encode(sources: List<MediaSource>): String {
        val array = JSONArray()
        sources.forEach { array.put(it.toJson()) }
        return array.toString()
    }

    fun decode(text: String?): List<MediaSource> {
        if (text.isNullOrBlank()) return emptyList()
        val array = runCatching { JSONArray(text) }.getOrNull() ?: return emptyList()
        val sources = mutableListOf<MediaSource>()
        for (index in 0 until array.length()) {
            val item = array.optJSONObject(index) ?: continue
            val uri = item.optString("uri").takeIf { it.isNotBlank() } ?: continue
            sources += MediaSource(
                uri = uri,
                title = item.optString("title").takeIf { it.isNotBlank() }
                    ?: uri.substringAfterLast('/'),
                subtitleName = sanitizeSubtitleName(item.optString("subtitleName")),
                subtitleUri = sanitizeSubtitleName(item.optString("subtitleUri")),
                subtitlePath = sanitizeSubtitleName(item.optString("subtitlePath")),
                positionMs = item.optLong("positionMs").coerceAtLeast(0L),
                durationMs = item.optLong("durationMs").coerceAtLeast(0L),
                updatedAt = item.optLong("updatedAt").coerceAtLeast(0L),
            )
        }
        return normalize(sources)
    }

    fun upsert(sources: List<MediaSource>, source: MediaSource): List<MediaSource> =
        normalize(listOf(source) + sources.filterNot { it.uri == source.uri })

    fun touch(
        sources: List<MediaSource>,
        uri: String,
        positionMs: Long,
        durationMs: Long,
        now: Long,
    ): List<MediaSource> {
        val existing = sources.firstOrNull { it.uri == uri } ?: return sources
        val updated = existing.copy(
            positionMs = positionMs.coerceAtLeast(0L),
            durationMs = if (durationMs > 0L) durationMs else existing.durationMs,
            updatedAt = now,
        )
        return normalize(listOf(updated) + sources.filterNot { it.uri == uri })
    }

    fun attachSubtitle(
        sources: List<MediaSource>,
        uri: String,
        subtitleName: String?,
        now: Long,
        subtitleUri: String? = null,
        subtitlePath: String? = null,
    ): List<MediaSource> {
        val existing = sources.firstOrNull { it.uri == uri } ?: return sources
        val cleanName = sanitizeSubtitleName(subtitleName)
        val cleanUri = sanitizeSubtitleName(subtitleUri)
        val cleanPath = sanitizeSubtitleName(subtitlePath)
        if (existing.subtitleName == cleanName &&
            existing.subtitleUri == cleanUri &&
            existing.subtitlePath == cleanPath
        ) {
            return sources
        }
        val updated = existing.copy(
            subtitleName = cleanName,
            subtitleUri = cleanUri,
            subtitlePath = cleanPath,
            updatedAt = now,
        )
        return normalize(listOf(updated) + sources.filterNot { it.uri == uri })
    }

    fun remove(sources: List<MediaSource>, uri: String): List<MediaSource> =
        sources.filterNot { it.uri == uri }

    /** Points an entry at another file; subtitle, position and place in the list stay. */
    fun move(sources: List<MediaSource>, from: String, to: String, title: String): List<MediaSource> {
        val old = sources.firstOrNull { it.uri == from } ?: return sources
        return normalize(sources.filterNot { it.uri == from || it.uri == to } + old.copy(uri = to, title = title))
    }

    fun merge(sources: List<MediaSource>, added: List<MediaSource>): List<MediaSource> = normalize(sources + added)

    private fun normalize(sources: List<MediaSource>): List<MediaSource> =
        sources.sortedByDescending { it.updatedAt }.take(MAX_SOURCES)
}
