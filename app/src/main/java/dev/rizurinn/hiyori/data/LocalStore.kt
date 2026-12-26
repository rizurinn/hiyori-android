package dev.rizurinn.hiyori.data

import android.content.Context
import android.net.Uri
import dev.rizurinn.hiyori.data.backup.SettingsBackup
import dev.rizurinn.hiyori.data.scan.ScanSettings
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Small local-first store for the alpha. It keeps settings, cards, and playback
 * positions without introducing a migration-sensitive database before the models settle.
 * Room will replace this implementation when media-library persistence lands.
 */
class LocalStore(context: Context) {
    private val preferences = context.getSharedPreferences("hiyori_local_store", Context.MODE_PRIVATE)

    fun loadLanguage(): StudyLanguage = runCatching {
        StudyLanguage.valueOf(preferences.getString(KEY_LANGUAGE, StudyLanguage.JAPANESE.name).orEmpty())
    }.getOrDefault(StudyLanguage.JAPANESE)

    fun saveLanguage(language: StudyLanguage) {
        preferences.edit().putString(KEY_LANGUAGE, language.name).apply()
    }

    fun loadPauseOnLookup(): Boolean = preferences.getBoolean(KEY_PAUSE_ON_LOOKUP, true)

    fun savePauseOnLookup(enabled: Boolean) {
        preferences.edit().putBoolean(KEY_PAUSE_ON_LOOKUP, enabled).apply()
    }

    fun loadSubtitleOffsetMs(): Long = preferences.getLong(KEY_SUBTITLE_OFFSET, 0L)

    fun saveSubtitleOffsetMs(offsetMs: Long) {
        preferences.edit().putLong(KEY_SUBTITLE_OFFSET, offsetMs).apply()
    }

    fun loadSubtitleScale(): Float = preferences.getFloat(KEY_SUBTITLE_SCALE, 1f).coerceIn(0.75f, 2f)

    fun saveSubtitleScale(scale: Float) {
        preferences.edit().putFloat(KEY_SUBTITLE_SCALE, scale.coerceIn(0.75f, 2f)).apply()
    }

    fun loadSubtitleBottomPadding(): Float =
        preferences.getFloat(KEY_SUBTITLE_BOTTOM_PADDING, 0.08f).coerceIn(0.02f, 0.45f)

    fun saveSubtitleBottomPadding(padding: Float) {
        preferences.edit().putFloat(KEY_SUBTITLE_BOTTOM_PADDING, padding.coerceIn(0.02f, 0.45f)).apply()
    }

    fun loadPlaybackSpeed(): Float = preferences.getFloat(KEY_PLAYBACK_SPEED, 1f).coerceIn(0.25f, 3f)

    fun savePlaybackSpeed(speed: Float) {
        preferences.edit().putFloat(KEY_PLAYBACK_SPEED, speed.coerceIn(0.25f, 3f)).apply()
    }

    fun loadPlayerVolume(): Float = preferences.getFloat(KEY_PLAYER_VOLUME, 1f).coerceIn(0f, 1f)

    fun savePlayerVolume(volume: Float) {
        preferences.edit().putFloat(KEY_PLAYER_VOLUME, volume.coerceIn(0f, 1f)).apply()
    }

    fun loadSeekIntervalMs(): Long = preferences.getLong(KEY_SEEK_INTERVAL, 10_000L).coerceIn(5_000L, 30_000L)

    fun saveSeekIntervalMs(intervalMs: Long) {
        preferences.edit().putLong(KEY_SEEK_INTERVAL, intervalMs.coerceIn(5_000L, 30_000L)).apply()
    }

    fun loadCards(): List<MiningCard> = runCatching {
        val array = JSONArray(preferences.getString(KEY_CARDS, "[]"))
        buildList {
            for (index in 0 until array.length()) {
                val item = array.getJSONObject(index)
                add(
                    MiningCard(
                        expression = item.getString("expression"),
                        reading = item.optString("reading"),
                        meaning = item.optString("meaning"),
                        sentence = item.optString("sentence"),
                        language = StudyLanguage.valueOf(item.getString("language")),
                        sourceTitle = item.optString("sourceTitle"),
                        timestampMs = item.optLong("timestampMs"),
                    ),
                )
            }
        }
    }.getOrDefault(emptyList())

    fun saveCards(cards: List<MiningCard>) {
        val array = JSONArray(CardExport.fromJson(CardExport.toJson(cards)).map { card ->
            JSONObject()
                .put("expression", card.expression)
                .put("reading", card.reading)
                .put("meaning", card.meaning)
                .put("sentence", card.sentence)
                .put("language", card.language.name)
                .put("sourceTitle", card.sourceTitle)
                .put("timestampMs", card.timestampMs)
        })
        preferences.edit().putString(KEY_CARDS, array.toString()).apply()
    }

    /** Raw legacy cards JSON, used once by the M4 vocabulary migration. */
    fun rawLegacyCardsJson(): String? = preferences.getString(KEY_CARDS, null)

    fun loadReaderFontScale(): Float =
        preferences.getFloat(KEY_READER_FONT_SCALE, 1f).coerceIn(0.85f, 1.6f)

    fun saveReaderFontScale(scale: Float) {
        preferences.edit().putFloat(KEY_READER_FONT_SCALE, scale.coerceIn(0.85f, 1.6f)).apply()
    }

    fun loadRubyScale(): Float =
        preferences.getFloat(KEY_RUBY_SCALE, 0.68f).coerceIn(0.5f, 0.9f)

    fun saveRubyScale(scale: Float) {
        preferences.edit().putFloat(KEY_RUBY_SCALE, scale.coerceIn(0.5f, 0.9f)).apply()
    }

    fun loadFuriganaVisible(): Boolean = preferences.getBoolean(KEY_FURIGANA_VISIBLE, true)

    fun saveFuriganaVisible(visible: Boolean) {
        preferences.edit().putBoolean(KEY_FURIGANA_VISIBLE, visible).apply()
    }

    fun loadPitchVisible(): Boolean = preferences.getBoolean(KEY_PITCH_VISIBLE, true)

    fun savePitchVisible(visible: Boolean) {
        preferences.edit().putBoolean(KEY_PITCH_VISIBLE, visible).apply()
    }

    /** Words marked known show no reading aids in the transcript. */
    fun loadHideKnownReadings(): Boolean = preferences.getBoolean("hide_known_readings", true)

    fun saveHideKnownReadings(enabled: Boolean) {
        preferences.edit().putBoolean("hide_known_readings", enabled).apply()
    }

    fun loadScanSettings(): ScanSettings = ScanSettings.fromJson(preferences.getString("scan_settings", null))

    fun saveScanSettings(settings: ScanSettings) {
        preferences.edit().putString("scan_settings", settings.toJson()).apply()
    }

    /** Paths of scanned videos the learner took out of the library. */
    fun loadHiddenVideos(): Set<String> = preferences.getStringSet("scan_hidden", null).orEmpty()

    fun saveHiddenVideos(paths: Set<String>) {
        preferences.edit().putStringSet("scan_hidden", paths).apply()
    }

    fun exportSettings(includeKeys: Boolean): JSONObject =
        SettingsBackup.encode(preferences.all, loadAiProfiles(), includeKeys)

    /** Returns true when a restored AI platform still needs its API key. */
    fun importSettings(json: JSONObject, subtitles: File): Boolean {
        val values = SettingsBackup.decode(json, preferences.all, loadAiProfiles(), subtitles)
        preferences.edit().apply {
            for ((key, value) in values) when (value) {
                is Boolean -> putBoolean(key, value)
                is Long -> putLong(key, value)
                is Float -> putFloat(key, value)
                is String -> putString(key, value)
            }
        }.apply()
        return loadAiProfiles().any { it.model.isNotBlank() && !it.isConfigured }
    }

    fun loadThemeMode(): String = preferences.getString(KEY_THEME_MODE, "system").orEmpty()

    fun saveThemeMode(mode: String) {
        preferences.edit().putString(KEY_THEME_MODE, mode).apply()
    }

    fun loadAnkiMappingJson(): String? = preferences.getString(KEY_ANKI_MAPPING, null)

    fun saveAnkiMappingJson(json: String?) {
        preferences.edit().putString(KEY_ANKI_MAPPING, json).apply()
    }

    fun loadPlaybackPosition(uri: Uri): Long = preferences.getLong(positionKey(uri), 0L)

    fun savePlaybackPosition(uri: Uri, positionMs: Long) {
        preferences.edit().putLong(positionKey(uri), positionMs.coerceAtLeast(0L)).apply()
    }

    fun loadSources(): List<MediaSource> = MediaSourceStore.decode(preferences.getString(KEY_SOURCES, null))

    fun loadSource(uri: String): MediaSource? = loadSources().firstOrNull { it.uri == uri }

    fun recordSource(uri: Uri, title: String, subtitleName: String? = null) {
        val sources = loadSources()
        val existing = sources.firstOrNull { it.uri == uri.toString() }
        saveSources(
            MediaSourceStore.upsert(
                sources,
                MediaSource(
                    uri = uri.toString(),
                    title = title.ifBlank { existing?.title ?: uri.lastPathSegment.orEmpty() },
                    subtitleName = subtitleName ?: existing?.subtitleName,
                    subtitleUri = existing?.subtitleUri,
                    subtitlePath = existing?.subtitlePath,
                    positionMs = loadPlaybackPosition(uri),
                    durationMs = existing?.durationMs ?: 0L,
                    updatedAt = System.currentTimeMillis(),
                ),
            ),
        )
    }

    fun recordSourceProgress(uri: Uri, positionMs: Long, durationMs: Long = 0L) {
        saveSources(
            MediaSourceStore.touch(
                loadSources(),
                uri.toString(),
                positionMs,
                durationMs,
                System.currentTimeMillis(),
            ),
        )
    }

    fun recordSourceSubtitle(
        uri: Uri,
        subtitleName: String?,
        subtitleUri: String? = null,
        subtitlePath: String? = null,
    ) {
        saveSources(
            MediaSourceStore.attachSubtitle(
                loadSources(),
                uri.toString(),
                subtitleName,
                System.currentTimeMillis(),
                subtitleUri = subtitleUri,
                subtitlePath = subtitlePath,
            ),
        )
    }

    /** The same video at another address: position and subtitle move along. */
    fun moveSource(from: String, to: String, title: String) {
        val position = loadPlaybackPosition(Uri.parse(from))
        if (position > 0L && loadPlaybackPosition(Uri.parse(to)) == 0L) savePlaybackPosition(Uri.parse(to), position)
        saveSources(MediaSourceStore.move(loadSources(), from, to, title))
    }

    fun removeSource(uri: String) {
        saveSources(MediaSourceStore.remove(loadSources(), uri))
    }

    fun subtitleSourceEnabled(source: String): Boolean =
        preferences.getBoolean("subtitle_enabled_$source", true)

    fun saveSubtitleSourceEnabled(source: String, enabled: Boolean) {
        preferences.edit().putBoolean("subtitle_enabled_$source", enabled).apply()
    }

    /** Optional Jimaku API key (BYOK) used by the online subtitle search. */
    fun loadJimakuApiKey(): String? = preferences.getString(KEY_JIMAKU_API_KEY, null)

    fun saveJimakuApiKey(value: String?) {
        preferences.edit().putString(KEY_JIMAKU_API_KEY, value?.takeIf { it.isNotBlank() }).apply()
    }

    /** BYOK AI assistant settings (provider, key, model, endpoint, target language). */
    fun loadAiConfig(): AiTranslationClient.AiConfig = AiTranslationClient.AiConfig(
        provider = preferences.getString(KEY_AI_PROVIDER, null)
            ?: AiTranslationClient.PROVIDER_GEMINI,
        apiKey = preferences.getString(KEY_AI_API_KEY, null).orEmpty(),
        model = preferences.getString(KEY_AI_MODEL, null).orEmpty(),
        targetLanguage = preferences.getString(KEY_AI_TARGET_LANGUAGE, null) ?: "Bahasa Indonesia",
        endpoint = preferences.getString(KEY_AI_ENDPOINT, null).orEmpty(),
    )

    fun saveAiConfig(value: AiTranslationClient.AiConfig) {
        preferences.edit()
            .putString(KEY_AI_PROVIDER, value.provider)
            .putString(KEY_AI_API_KEY, value.apiKey.takeIf { it.isNotBlank() })
            .putString(KEY_AI_MODEL, value.model.takeIf { it.isNotBlank() })
            .putString(KEY_AI_TARGET_LANGUAGE, value.targetLanguage.ifBlank { "Bahasa Indonesia" })
            .putString(KEY_AI_ENDPOINT, value.endpoint.takeIf { it.isNotBlank() })
            .apply()
    }

    /**
     * Ordered multi-platform AI profiles (Phase 6). The first enabled entry is
     * the primary provider; `explain` falls through the rest on failure. The
     * pre-v2.1 single-slot config is migrated automatically on first load so no
     * user data is lost.
     */
    fun loadAiProfiles(): List<AiTranslationClient.AiProfile> {
        val legacy = loadAiConfig()
        val profilesJson = preferences.getString(KEY_AI_PROFILES, null)
        val profiles = if (profilesJson == null) {
            // One-time migration: keep the saved single-slot config as profile #1.
            listOf(
                AiTranslationClient.AiProfile(
                    id = "legacy",
                    name = if (legacy.model.isNotBlank()) "Sebelumnya" else "Gemini",
                    provider = legacy.provider,
                    apiKey = legacy.apiKey,
                    model = legacy.model,
                    baseUrl = legacy.endpoint,
                    enabled = legacy.isConfigured,
                ),
            )
        } else {
            decodeAiProfiles(profilesJson)
        }
        val target = legacy.targetLanguage.ifBlank { "Bahasa Indonesia" }
        // Keep the legacy getters in sync so old code paths stay correct.
        profiles.firstOrNull { it.enabled }?.let { primary ->
            saveAiConfig(
                AiTranslationClient.AiConfig(
                    provider = primary.provider,
                    apiKey = primary.apiKey,
                    model = primary.model,
                    targetLanguage = target,
                    endpoint = primary.baseUrl,
                ),
            )
        }
        return profiles
    }

    fun saveAiProfiles(profiles: List<AiTranslationClient.AiProfile>, targetLanguage: String) {
        val array = JSONArray()
        profiles.forEach { profile -> array.put(profile.toJson()) }
        preferences.edit()
            .putString(KEY_AI_PROFILES, array.toString())
            .putString(KEY_AI_TARGET_LANGUAGE, targetLanguage.ifBlank { "Bahasa Indonesia" })
            .apply { if (profiles.isEmpty()) remove(KEY_AI_API_KEY) } // A deleted key must not survive in the legacy slot.
            .apply()
        profiles.firstOrNull { it.enabled }?.let { primary ->
            saveAiConfig(
                AiTranslationClient.AiConfig(
                    provider = primary.provider,
                    apiKey = primary.apiKey,
                    model = primary.model,
                    targetLanguage = targetLanguage.ifBlank { "Bahasa Indonesia" },
                    endpoint = primary.baseUrl,
                ),
            )
        }
    }

    /** How imported subtitles are drawn over the video: language, place and hidden translations. */
    fun loadSubtitleDisplay(): Map<String, Any?> = mapOf(
        "subtitleLanguages" to (preferences.getString("subtitle_languages", null) ?: "ja"),
        "subtitlePlacement" to (preferences.getString("subtitle_placement", null) ?: "bottom"),
        "blurTranslation" to preferences.getBoolean("subtitle_blur", false),
    )

    fun saveSubtitleDisplay(languages: String?, placement: String?, blur: Boolean?) {
        preferences.edit().apply {
            languages?.let { putString("subtitle_languages", it) }
            placement?.let { putString("subtitle_placement", it) }
            blur?.let { putBoolean("subtitle_blur", it) }
        }.apply()
    }

    /** Whole-subtitle translation right after a subtitle opens; spends the user's own API quota. */
    fun loadAutoTranslate(): Boolean = preferences.getBoolean("ai_auto_translate", true)

    fun saveAutoTranslate(enabled: Boolean) {
        preferences.edit().putBoolean("ai_auto_translate", enabled).apply()
    }

    fun loadAiTargetLanguage(): String =
        preferences.getString(KEY_AI_TARGET_LANGUAGE, null) ?: "Bahasa Indonesia"

    private fun decodeAiProfiles(json: String): List<AiTranslationClient.AiProfile> =
        try {
            JSONArray(json).let { array ->
                (0 until array.length()).mapNotNull { index ->
                    AiTranslationClient.AiProfile.fromJson(array.optJSONObject(index) ?: return@mapNotNull null)
                }
            }
        } catch (error: org.json.JSONException) {
            emptyList()
        }

    private fun saveSources(sources: List<MediaSource>) {
        preferences.edit().putString(KEY_SOURCES, MediaSourceStore.encode(sources)).apply()
    }

    private fun positionKey(uri: Uri): String = "position_${uri.toString().hashCode()}"

    private companion object {
        const val KEY_LANGUAGE = "study_language"
        const val KEY_PAUSE_ON_LOOKUP = "pause_on_lookup"
        const val KEY_SUBTITLE_OFFSET = "subtitle_offset_ms"
        const val KEY_JIMAKU_API_KEY = "jimaku_api_key"
        const val KEY_AI_PROVIDER = "ai_provider"
        const val KEY_AI_API_KEY = "ai_api_key"
        const val KEY_AI_MODEL = "ai_model"
        const val KEY_AI_TARGET_LANGUAGE = "ai_target_language"
        const val KEY_AI_ENDPOINT = "ai_endpoint"
        const val KEY_AI_PROFILES = "ai_profiles"
        const val KEY_SUBTITLE_SCALE = "subtitle_scale"
        const val KEY_SUBTITLE_BOTTOM_PADDING = "subtitle_bottom_padding"
        const val KEY_PLAYBACK_SPEED = "playback_speed"
        const val KEY_PLAYER_VOLUME = "player_volume"
        const val KEY_SEEK_INTERVAL = "seek_interval_ms"
        const val KEY_CARDS = "mining_cards"
        const val KEY_SOURCES = "media_sources"
        const val KEY_READER_FONT_SCALE = "reader_font_scale"
        const val KEY_RUBY_SCALE = "ruby_scale"
        const val KEY_FURIGANA_VISIBLE = "furigana_visible"
        const val KEY_PITCH_VISIBLE = "pitch_visible"
        const val KEY_THEME_MODE = "theme_mode"
        const val KEY_ANKI_MAPPING = "anki_mapping"
    }
}
