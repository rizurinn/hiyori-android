package dev.rizurinn.hiyori.hybrid

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import dev.rizurinn.hiyori.data.CardExport
import dev.rizurinn.hiyori.data.LocalStore
import dev.rizurinn.hiyori.data.LookupEntry
import dev.rizurinn.hiyori.data.LookupResult
import dev.rizurinn.hiyori.data.MediaSource
import dev.rizurinn.hiyori.data.MorphemeToken
import dev.rizurinn.hiyori.data.MiningCard
import dev.rizurinn.hiyori.data.PartOfSpeech
import dev.rizurinn.hiyori.data.RubyRunPayload
import dev.rizurinn.hiyori.data.StudyLanguage
import dev.rizurinn.hiyori.data.SubtitleCue
import dev.rizurinn.hiyori.data.SubtitleParser
import dev.rizurinn.hiyori.data.WordToken
import dev.rizurinn.hiyori.data.dictionary.DictionaryHit
import dev.rizurinn.hiyori.data.dictionary.DictionaryInfo
import dev.rizurinn.hiyori.data.dictionary.DictionaryRepository
import dev.rizurinn.hiyori.data.dictionary.ImportProgress
import dev.rizurinn.hiyori.data.wireName
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class HiyoriNativeBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
    initialVideoUri: Uri? = null,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL)
    private val store = LocalStore(activity.applicationContext)
    private val dictionary = DictionaryRepository(activity.applicationContext)
    private val io = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "hiyori-dictionary-io").apply { isDaemon = true }
    }
    private var pendingResult: MethodChannel.Result? = null
    private var pendingAction: PendingAction? = null
    private var externalVideoUri: Uri? = initialVideoUri
    private var pendingSubtitleLanguage: StudyLanguage = store.loadLanguage()
    private var pendingSubtitleVideoUri: String? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "bootstrap" -> result.success(bootstrapPayload())
                "pickVideo" -> launchOpenDocument(PendingAction.VIDEO, arrayOf("video/*"), result)
                "pickSubtitle" -> {
                    pendingSubtitleLanguage = call.language()
                    pendingSubtitleVideoUri = call.argument<String>("videoUri")
                    launchOpenDocument(
                        PendingAction.SUBTITLE,
                        arrayOf(
                            "application/x-subrip",
                            "application/x-ass",
                            "application/x-ssa",
                            "text/x-ass",
                            "text/x-ssa",
                            "text/vtt",
                            "text/plain",
                            "*/*",
                        ),
                        result,
                    )
                }
                "parseSubtitle" -> result.success(
                    subtitlePayload(Uri.parse(call.string("uri")), call.language()),
                )
                "openSubtitleSearch" -> {
                    openSubtitleSearch(call.string("source"), call.string("query"))
                    result.success(null)
                }
                "importCards" -> launchOpenDocument(
                    PendingAction.IMPORT_CARDS,
                    arrayOf("application/json", "text/csv", "text/comma-separated-values", "text/plain", "*/*"),
                    result,
                )
                "exportCardsJson" -> launchCreateDocument(
                    PendingAction.EXPORT_JSON,
                    "application/json",
                    "hiyori-cards.json",
                    result,
                )
                "exportCardsCsv" -> launchCreateDocument(
                    PendingAction.EXPORT_CSV,
                    "text/csv",
                    "hiyori-cards.csv",
                    result,
                )
                "tokenize" -> onIo(result) {
                    dictionary.tokenize(call.string("text")).map { token -> token.toWordToken().toPayload() }
                }
                "lookup" -> onIo(result) {
                    val surface = call.string("surface")
                    val pos = call.string("partOfSpeech").takeIf { it.isNotBlank() }
                        ?.let(PartOfSpeech::fromWire)
                    lookupResult(surface, pos).toPayload()
                }
                "warmDictionary" -> {
                    onIo(result) {
                        dictionary.ensureReady { fraction ->
                            emitProgress("install", fraction)
                        }
                        dictionaryStatus()
                    }
                }
                "dictionaryStatus" -> onIo(result) { dictionaryStatus() }
                "dictionaries" -> onIo(result) { dictionary.dictionaries().map(DictionaryInfo::toPayload) }
                "setDictionaryEnabled" -> onIo(result) {
                    dictionary.setDictionaryEnabled(call.long("id"), call.bool("enabled"))
                    dictionary.dictionaries().map(DictionaryInfo::toPayload)
                }
                "deleteDictionary" -> onIo(result) {
                    dictionary.deleteDictionary(call.long("id"))
                    dictionary.dictionaries().map(DictionaryInfo::toPayload)
                }
                "importDictionary" -> launchOpenDocument(
                    PendingAction.IMPORT_DICTIONARY,
                    arrayOf("application/zip", "application/x-zip-compressed", "*/*"),
                    result,
                )
                "saveCard" -> {
                    val card = call.toMiningCard()
                    val cards = CardExport.merge(store.loadCards(), listOf(card))
                    store.saveCards(cards)
                    result.success(mapOf("cards" to cards.map(MiningCard::toPayload)))
                }
                "setLanguage" -> {
                    store.saveLanguage(call.language())
                    result.success(null)
                }
                "setPauseOnLookup" -> {
                    store.savePauseOnLookup(call.bool("enabled"))
                    result.success(null)
                }
                "setSubtitleOffset" -> {
                    store.saveSubtitleOffsetMs(call.long("offsetMs").coerceIn(-10_000L, 10_000L))
                    result.success(null)
                }
                "setSubtitlePreferences" -> {
                    call.argument<Number>("scale")?.toFloat()?.let(store::saveSubtitleScale)
                    call.argument<Number>("bottomPadding")?.toFloat()?.let(store::saveSubtitleBottomPadding)
                    result.success(null)
                }
                "setPlayerPreferences" -> {
                    call.argument<Number>("speed")?.toFloat()?.let(store::savePlaybackSpeed)
                    call.argument<Number>("volume")?.toFloat()?.let(store::savePlayerVolume)
                    call.argument<Number>("seekIntervalMs")?.toLong()?.let(store::saveSeekIntervalMs)
                    result.success(null)
                }
                "savePlaybackPosition" -> {
                    val uri = Uri.parse(call.string("uri"))
                    val position = call.long("positionMs")
                    store.savePlaybackPosition(uri, position)
                    store.recordSourceProgress(
                        uri,
                        position,
                        call.argument<Number>("durationMs")?.toLong() ?: 0L,
                    )
                    result.success(null)
                }
                "openSource" -> {
                    val uri = Uri.parse(call.string("uri"))
                    store.recordSource(uri, store.loadSource(uri.toString())?.title.orEmpty())
                    result.success(videoPayload(uri))
                }
                "removeSource" -> {
                    store.removeSource(call.string("uri"))
                    result.success(mapOf("sources" to store.loadSources().map(MediaSource::toPayload)))
                }
                "refreshSources" -> result.success(
                    mapOf("sources" to store.loadSources().map(MediaSource::toPayload)),
                )
                "shareCard" -> {
                    shareCard(call.toMiningCard())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Throwable) {
            result.error("HIYORI_NATIVE", error.message ?: error.javaClass.simpleName, null)
        }
    }

    /** Runs [work] on the dictionary IO thread and answers on the UI thread. */
    private fun <T> onIo(result: MethodChannel.Result, work: () -> T) {
        io.execute {
            val outcome = runCatching(work)
            activity.runOnUiThread {
                outcome
                    .onSuccess(result::success)
                    .onFailure { error ->
                        result.error(
                            "HIYORI_DICTIONARY",
                            error.message ?: error.javaClass.simpleName,
                            null,
                        )
                    }
            }
        }
    }

    private fun emitProgress(operation: String, fraction: Float) {
        val payload = mapOf("operation" to operation, "fraction" to fraction.coerceIn(0f, 1f))
        activity.runOnUiThread { runCatching { channel.invokeMethod("dictionaryProgress", payload) } }
    }

    private fun dictionaryStatus(): Map<String, Any?> = mapOf(
        "ready" to dictionary.isReady(),
        "dictionaries" to dictionary.dictionaries().map(DictionaryInfo::toPayload),
    )

    private fun lookupResult(surface: String, partOfSpeech: PartOfSpeech?): LookupResult {
        val hits = dictionary.lookup(surface, partOfSpeech)
        if (hits.isEmpty()) {
            return LookupResult(
                surface = surface,
                reading = "",
                baseForm = surface,
                partOfSpeech = (partOfSpeech ?: PartOfSpeech.OTHER).wireName(),
                pitchAccent = emptyList(),
                frequencyRank = 999999,
                entries = emptyList(),
            )
        }
        val best = hits.first()
        val grouped = hits.groupBy { it.dictionaryTitle }.map { (title, group) ->
            LookupEntry(
                dictionary = title,
                tags = group.flatMap { it.tags }.distinct().take(6),
                meanings = group.flatMap { it.meanings }.distinct().take(6),
            )
        }
        return LookupResult(
            surface = surface,
            reading = hits.firstOrNull { it.reading.isNotEmpty() }?.reading ?: best.reading,
            baseForm = best.expression,
            partOfSpeech = best.partOfSpeech.wireName(),
            pitchAccent = hits.firstOrNull { it.pitchAccent.isNotEmpty() }?.pitchAccent ?: emptyList(),
            frequencyRank = best.frequencyRank,
            entries = grouped,
        )
    }

    private fun bootstrapPayload(): Map<String, Any?> {
        val language = store.loadLanguage()
        return mapOf(
            "language" to language.name,
            "pauseOnLookup" to store.loadPauseOnLookup(),
            "subtitleOffsetMs" to store.loadSubtitleOffsetMs(),
            "subtitleScale" to store.loadSubtitleScale(),
            "subtitleBottomPadding" to store.loadSubtitleBottomPadding(),
            "playbackSpeed" to store.loadPlaybackSpeed(),
            "playerVolume" to store.loadPlayerVolume(),
            "seekIntervalMs" to store.loadSeekIntervalMs(),
            "cards" to store.loadCards().map(MiningCard::toPayload),
            "sources" to store.loadSources().map(MediaSource::toPayload),
            "externalVideo" to externalVideoUri?.let(::videoPayload),
        )
    }

    private fun launchOpenDocument(action: PendingAction, mimeTypes: Array<String>, result: MethodChannel.Result) {
        if (!reservePicker(action, result)) return
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeTypes.first()
            if (mimeTypes.size > 1) putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        activity.startActivityForResult(intent, REQUEST_DOCUMENT)
    }

    private fun launchCreateDocument(
        action: PendingAction,
        mimeType: String,
        suggestedName: String,
        result: MethodChannel.Result,
    ) {
        if (!reservePicker(action, result)) return
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, suggestedName)
            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        activity.startActivityForResult(intent, REQUEST_DOCUMENT)
    }

    private fun reservePicker(action: PendingAction, result: MethodChannel.Result): Boolean {
        if (pendingResult != null) {
            result.error("PICKER_BUSY", "File picker lain masih terbuka.", null)
            return false
        }
        pendingAction = action
        pendingResult = result
        return true
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_DOCUMENT) return false
        val result = pendingResult
        val action = pendingAction
        pendingResult = null
        pendingAction = null
        if (result == null || action == null) return true
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        if (action == PendingAction.IMPORT_DICTIONARY) {
            importDictionary(uri, result)
            return true
        }
        runCatching {
            when (action) {
                PendingAction.VIDEO -> {
                    persistPermission(uri, data.flags, write = false)
                    val payload = videoPayload(uri)
                    store.recordSource(uri, payload["title"] as? String ?: "")
                    payload
                }
                PendingAction.SUBTITLE -> {
                    persistPermission(uri, data.flags, write = false)
                    val payload = subtitlePayload(uri, pendingSubtitleLanguage)
                    pendingSubtitleVideoUri?.let { videoUri ->
                        store.recordSourceSubtitle(Uri.parse(videoUri), payload["name"] as? String)
                    }
                    payload
                }
                PendingAction.IMPORT_CARDS -> importCards(uri)
                PendingAction.EXPORT_JSON -> exportCards(uri, CardFormat.JSON)
                PendingAction.EXPORT_CSV -> exportCards(uri, CardFormat.CSV)
                PendingAction.IMPORT_DICTIONARY -> error("handled before")
            }
        }.onSuccess(result::success).onFailure {
            result.error("FILE_IO", it.message ?: "File tidak dapat diproses.", null)
        }
        return true
    }

    /** Streams the picked Yomichan archive into SQLite, reporting progress to Flutter. */
    private fun importDictionary(uri: Uri, result: MethodChannel.Result) {
        persistPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION, write = false)
        onIo(result) {
            if (!dictionary.isReady()) dictionary.ensureReady { emitProgress("install", it) }
            val title = queryDisplayName(uri)?.substringBeforeLast('.')
            val summary = dictionary.importZip(uri, title) { progress: ImportProgress ->
                emitProgress("import", progress.fraction)
            }
            mapOf(
                "terms" to summary.termsImported,
                "meta" to summary.metaApplied,
                "skipped" to summary.skippedLines,
                "dictionaries" to dictionary.dictionaries().map(DictionaryInfo::toPayload),
            )
        }
    }

    fun receiveExternalVideo(uri: Uri) {
        externalVideoUri = uri
        val payload = videoPayload(uri)
        store.recordSource(uri, payload["title"] as? String ?: "")
        channel.invokeMethod("externalVideo", payload)
    }

    private fun videoPayload(uri: Uri): Map<String, Any?> = mapOf(
        "uri" to uri.toString(),
        "title" to (uri.lastPathSegment ?: "Local video").substringAfterLast('/'),
        "resumeMs" to store.loadPlaybackPosition(uri),
    )

    private fun subtitlePayload(
        uri: Uri,
        language: StudyLanguage = pendingSubtitleLanguage,
    ): Map<String, Any?> {
        val text = readText(uri, MAX_SUBTITLE_CHARS, "Subtitle")
        val displayName = queryDisplayName(uri) ?: uri.lastPathSegment ?: "subtitle"
        val cues = SubtitleParser.parse(text, displayName, language)
        require(cues.isNotEmpty()) {
            "Tidak ada dialog ${language.displayName} yang valid dalam subtitle SRT/VTT/ASS ini."
        }
        return mapOf(
            "uri" to uri.toString(),
            "name" to displayName,
            "mimeType" to subtitleMimeType(uri, displayName),
            "language" to language.bcp47,
            "cues" to cues.map(SubtitleCue::toPayload),
        )
    }

    private fun openSubtitleSearch(source: String, rawQuery: String) {
        val query = rawQuery.substringBeforeLast('.').trim().ifBlank { "anime japanese subtitle" }
        val encoded = Uri.encode(query)
        val url = when (source.lowercase()) {
            "jimaku" -> "https://jimaku.cc/?query=$encoded"
            "kitsunekko" -> "https://kitsunekko.net/dirlist.php?dir=subtitles%2Fjapanese%2F"
            else -> "https://github.com/orgs/Nekomoekissaten-SUB/projects/1?query=$encoded"
        }
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
        activity.startActivity(intent)
    }

    private fun queryDisplayName(uri: Uri): String? = activity.contentResolver.query(
        uri,
        arrayOf(OpenableColumns.DISPLAY_NAME),
        null,
        null,
        null,
    )?.use { cursor ->
        if (cursor.moveToFirst()) cursor.getString(0) else null
    }

    private fun subtitleMimeType(uri: Uri, name: String): String {
        val resolverType = activity.contentResolver.getType(uri).orEmpty().lowercase()
        return when {
            name.endsWith(".ass", ignoreCase = true) || name.endsWith(".ssa", ignoreCase = true) -> "text/x-ssa"
            name.endsWith(".vtt", ignoreCase = true) -> "text/vtt"
            name.endsWith(".srt", ignoreCase = true) -> "application/x-subrip"
            resolverType.isNotBlank() && resolverType != "application/octet-stream" -> resolverType
            else -> "application/x-subrip"
        }
    }

    private fun importCards(uri: Uri): Map<String, Any?> {
        val text = readText(uri, MAX_CARD_FILE_CHARS, "File kartu")
        val format = detectCardFormat(uri, text)
        val parsed = when (format) {
            CardFormat.JSON -> CardExport.parseJson(text)
            CardFormat.CSV -> CardExport.parseCsv(text)
        }
        val existing = store.loadCards()
        val merged = CardExport.merge(existing, parsed.cards)
        val imported = CardExport.countNewCards(existing, parsed.cards)
        val duplicates = (parsed.cards.size - imported).coerceAtLeast(0)
        store.saveCards(merged)
        return mapOf(
            "cards" to merged.map(MiningCard::toPayload),
            "read" to parsed.cards.size,
            "imported" to imported,
            "duplicates" to duplicates,
            "skipped" to parsed.skipped,
            "format" to format.name,
        )
    }

    private fun exportCards(uri: Uri, format: CardFormat): Map<String, Any?> {
        val cards = store.loadCards()
        val content = when (format) {
            CardFormat.JSON -> CardExport.toJson(cards)
            CardFormat.CSV -> CardExport.toCsv(cards)
        }
        activity.contentResolver.openOutputStream(uri, "wt")
            ?.bufferedWriter(Charsets.UTF_8)
            ?.use { it.write(content) }
            ?: error("Lokasi ekspor tidak dapat ditulis.")
        persistPermission(uri, Intent.FLAG_GRANT_WRITE_URI_PERMISSION, write = true)
        return mapOf("exported" to cards.size, "format" to format.name, "uri" to uri.toString())
    }

    private fun detectCardFormat(uri: Uri, text: String): CardFormat {
        val mime = activity.contentResolver.getType(uri).orEmpty().lowercase()
        val name = uri.lastPathSegment.orEmpty().lowercase()
        val trimmed = text.removePrefix("\uFEFF").trimStart()
        return if (mime.contains("json") || name.endsWith(".json") || trimmed.startsWith("{") || trimmed.startsWith("[")) {
            CardFormat.JSON
        } else {
            CardFormat.CSV
        }
    }

    private fun readText(uri: Uri, maxChars: Int, label: String): String {
        val text = activity.contentResolver.openInputStream(uri)
            ?.bufferedReader(Charsets.UTF_8)
            ?.use { it.readText() }
            ?: error("$label kosong atau tidak dapat dibaca.")
        require(text.length <= maxChars) { "$label terlalu besar untuk versi alpha." }
        return text
    }

    private fun persistPermission(uri: Uri, intentFlags: Int, write: Boolean) {
        runCatching {
            val desired = if (write) Intent.FLAG_GRANT_WRITE_URI_PERMISSION else Intent.FLAG_GRANT_READ_URI_PERMISSION
            val takeFlags = (intentFlags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)) or desired
            activity.contentResolver.takePersistableUriPermission(uri, takeFlags)
        }
    }

    private fun formatShortTime(timestampMs: Long): String {
        val totalSeconds = (timestampMs / 1000).coerceAtLeast(0)
        val hours = totalSeconds / 3600
        val minutes = (totalSeconds % 3600) / 60
        val seconds = totalSeconds % 60
        return if (hours > 0) {
            "%d:%02d:%02d".format(hours, minutes, seconds)
        } else {
            "%d:%02d".format(minutes, seconds)
        }
    }

    private fun shareCard(card: MiningCard) {
        val body = buildString {
            appendLine(card.expression)
            if (card.reading.isNotBlank()) appendLine(card.reading)
            appendLine(card.meaning)
            appendLine()
            appendLine(card.sentence)
            appendLine("Source: ${card.sourceTitle}")
            append("Time: ${formatShortTime(card.timestampMs)}")
        }
        val share = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, body)
        }
        activity.startActivity(Intent.createChooser(share, "Export card"))
    }

    fun dispose() {
        pendingResult?.error("ACTIVITY_DISPOSED", "Hiyori activity ditutup.", null)
        pendingResult = null
        pendingAction = null
        channel.setMethodCallHandler(null)
        io.execute { dictionary.close() }
        io.shutdown()
    }

    private enum class PendingAction {
        VIDEO,
        SUBTITLE,
        IMPORT_CARDS,
        EXPORT_JSON,
        EXPORT_CSV,
        IMPORT_DICTIONARY,
    }

    private enum class CardFormat { JSON, CSV }

    private companion object {
        const val CHANNEL = "dev.rizurinn.hiyori/app"
        const val REQUEST_DOCUMENT = 7012
        const val MAX_SUBTITLE_CHARS = 5_000_000
        const val MAX_CARD_FILE_CHARS = 10_000_000
    }
}

private fun MethodCall.argumentsMap(): Map<*, *> = arguments as? Map<*, *> ?: emptyMap<String, Any?>()
private fun MethodCall.string(key: String): String = argumentsMap()[key]?.toString().orEmpty()
private fun MethodCall.long(key: String): Long = (argumentsMap()[key] as? Number)?.toLong() ?: 0L
private fun MethodCall.bool(key: String): Boolean = argumentsMap()[key] as? Boolean ?: false
private fun MethodCall.language(): StudyLanguage =
    runCatching { StudyLanguage.valueOf(string("language")) }.getOrDefault(StudyLanguage.JAPANESE)
private val StudyLanguage.displayName: String
    get() = if (this == StudyLanguage.JAPANESE) "Jepang" else "Mandarin"
private val StudyLanguage.bcp47: String
    get() = if (this == StudyLanguage.JAPANESE) "ja" else "zh"

private fun MethodCall.toMiningCard(): MiningCard = MiningCard(
    expression = string("expression"),
    reading = string("reading"),
    meaning = string("meaning"),
    sentence = string("sentence"),
    language = language(),
    sourceTitle = string("sourceTitle"),
    timestampMs = long("timestampMs"),
)

private fun SubtitleCue.toPayload(): Map<String, Any?> = mapOf(
    "index" to index,
    "startMs" to startMs,
    "endMs" to endMs,
    "text" to text,
)

private fun MorphemeToken.toWordToken(): WordToken = WordToken(
    surface = surface,
    reading = reading,
    baseForm = baseForm,
    partOfSpeech = partOfSpeech.wireName(),
    startOffset = startOffset,
    endOffset = endOffset,
    pitchAccent = pitchAccent,
    ruby = ruby.map { RubyRunPayload(it.text, it.reading, it.startOffset, it.endOffset) },
    deinflectionDepth = deinflectionDepth,
)

private fun WordToken.toPayload(): Map<String, Any?> = mapOf(
    "surface" to surface,
    "reading" to reading,
    "baseForm" to baseForm,
    "partOfSpeech" to partOfSpeech,
    "startOffset" to startOffset,
    "endOffset" to endOffset,
    "pitchAccent" to pitchAccent,
    "ruby" to ruby.map(RubyRunPayload::toPayload),
    "deinflectionDepth" to deinflectionDepth,
)

private fun RubyRunPayload.toPayload(): Map<String, Any?> = mapOf(
    "text" to text,
    "reading" to reading,
    "start" to start,
    "end" to end,
)

private fun LookupResult.toPayload(): Map<String, Any?> = mapOf(
    "surface" to surface,
    "reading" to reading,
    "baseForm" to baseForm,
    "partOfSpeech" to partOfSpeech,
    "pitchAccent" to pitchAccent,
    "frequencyRank" to frequencyRank,
    "entries" to entries.map(LookupEntry::toPayload),
)

private fun LookupEntry.toPayload(): Map<String, Any?> = mapOf(
    "dictionary" to dictionary,
    "tags" to tags,
    "meanings" to meanings,
)

private fun DictionaryInfo.toPayload(): Map<String, Any?> = mapOf(
    "id" to id,
    "title" to title,
    "revision" to revision,
    "priority" to priority,
    "enabled" to enabled,
    "termCount" to termCount,
)

private fun DictionaryHit.toPayload(): Map<String, Any?> = mapOf(
    "termId" to termId,
    "expression" to expression,
    "reading" to reading,
    "meanings" to meanings,
)

private fun MiningCard.toPayload(): Map<String, Any?> = mapOf(
    "expression" to expression,
    "reading" to reading,
    "meaning" to meaning,
    "sentence" to sentence,
    "language" to language.name,
    "sourceTitle" to sourceTitle,
    "timestampMs" to timestampMs,
)
