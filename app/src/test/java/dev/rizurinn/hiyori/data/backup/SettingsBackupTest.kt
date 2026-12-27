package dev.rizurinn.hiyori.data.backup

import dev.rizurinn.hiyori.data.AiTranslationClient.AiProfile
import dev.rizurinn.hiyori.data.MediaSource
import dev.rizurinn.hiyori.data.MediaSourceStore
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class SettingsBackupTest {
    private val directory = File("/data/files/subtitles")
    private val profile = AiProfile("p1", "Router", "openai", "sk-rahasia", "dp-free", "https://ai.example/v1", true)
    private val preferences = mapOf<String, Any?>(
        "furigana_visible" to false,
        "subtitle_scale" to 1.25f,
        "seek_interval_ms" to 5_000L,
        "theme_mode" to "dark",
        "jimaku_api_key" to "jimaku-rahasia",
        "ai_api_key" to "sk-rahasia",
        "position_12" to 90_000L,
        "media_sources" to MediaSourceStore.encode(
            listOf(MediaSource("content://a", "01.mkv", "01.srt", "file:///old/a_01.srt", "/old/a_01.srt", 90_000L, updatedAt = 5)),
        ),
    )

    private fun decode(json: JSONObject, current: Map<String, Any?> = emptyMap(), profiles: List<AiProfile> = emptyList()) =
        SettingsBackup.decode(JSONObject(json.toString()), current, profiles, directory)

    private fun profiles(values: Map<String, Any>) =
        JSONArray(values["ai_profiles"] as String).let { array -> (0 until array.length()).map { AiProfile.fromJson(array.getJSONObject(it)) } }

    @Test
    fun `keys are left out unless asked for`() {
        val without = SettingsBackup.encode(preferences, listOf(profile), includeKeys = false).toString()
        assertFalse(without.contains("rahasia"))
        assertTrue(without.contains("dp-free"))
        val with = decode(SettingsBackup.encode(preferences, listOf(profile), includeKeys = true))
        assertEquals("jimaku-rahasia", with["jimaku_api_key"])
        assertEquals(listOf(profile), profiles(with))
    }

    @Test
    fun `settings return with their own types on an empty phone`() {
        val values = decode(SettingsBackup.encode(preferences, listOf(profile), includeKeys = false))
        assertEquals(false, values["furigana_visible"])
        assertEquals(1.25f, values["subtitle_scale"])
        assertEquals(5_000L, values["seek_interval_ms"])
        assertEquals(90_000L, values["position_12"])
        assertNull(values["jimaku_api_key"])
        assertEquals("a platform without its key is off", listOf(profile.copy(apiKey = "", enabled = false)), profiles(values))
        val source = MediaSourceStore.decode(values["media_sources"] as String).single()
        assertEquals("/data/files/subtitles/a_01.srt", source.subtitlePath)
        assertEquals("file:///data/files/subtitles/a_01.srt", source.subtitleUri)
    }

    @Test
    fun `what is already on the phone wins`() {
        val local = profile.copy(name = "Lokal", apiKey = "sk-lokal")
        val here = mapOf<String, Any?>(
            "position_12" to 120_000L,
            "media_sources" to MediaSourceStore.encode(listOf(MediaSource("content://a", "01.mkv", positionMs = 120_000L, updatedAt = 9))),
        )
        val values = decode(
            SettingsBackup.encode(preferences, listOf(profile, profile.copy(id = "p2")), includeKeys = false), here, listOf(local),
        )
        assertFalse("position_12" in values)
        assertEquals(120_000L, MediaSourceStore.decode(values["media_sources"] as String).single().positionMs)
        assertEquals(listOf(local, profile.copy(id = "p2", apiKey = "", enabled = false)), profiles(values))
    }

    @Test
    fun `chosen scan folders are not replaced`() {
        val backup = JSONObject().put("scan_settings", """{"folders":["content://lama"]}""")
        assertTrue("scan_settings" in decode(backup))
        assertFalse("scan_settings" in decode(backup, mapOf("scan_settings" to """{"folders":["content://baru"]}""")))
    }

    @Test
    fun `only a complete backup passes the check`() {
        fun zip(vararg entries: Pair<String, String>) = java.io.ByteArrayOutputStream().also { bytes ->
            java.util.zip.ZipOutputStream(bytes).use { zip ->
                entries.forEach { (name, text) ->
                    zip.putNextEntry(java.util.zip.ZipEntry(name))
                    zip.write(text.toByteArray())
                }
            }
        }.toByteArray()
        fun problem(bytes: ByteArray) = runCatching { HiyoriBackup.verify(bytes.inputStream()) }.exceptionOrNull()?.message.orEmpty()
        val manifest = "manifest.json" to """{"format":"hiyori-backup","version":1}"""
        val whole = zip(manifest, "cards.json" to "x".repeat(500), "settings.json" to "{}")
        assertEquals("", problem(whole))
        assertTrue(problem(whole.copyOf(120)).startsWith("Cadangan rusak"))
        assertTrue(problem(zip(manifest, "cards.json" to "{}")).startsWith("Cadangan rusak"))
        assertTrue(problem(zip("a" to "b")).startsWith("Berkas ini bukan"))
        assertTrue(problem("bukan zip".toByteArray()).startsWith("Berkas ini bukan"))
        assertTrue(problem(zip("manifest.json" to """{"format":"hiyori-backup","version":2}""")).contains("lebih baru"))
    }

    @Test
    fun `unknown keys and wrong types are ignored`() {
        val values = decode(JSONObject("""{"theme_mode":5,"furigana_visible":"ya","seek_interval_ms":"x","evil":true,"ai_api_key":"k"}"""))
        assertEquals(emptyMap<String, Any>(), values)
    }
}
