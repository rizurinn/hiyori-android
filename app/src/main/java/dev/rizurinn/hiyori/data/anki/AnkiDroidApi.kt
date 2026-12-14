package dev.rizurinn.hiyori.data.anki

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle

/**
 * Native AnkiDroid integration through its public ContentProvider
 * (`com.ichi2.anki.flashcards`), the same surface the `com.ichi2.anki.api`
 * wrapper exposes. Going through the provider keeps the APK free of a JitPack
 * dependency while still using AnkiDroid's documented API contract.
 *
 * Reference: jidoujisho `chisa/lib/util/anki_creator.dart` (deck/field flow).
 */
class AnkiDroidApi(private val context: Context) {

    fun isInstalled(): Boolean = runCatching {
        context.packageManager.getPackageInfo(PACKAGE, 0)
    }.isSuccess

    fun hasPermission(): Boolean =
        context.checkSelfPermission(PERMISSION) == PackageManager.PERMISSION_GRANTED

    fun status(): AnkiStatus = runCatching {
        when {
            !isInstalled() -> AnkiStatus.NotInstalled
            !hasPermission() -> AnkiStatus.PermissionMissing
            else -> AnkiStatus.Ready
        }
    }.getOrElse { AnkiStatus.Error(it.message ?: "AnkiDroid tidak dapat diakses.") }

    fun decks(): List<AnkiDeck> = runCatching {
        val bundle = call("getDeckList") ?: return emptyList()
        val ids = bundle.getLongArray("decks") ?: return emptyList()
        val names = bundle.getStringArray("deckNames") ?: return emptyList()
        ids.zip(names).map { (id, name) -> AnkiDeck(id, name) }
    }.getOrDefault(emptyList())

    fun models(): List<AnkiModel> = runCatching {
        val bundle = call("getModelList") ?: return emptyList()
        val ids = bundle.getLongArray("models") ?: return emptyList()
        val names = bundle.getStringArray("modelNames") ?: return emptyList()
        ids.zip(names).map { (id, name) -> AnkiModel(id, name) }
    }.getOrDefault(emptyList())

    fun fields(modelId: Long): List<String> = runCatching {
        val bundle = call("getFieldList", modelId.toString()) ?: return emptyList()
        bundle.getStringArray("fields")?.toList().orEmpty()
    }.getOrDefault(emptyList())

    /** Adds one note; returns its AnkiDroid note id or a failure reason. */
    fun addNote(deckId: Long, modelId: Long, values: Array<String>): Result<Long> =
        runCatching {
            val extras = Bundle().apply {
                putLong("deckId", deckId)
                putLong("modelId", modelId)
                putStringArray("fields", values)
            }
            val bundle = call("addNote", null, extras)
                ?: error("AnkiDroid returned no response")
            val noteId = bundle.getLong("noteId", -1L)
            require(noteId > 0) { "AnkiDroid rejected the note (deck or note type changed?)" }
            noteId
        }

    /**
     * Imports a media snippet through AnkiDroid's `media` collection:
     * inserts a row with the readable FileProvider URI and a preferred name,
     * then returns the file name Anki stored (for `[sound:...]` / `<img src=...>`).
     */
    fun addMedia(fileUri: Uri, preferredName: String, mimeType: String): Result<String> =
        runCatching {
            context.grantUriPermission(PACKAGE, fileUri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            try {
                val values = ContentValues().apply {
                    put("file_uri", fileUri.toString())
                    put("preferred_name", preferredName)
                    put("mime_type", mimeType)
                }
                val inserted = context.contentResolver.insert(MEDIA_URI, values)
                    ?: error("AnkiDroid menolak media $preferredName")
                context.contentResolver.query(inserted, null, null, null, null)?.use { cursor ->
                    if (!cursor.moveToFirst()) return@runCatching preferredName
                    val index = cursor.getColumnIndex("file_name")
                    if (index >= 0) cursor.getString(index) ?: preferredName else preferredName
                } ?: preferredName
            } finally {
                runCatching {
                    context.revokeUriPermission(fileUri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            }
        }

    private fun call(method: String, arg: String? = null, extras: Bundle? = null): Bundle? =
        context.contentResolver.call(AUTHORITY_URI, method, arg, extras)

    data class AnkiDeck(val id: Long, val name: String)
    data class AnkiModel(val id: Long, val name: String)

    companion object {
        const val PACKAGE = "com.ichi2.anki"
        const val PERMISSION = "com.ichi2.anki.permission.READ_WRITE_DATABASE"
        const val AUTHORITY = "com.ichi2.anki.flashcards"
        val AUTHORITY_URI: Uri = Uri.parse("content://$AUTHORITY")
        val MEDIA_URI: Uri = Uri.parse("content://$AUTHORITY/media")
        const val REQUEST_CODE = 7013
    }
}
