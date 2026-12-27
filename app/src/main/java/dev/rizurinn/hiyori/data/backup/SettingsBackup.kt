package dev.rizurinn.hiyori.data.backup

import dev.rizurinn.hiyori.data.AiTranslationClient.AiProfile
import dev.rizurinn.hiyori.data.MediaSourceStore
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Preferences as plain JSON. Only the keys listed here travel, each with its own type, so an edited or
 * damaged backup cannot leave a value behind that crashes the next start.
 */
object SettingsBackup {
    private enum class Type { BOOLEAN, LONG, FLOAT, STRING }

    private const val PROFILES = "ai_profiles"
    private const val JIMAKU_KEY = "jimaku_api_key"
    private const val SOURCES = "media_sources"
    private const val LEGACY_CARDS = "mining_cards"
    private const val POSITION = "position_"
    private const val SCAN = "scan_settings"

    private val types: Map<String, Type> = buildMap {
        listOf(
            "pause_on_lookup", "furigana_visible", "pitch_visible", "hide_known_readings", "subtitle_blur",
            "ai_auto_translate", "subtitle_enabled_ajatt", "subtitle_enabled_jimaku",
        ).forEach { put(it, Type.BOOLEAN) }
        listOf("subtitle_offset_ms", "seek_interval_ms").forEach { put(it, Type.LONG) }
        listOf(
            "subtitle_scale", "subtitle_bottom_padding", "playback_speed", "player_volume", "reader_font_scale", "ruby_scale",
        ).forEach { put(it, Type.FLOAT) }
        listOf(
            "study_language", "theme_mode", "anki_mapping", "subtitle_languages", "subtitle_placement",
            "ai_target_language", SCAN, SOURCES, LEGACY_CARDS, JIMAKU_KEY,
        ).forEach { put(it, Type.STRING) }
    }

    private fun typeOf(key: String): Type? = types[key] ?: Type.LONG.takeIf { key.startsWith(POSITION) }

    /** [profiles] come separately because an old single-platform setup lives in other preferences. */
    fun encode(preferences: Map<String, *>, profiles: List<AiProfile>, includeKeys: Boolean): JSONObject {
        val json = JSONObject()
        for ((key, value) in preferences) {
            if (value == null || typeOf(key) == null || (key == JIMAKU_KEY && !includeKeys)) continue
            json.put(key, value)
        }
        val list = JSONArray()
        profiles.filter { it.model.isNotBlank() }.forEach { list.put(it.copy(apiKey = if (includeKeys) it.apiKey else "").toJson()) }
        return json.put(PROFILES, list)
    }

    /** The values to write over [current]. Keys, positions and library entries already here are kept. */
    fun decode(
        json: JSONObject,
        current: Map<String, *>,
        currentProfiles: List<AiProfile>,
        subtitleDirectory: File,
    ): Map<String, Any> {
        val values = LinkedHashMap<String, Any>()
        for (key in json.keys()) {
            val raw = json.get(key)
            when (typeOf(key)) {
                Type.BOOLEAN -> (raw as? Boolean)?.let { values[key] = it }
                Type.LONG -> (raw as? Number)?.let { values[key] = it.toLong() }
                Type.FLOAT -> (raw as? Number)?.let { values[key] = it.toFloat() }
                Type.STRING -> (raw as? String)?.takeIf { it.isNotBlank() }?.let { values[key] = it }
                null -> Unit
            }
        }
        values.keys.removeAll { it.startsWith(POSITION) && (current[it] as? Long ?: 0L) > 0L }
        // Folder permissions do not travel, so folders already chosen here are worth more than old ones.
        if (SCAN in current) values.remove(SCAN)
        if ((current[LEGACY_CARDS] as? String).orEmpty().length > 2) values.remove(LEGACY_CARDS)
        (values[SOURCES] as? String)?.let { text ->
            val here = MediaSourceStore.decode(current[SOURCES] as? String)
            val restored = MediaSourceStore.decode(text).filter { source -> here.none { it.uri == source.uri } }.map { source ->
                val file = source.subtitlePath?.let { File(subtitleDirectory, File(it).name) } ?: return@map source
                source.copy(
                    subtitlePath = file.path,
                    subtitleUri = source.subtitleUri?.takeUnless { it.startsWith("file:") } ?: "file://${file.path}",
                )
            }
            values[SOURCES] = MediaSourceStore.encode(MediaSourceStore.merge(here, restored))
        }
        json.optJSONArray(PROFILES)?.let { list ->
            val here = currentProfiles.filter { it.isConfigured }
            val restored = (0 until list.length()).mapNotNull { list.optJSONObject(it) }.map(AiProfile::fromJson)
                .filter { profile -> profile.model.isNotBlank() && here.none { it.id == profile.id } }
                // Saving any platform later is refused while an enabled one has no key.
                .map { it.copy(enabled = it.enabled && it.isConfigured) }
            if (restored.isNotEmpty()) {
                values[PROFILES] = JSONArray().also { array -> (here + restored).forEach { array.put(it.toJson()) } }.toString()
            }
        }
        return values
    }
}
