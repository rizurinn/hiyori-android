package dev.rizurinn.hiyori.data.anki

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import dev.rizurinn.hiyori.data.vocabulary.LearningState
import dev.rizurinn.hiyori.data.vocabulary.VocabularyRecord

/**
 * AnkiDroid through its public ContentProvider, the same tables and columns the
 * `com.ichi2.anki.api` wrapper uses (`FlashCardsContract`). The provider answers
 * query/insert/update only; it has no `call` methods.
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

    fun decks(): List<AnkiDeck> = rows(DECKS_URI) { AnkiDeck(long("deck_id"), text("deck_name")) }

    fun models(): List<AnkiModel> = rows(MODELS_URI) {
        AnkiModel(long("_id"), text("name"), text("field_names").split(SEPARATOR))
    }

    /**
     * Where cards for [mapping] go. A missing deck is created. A note type without the mapped word
     * field would only yield blank cards, so Hiyori's own type is used (and created) instead.
     */
    fun target(mapping: AnkiFieldMapping): Target {
        val deck = decks().firstOrNull { it.name.equals(mapping.deckName, ignoreCase = true) }
            ?: AnkiDeck(insertId(DECKS_URI, ContentValues().apply { put("deck_name", mapping.deckName) }), mapping.deckName)
        val models = models()
        models.firstOrNull { it.name == mapping.noteType && mapping.headerFor(AnkiField.WORD) in it.fields }
            ?.let { return Target(deck, it, mapping) }
        val own = models.firstOrNull {
            it.name == AnkiFieldMapping.DEFAULT_NOTE_TYPE && AnkiField.WORD.defaultHeader in it.fields
        } ?: createNoteType()
        return Target(deck, own, AnkiFieldMapping(deck.name, own.name))
    }

    private fun createNoteType(): AnkiModel {
        val name = AnkiFieldMapping.DEFAULT_NOTE_TYPE
        val fields = AnkiField.entries.map { it.defaultHeader }
        val id = insertId(
            MODELS_URI,
            ContentValues().apply {
                put("name", name)
                put("field_names", fields.joinToString(SEPARATOR))
                put("num_cards", 1)
                put("css", AnkiNoteBuilder.CARD_CSS)
            },
        )
        context.contentResolver.update(
            Uri.withAppendedPath(MODELS_URI, "$id/templates/0"),
            ContentValues().apply {
                put("card_template_name", "Hiyori")
                put("question_format", AnkiNoteBuilder.CARD_FRONT)
                put("answer_format", AnkiNoteBuilder.CARD_BACK)
            },
            null,
            null,
        )
        return AnkiModel(id, name, fields)
    }

    /** The card the collection already has for this word in this sentence. */
    fun find(target: Target, record: VocabularyRecord): Note? {
        val values = AnkiNoteBuilder.orderedValues(record, target.mapping, target.model.fields)
        val sentence = target.model.fields.indexOf(target.mapping.headerFor(AnkiField.SENTENCE))
        val selection = "mid=${target.model.id} and csum=${AnkiNoteBuilder.checksum(values[0])}"
        return rows(NOTES_V2_URI, arrayOf("_id", "flds"), selection) { Note(long("_id"), text("flds").split(SEPARATOR)) }
            .firstOrNull { it.fields[0] == values[0] && (sentence < 0 || it.fields.getOrNull(sentence) == values[sentence]) }
    }

    /**
     * Study progress of every word on Hiyori's cards, from Anki's own search. A card with an interval of
     * 21 days or more is what Anki calls mature: answered right often enough to count as known.
     */
    fun progress(mapping: AnkiFieldMapping): Map<String, Int> {
        val states = HashMap<String, Int>()
        for (model in models()) {
            val word = listOfNotNull(
                mapping.headerFor(AnkiField.WORD).takeIf { model.name == mapping.noteType },
                AnkiField.WORD.defaultHeader.takeIf { model.name == AnkiFieldMapping.DEFAULT_NOTE_TYPE },
            ).map(model.fields::indexOf).firstOrNull { it >= 0 } ?: continue
            for ((search, state) in PROGRESS) {
                rows(NOTES_URI, arrayOf("flds"), "mid:${model.id} $search") { text("flds") }.forEach { fields ->
                    val expression = AnkiNoteBuilder.plainText(fields.split(SEPARATOR).getOrElse(word) { "" })
                    if (expression.isNotEmpty()) states.merge(expression, state, ::maxOf)
                }
            }
        }
        return states
    }

    /** True when the note type has an audio or picture field that [note] left empty. */
    fun lacksMedia(target: Target, note: Note): Boolean = listOf(AnkiField.AUDIO, AnkiField.IMAGE).any {
        note.fields.getOrNull(target.model.fields.indexOf(target.mapping.headerFor(it)))?.isBlank() == true
    }

    /** Fills only the empty fields of [note]; anything edited in Anki stays. */
    fun complete(target: Target, note: Note, record: VocabularyRecord, media: AnkiNoteBuilder.MinedMedia) {
        val values = AnkiNoteBuilder.orderedValues(record, target.mapping, target.model.fields, media)
        val fields = note.fields.mapIndexed { index, old -> old.ifBlank { values.getOrElse(index) { "" } } }
        val changed = context.contentResolver.update(
            Uri.withAppendedPath(NOTES_URI, note.id.toString()),
            ContentValues().apply { put("flds", fields.joinToString(SEPARATOR)) },
            null,
            null,
        )
        check(changed > 0) { "AnkiDroid tidak memperbarui kartu." }
    }

    fun add(target: Target, record: VocabularyRecord, media: AnkiNoteBuilder.MinedMedia? = null) {
        val values = AnkiNoteBuilder.orderedValues(record, target.mapping, target.model.fields, media)
        val note = ContentValues().apply {
            put("mid", target.model.id)
            put("flds", values.joinToString(SEPARATOR))
            put("tags", "hiyori")
        }
        // Only a bulk insert honours deckId; a plain insert lands in the note type's own deck.
        val uri = NOTES_URI.buildUpon().appendQueryParameter("deckId", target.deck.id.toString()).build()
        check(context.contentResolver.bulkInsert(uri, arrayOf(note)) == 1) { "AnkiDroid tidak menyimpan kartu." }
    }

    /**
     * Imports a media snippet through AnkiDroid's `media` collection:
     * inserts a row with the readable FileProvider URI and a preferred name,
     * then returns the file name Anki stored (for `[sound:...]` / `<img src=...>`).
     */
    fun addMedia(fileUri: Uri, preferredName: String): Result<String> =
        runCatching {
            context.grantUriPermission(PACKAGE, fileUri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            try {
                val values = ContentValues().apply {
                    put("file_uri", fileUri.toString())
                    // AnkiDroid appends the extension itself.
                    put("preferred_name", preferredName.substringBeforeLast('.'))
                }
                // Answers file:///<stored name>
                context.contentResolver.insert(MEDIA_URI, values)?.path?.removePrefix("/")
                    ?: error("AnkiDroid menolak media $preferredName")
            } finally {
                runCatching {
                    context.revokeUriPermission(fileUri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            }
        }

    private fun <T> rows(
        uri: Uri,
        columns: Array<String>? = null,
        selection: String? = null,
        read: Cursor.() -> T,
    ): List<T> {
        val cursor = context.contentResolver.query(uri, columns, selection, null, null) ?: return emptyList()
        return cursor.use { buildList { while (it.moveToNext()) add(it.read()) } }
    }

    private fun Cursor.long(column: String): Long = getLong(getColumnIndexOrThrow(column))
    private fun Cursor.text(column: String): String = getString(getColumnIndexOrThrow(column)).orEmpty()

    private fun insertId(uri: Uri, values: ContentValues): Long =
        context.contentResolver.insert(uri, values)?.lastPathSegment?.toLongOrNull()
            ?: error("AnkiDroid tidak dapat membuat deck atau tipe catatan.")

    data class Note(val id: Long, val fields: List<String>)
    data class AnkiDeck(val id: Long, val name: String)
    data class AnkiModel(val id: Long, val name: String, val fields: List<String>)
    data class Target(val deck: AnkiDeck, val model: AnkiModel, val mapping: AnkiFieldMapping)

    companion object {
        const val PACKAGE = "com.ichi2.anki"
        const val PERMISSION = "com.ichi2.anki.permission.READ_WRITE_DATABASE"
        const val AUTHORITY = "com.ichi2.anki.flashcards"
        private val DECKS_URI: Uri = Uri.parse("content://$AUTHORITY/decks")
        private val MODELS_URI: Uri = Uri.parse("content://$AUTHORITY/models")
        private val NOTES_URI: Uri = Uri.parse("content://$AUTHORITY/notes")
        private val NOTES_V2_URI: Uri = Uri.parse("content://$AUTHORITY/notes_v2")
        private val MEDIA_URI: Uri = Uri.parse("content://$AUTHORITY/media")
        private val PROGRESS = listOf(
            "(is:learn or is:review)" to LearningState.LEARNING,
            "prop:ivl>=21" to LearningState.KNOWN,
        )
        private const val SEPARATOR = "\u001f"
        const val REQUEST_CODE = 7013
    }
}
