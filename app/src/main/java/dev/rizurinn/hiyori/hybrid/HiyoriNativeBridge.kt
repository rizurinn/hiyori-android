package dev.rizurinn.hiyori.hybrid

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import java.io.File
import dev.rizurinn.hiyori.data.BoundedTextReader
import dev.rizurinn.hiyori.data.CardExport
import dev.rizurinn.hiyori.data.anki.AnkiDroidApi
import dev.rizurinn.hiyori.data.anki.AnkiField
import dev.rizurinn.hiyori.data.anki.AnkiFieldMapping
import dev.rizurinn.hiyori.data.anki.AnkiMediaExtractor
import dev.rizurinn.hiyori.data.anki.AnkiNoteBuilder
import dev.rizurinn.hiyori.data.anki.AnkiStatus
import dev.rizurinn.hiyori.data.vocabulary.VocabularyCodec
import dev.rizurinn.hiyori.data.vocabulary.VocabularyRecord
import dev.rizurinn.hiyori.data.vocabulary.VocabularyStore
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
import dev.rizurinn.hiyori.data.SubtitleHit
import dev.rizurinn.hiyori.data.SubtitleParser
import dev.rizurinn.hiyori.data.SubtitleWebClient
import dev.rizurinn.hiyori.data.SubtitleWebException
import dev.rizurinn.hiyori.data.AiCacheDb
import dev.rizurinn.hiyori.data.AiTranslationClient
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
    private var vocabularyStore: VocabularyStore? = null
    private val vocabulary: VocabularyStore
        get() = vocabularyStore ?: VocabularyStore(
            activity.applicationContext,
        ) { store.rawLegacyCardsJson() }.also { vocabularyStore = it }
    private val anki = AnkiDroidApi(activity.applicationContext)
    private val io = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "hiyori-dictionary-io").apply { isDaemon = true }
    }
    private var pendingResult: MethodChannel.Result? = null
    private var pendingAction: PendingAction? = null
    private var externalVideoUri: Uri? = initialVideoUri
    private var pendingSubtitleLanguage: StudyLanguage = store.loadLanguage()
    private var pendingSubtitleVideoUri: String? = null
    private var pendingRelinkUri: String? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "bootstrap" -> result.success(bootstrapPayload())
                "pickVideo" -> {
                    pendingRelinkUri = null
                    launchOpenDocument(PendingAction.VIDEO, arrayOf("video/*"), result)
                }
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
                "openSubtitleSearch" -> onIo(result) {
                    subtitleWebClient().search(call.string("query")).map(SubtitleHit::toPayload)
                }
                "kitsunekkoFiles" -> onIo(result) {
                    subtitleWebClient()
                        .kitsunekkoFiles(SubtitleHit.fromMap(call.argumentsMap()))
                        .map(SubtitleHit::toPayload)
                }
                "downloadSubtitle" -> onIo(result) { downloadSubtitle(call) }
                "subtitleSearchUrl" -> result.success(
                    subtitleSearchUrl(call.string("source"), call.string("query")),
                )
                "setJimakuApiKey" -> {
                    store.saveJimakuApiKey(call.string("apiKey").trim().ifBlank { null })
                    result.success(null)
                }
                "setKitsunekkoBaseUrl" -> {
                    store.saveKitsunekkoBaseUrl(call.string("baseUrl"))
                    result.success(null)
                }
                "getSubtitleSourceSettings" -> result.success(subtitleSourceSettingsPayload())
                "saveSubtitleSourceSettings" -> {
                    val args = call.argumentsMap()
                    if (args["clearJimakuApiKey"] == true) {
                        store.saveJimakuApiKey(null)
                    } else {
                        val key = args["jimakuApiKey"]?.toString()?.trim().orEmpty()
                        if (key.isNotEmpty()) store.saveJimakuApiKey(key)
                    }
                    store.saveKitsunekkoBaseUrl(args["kitsunekkoBaseUrl"]?.toString())
                    result.success(subtitleSourceSettingsPayload())
                }
                "explainSentence" -> onIo(result) { explainSentence(call) }
                "aiProfiles" -> onIo(result) { loadAiProfiles() }
                "saveAiProfiles" -> onIo(result) { saveAiProfiles(call) }
                "testAiProfile" -> onIo(result) { testAiProfile(call) }
                "aiConfig" -> onIo(result) {
                    val config = store.loadAiConfig()
                    mapOf(
                        "provider" to config.provider,
                        "apiKey" to config.apiKey,
                        "model" to config.model,
                        "targetLanguage" to config.targetLanguage,
                        "endpoint" to config.endpoint,
                        "configured" to config.isConfigured,
                    )
                }
                "saveAiConfig" -> {
                    val arguments = call.argumentsMap()
                    store.saveAiConfig(
                        AiTranslationClient.AiConfig(
                            provider = (arguments["provider"] as? String).orEmpty()
                                .ifBlank { AiTranslationClient.PROVIDER_GEMINI },
                            apiKey = (arguments["apiKey"] as? String).orEmpty().trim(),
                            model = (arguments["model"] as? String).orEmpty().trim(),
                            targetLanguage = (arguments["targetLanguage"] as? String).orEmpty()
                                .ifBlank { "Bahasa Indonesia" },
                            endpoint = (arguments["endpoint"] as? String).orEmpty().trim(),
                        ),
                    )
                    result.success(null)
                }
                "clearAiCache" -> onIo(result) {
                    aiCache.clear()
                    null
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
                "saveCard" -> onIo(result) {
                    val record = call.toVocabularyRecord()
                    val saved = vocabulary.upsert(record)
                    mapOf(
                        "record" to VocabularyCodec.toMap(saved),
                        "vocabulary" to vocabulary.list().map(VocabularyCodec::toMap),
                    )
                }
                "mineToAnki" -> onIo(result) { mineToAnki(call) }
                "vocabulary" -> onIo(result) {
                    vocabulary.list().map(VocabularyCodec::toMap)
                }
                "deleteVocabulary" -> onIo(result) {
                    vocabulary.delete(call.long("id"))
                    vocabulary.list().map(VocabularyCodec::toMap)
                }
                "setVocabularyState" -> onIo(result) {
                    vocabulary.setState(call.long("id"), call.argument<Number>("state")?.toInt() ?: 0)
                    vocabulary.list().map(VocabularyCodec::toMap)
                }
                "exportVocabularyBackup" -> launchCreateDocument(
                    PendingAction.EXPORT_VOCAB,
                    "application/json",
                    "hiyori-vocabulary.json",
                    result,
                )
                "importVocabularyBackup" -> launchOpenDocument(
                    PendingAction.IMPORT_VOCAB,
                    arrayOf("application/json", "text/plain", "*/*"),
                    result,
                )
                "shareVocabularyCsv" -> {
                    shareVocabularyCsv(call.argument<String>("mapping"))
                    result.success(null)
                }
                "ankiStatus" -> onIo(result) { ankiPayload() }
                "ankiDecks" -> onIo(result) {
                    mapOf(
                        "status" to ankiStatusName(),
                        "decks" to anki.decks().map { mapOf("id" to it.id, "name" to it.name) },
                        "models" to anki.models().map { mapOf("id" to it.id, "name" to it.name) },
                    )
                }
                "ankiFields" -> onIo(result) {
                    mapOf("fields" to anki.fields(call.long("modelId")))
                }
                "ankiRequestPermission" -> {
                    activity.requestPermissions(arrayOf(AnkiDroidApi.PERMISSION), AnkiDroidApi.REQUEST_CODE)
                    result.success(ankiStatusName())
                }
                "ankiExport" -> onIo(result) {
                    exportToAnki(call)
                }
                "setReaderPreferences" -> {
                    call.argument<Number>("fontScale")?.toFloat()?.let(store::saveReaderFontScale)
                    call.argument<Number>("rubyScale")?.toFloat()?.let(store::saveRubyScale)
                    call.argument<Boolean>("furiganaVisible")?.let(store::saveFuriganaVisible)
                    call.argument<Boolean>("pitchVisible")?.let(store::savePitchVisible)
                    result.success(null)
                }
                "setThemeMode" -> {
                    store.saveThemeMode(call.string("mode").ifBlank { "system" })
                    result.success(null)
                }
                "setAnkiMapping" -> {
                    store.saveAnkiMappingJson(call.string("mapping").ifBlank { null })
                    result.success(null)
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
                "openSource" -> openSource(Uri.parse(call.string("uri")), result)
                "relinkSource" -> {
                    pendingRelinkUri = call.string("uri")
                    launchOpenDocument(PendingAction.VIDEO, arrayOf("video/*"), result)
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
                            when (error) {
                                is SubtitleWebException -> error.code
                                else -> "HIYORI_DICTIONARY"
                            },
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
            "vocabulary" to vocabulary.list().map(VocabularyCodec::toMap),
            "readerFontScale" to store.loadReaderFontScale(),
            "rubyScale" to store.loadRubyScale(),
            "furiganaVisible" to store.loadFuriganaVisible(),
            "pitchVisible" to store.loadPitchVisible(),
            "themeMode" to store.loadThemeMode(),
            "ankiMapping" to store.loadAnkiMappingJson(),
            "ankiStatus" to ankiStatusName(),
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
            pendingRelinkUri = null
            result.success(null)
            return true
        }
        if (action == PendingAction.IMPORT_DICTIONARY) {
            importDictionary(uri, result)
            return true
        }
        if (action == PendingAction.EXPORT_VOCAB) {
            onIo(result) { exportVocabulary(uri) }
            return true
        }
        if (action == PendingAction.IMPORT_VOCAB) {
            onIo(result) { importVocabulary(uri) }
            return true
        }
        if (action == PendingAction.SUBTITLE) {
            val language = pendingSubtitleLanguage
            val videoUri = pendingSubtitleVideoUri
            pendingSubtitleVideoUri = null
            persistPermission(
                uri,
                data?.flags ?: Intent.FLAG_GRANT_READ_URI_PERMISSION,
                write = false,
            )
            // A 20 000-cue track must be read and parsed off the UI thread.
            onIo(result) {
                val payload = subtitlePayload(uri, language)
                var durablePath: String? = null
                videoUri?.let { sourceUri ->
                    val displayName = payload["name"] as? String ?: "subtitle"
                    val durable = copySubtitleToDurable(sourceUri, uri, displayName)
                    durablePath = durable?.absolutePath
                    store.recordSourceSubtitle(
                        Uri.parse(sourceUri),
                        displayName,
                        uri.toString(),
                        durable?.absolutePath,
                    )
                }
                payload + mapOf("subtitlePath" to durablePath)
            }
            return true
        }
        if (action == PendingAction.IMPORT_CARDS) {
            onIo(result) { importCards(uri) }
            return true
        }
        if (action == PendingAction.EXPORT_JSON) {
            onIo(result) { exportCards(uri, CardFormat.JSON) }
            return true
        }
        if (action == PendingAction.EXPORT_CSV) {
            onIo(result) { exportCards(uri, CardFormat.CSV) }
            return true
        }
        runCatching {
            when (action) {
                PendingAction.VIDEO -> {
                    persistPermission(
                        uri,
                        data?.flags ?: Intent.FLAG_GRANT_READ_URI_PERMISSION,
                        write = false,
                    )
                    val payload = videoPayload(uri)
                    store.recordSource(uri, payload["title"] as? String ?: "")
                    // A relink replaces the dead entry instead of leaving a second dead row behind.
                    val replaced = pendingRelinkUri.also { pendingRelinkUri = null }
                    if (replaced != null && replaced != uri.toString()) {
                        store.removeSource(replaced)
                        payload + ("replacedUri" to replaced)
                    } else {
                        payload
                    }
                }
                PendingAction.SUBTITLE,
                PendingAction.IMPORT_CARDS,
                PendingAction.EXPORT_JSON,
                PendingAction.EXPORT_CSV -> error("handled before")
                PendingAction.IMPORT_DICTIONARY -> error("handled before")
                PendingAction.EXPORT_VOCAB -> exportVocabulary(uri)
                PendingAction.IMPORT_VOCAB -> importVocabulary(uri)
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

    private fun videoPayload(uri: Uri): Map<String, Any?> {
        val saved = store.loadSource(uri.toString())
        val durableFile = saved?.subtitlePath?.let(::File)?.takeIf { it.canRead() }
        val subtitleUri = durableFile?.let { Uri.fromFile(it).toString() } ?: saved?.subtitleUri
        return mapOf(
            "uri" to uri.toString(),
            "title" to (uri.lastPathSegment ?: "Local video").substringAfterLast('/'),
            "resumeMs" to store.loadPlaybackPosition(uri),
            "subtitleName" to saved?.subtitleName,
            "subtitleUri" to subtitleUri,
            "subtitlePath" to durableFile?.absolutePath,
            // A saved subtitle whose grant was revoked must not silently disappear from the entry.
            "subtitleReadable" to (subtitleUri?.let { canRead(Uri.parse(it)) } ?: true),
        )
    }

    /**
     * Reopens a library entry. The persisted SAF grant is checked before playback so a revoked
     * permission or a moved file becomes an actionable error instead of a black player.
     */
    private fun openSource(uri: Uri, result: MethodChannel.Result) {
        io.execute {
            val saved = store.loadSource(uri.toString())
            val readable = canRead(uri)
            activity.runOnUiThread {
                if (readable) {
                    if (saved != null) store.recordSource(uri, saved.title)
                    result.success(videoPayload(uri))
                } else {
                    result.error(
                        "SOURCE_UNREADABLE",
                        "File \"${saved?.title ?: uri.lastPathSegment ?: "video"}\" tidak dapat " +
                            "dibaca lagi: izin akses dicabut atau file dipindah. Pilih ulang file.",
                        mapOf(
                            "uri" to uri.toString(),
                            "title" to saved?.title,
                            "subtitleUri" to saved?.subtitleUri,
                        ),
                    )
                }
            }
        }
    }

    private fun canRead(uri: Uri): Boolean = runCatching {
        when (uri.scheme) {
            null, "file" -> uri.path?.let { File(it).canRead() } ?: false
            else -> activity.contentResolver.openInputStream(uri)?.use { it.read() } != null
        }
    }.getOrDefault(false)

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

    /** Fresh client per call so a just-saved Jimaku key takes effect immediately. */
    private fun subtitleWebClient(): SubtitleWebClient =
        SubtitleWebClient(
            jimakuApiKey = store.loadJimakuApiKey(),
            kitsunekkoBaseUrl = store.loadKitsunekkoBaseUrl(),
        )

    private fun subtitleSourceSettingsPayload(): Map<String, Any?> = mapOf(
        "jimakuApiKeySet" to !store.loadJimakuApiKey().isNullOrBlank(),
        "kitsunekkoBaseUrl" to store.loadKitsunekkoBaseUrl(),
        "defaultKitsunekkoBaseUrl" to SubtitleWebClient.DEFAULT_KITSU_NEKKO_URL,
    )

    private var aiCacheStore: AiCacheDb? = null
    private val aiCache: AiCacheDb
        get() = aiCacheStore ?: AiCacheDb.open(activity.applicationContext).also { aiCacheStore = it }
    private val aiClient = AiTranslationClient()

    /** Cached-first sentence explanation with multi-platform fallback (Phase 6):
     * a cache hit answers offline with zero API spend; a miss walks the enabled
     * platforms in priority order until one answers.
     */
    private fun explainSentence(call: MethodCall): Map<String, Any?> {
        val profiles = store.loadAiProfiles()
        val targetLanguage = store.loadAiTargetLanguage()
        if (profiles.none { it.enabled && it.isConfigured }) {
            throw IllegalStateException("AI belum dikonfigurasi. Tambahkan platform di Pengaturan.")
        }
        val sentence = call.string("sentence")
        val surface = call.string("surface")
        val reading = call.string("reading")
        val primary = profiles.first { it.enabled && it.isConfigured }
        val key = AiCacheDb.cacheKey(sentence, primary.model, targetLanguage)
        aiCache.get(key)?.let { hit ->
            return mapOf(
                "cached" to true,
                "platform" to primary.name,
                "translation" to hit.translation,
                "nuance" to hit.nuance,
                "grammar" to hit.grammar,
            )
        }
        val result = aiClient.explainWithFallback(
            profiles,
            targetLanguage,
            sentence,
            surface,
            reading,
        )
        aiCache.put(key, result.explanation)
        return mapOf(
            "cached" to false,
            "platform" to result.profileName,
            "translation" to result.explanation.translation,
            "nuance" to result.explanation.nuance,
            "grammar" to result.explanation.grammar,
        )
    }

    private fun loadAiProfiles(): Map<String, Any?> = mapOf(
        "profiles" to store.loadAiProfiles().map(AiTranslationClient.AiProfile::toPayload),
        "targetLanguage" to store.loadAiTargetLanguage(),
    )

    private fun saveAiProfiles(call: MethodCall): Map<String, Any?> {
        val args = call.argumentsMap()
        val incoming = (args["profiles"] as? List<*>) ?: emptyList<Any>()
        val profiles = incoming.mapNotNull { item ->
            (item as? Map<*, *>)?.let { map ->
                AiTranslationClient.AiProfile(
                    id = map["id"]?.toString()?.takeIf { it.isNotBlank() }
                        ?: "p${System.nanoTime()}",
                    name = map["name"]?.toString()?.trim()?.ifBlank { "Platform" } ?: "Platform",
                    provider = map["provider"]?.toString() ?: AiTranslationClient.PROVIDER_GEMINI,
                    apiKey = map["apiKey"]?.toString().orEmpty(),
                    model = map["model"]?.toString()?.trim().orEmpty(),
                    baseUrl = map["baseUrl"]?.toString()?.trim().orEmpty(),
                    enabled = map["enabled"] != false,
                )
            }
        }
        val targetLanguage = args["targetLanguage"]?.toString()?.ifBlank { "Bahasa Indonesia" }
            ?: "Bahasa Indonesia"
        require(profiles.isNotEmpty()) { "Minimal satu platform AI harus ada." }
        store.saveAiProfiles(profiles, targetLanguage)
        return loadAiProfiles()
    }

    /** Real "Tes Respons" request against one profile, on the IO executor. */
    private fun testAiProfile(call: MethodCall): Map<String, Any?> {
        val args = call.argumentsMap()
        val profile = AiTranslationClient.AiProfile(
            id = args["id"]?.toString().orEmpty().ifBlank { "test" },
            name = args["name"]?.toString()?.ifBlank { "Tes" } ?: "Tes",
            provider = args["provider"]?.toString() ?: AiTranslationClient.PROVIDER_GEMINI,
            apiKey = args["apiKey"]?.toString().orEmpty(),
            model = args["model"]?.toString()?.trim().orEmpty(),
            baseUrl = args["baseUrl"]?.toString()?.trim().orEmpty(),
            enabled = true,
        )
        require(profile.isConfigured) { "Isi API key dan model terlebih dahulu." }
        return aiClient.testProfile(profile, store.loadAiTargetLanguage())
    }

    /** Browser fallback for sources without a usable REST or directory API. */
    private fun subtitleSearchUrl(source: String, rawQuery: String): String {
        val query = rawQuery.substringBeforeLast('.').trim()
        val encoded = query.takeIf { it.isNotEmpty() }?.let(Uri::encode)
        return when (source.lowercase()) {
            "jimaku" -> "https://jimaku.cc/" + (encoded?.let { "?query=$it" } ?: "")
            "kitsunekko" -> store.loadKitsunekkoBaseUrl()
            else -> "https://github.com/orgs/Nekomoekissaten-SUB/projects/1" +
                (encoded?.let { "?query=$it" } ?: "")
        }
    }

    /** Downloads an online subtitle, parses it, links it to the library entry. */
    private fun downloadSubtitle(call: MethodCall): Map<String, Any?> {
        val hit = SubtitleHit.fromMap(call.argumentsMap())
        require(hit.url.startsWith("http")) { "Pilih berkas subtitle yang ingin diunduh." }
        val directory = File(activity.applicationContext.filesDir, SUBTITLES_DIR)
        val downloaded = subtitleWebClient().download(hit, directory)
        val files = if (downloaded.file.extension.lowercase() == "zip") {
            subtitleWebClient().extractSubtitles(downloaded.file, directory)
        } else {
            listOf(downloaded.file)
        }
        val downloadedFile = files.first()
        val videoUri = call.string("videoUri")
        val file = if (videoUri.isNotBlank()) {
            moveSubtitleForSource(videoUri, downloadedFile)
        } else {
            downloadedFile
        }
        val uri = Uri.fromFile(file)
        val payload = try {
            subtitlePayload(uri, call.language())
        } catch (error: Throwable) {
            runCatching { file.delete() }
            throw error
        }
        val durablePath = file.absolutePath
        if (videoUri.isNotBlank()) {
            store.recordSourceSubtitle(
                Uri.parse(videoUri),
                file.name,
                uri.toString(),
                durablePath,
            )
        }
        return payload + mapOf("linked" to videoUri.isNotBlank(), "subtitlePath" to durablePath)
    }

    private fun sourceSubtitleId(videoUri: String): String =
        Integer.toUnsignedString(videoUri.hashCode(), 16)

    private fun durableSubtitleTarget(videoUri: String, displayName: String): File {
        val directory = File(activity.applicationContext.filesDir, SUBTITLES_DIR)
        if (!directory.exists()) directory.mkdirs()
        val rawName = displayName.substringAfterLast('/').substringAfterLast('\\')
        val safeName = rawName
            .replace(Regex("[^A-Za-z0-9._-]"), "_")
            .trim('_', '.')
            .ifBlank { "subtitle.ass" }
        return File(directory, "${sourceSubtitleId(videoUri)}_$safeName")
    }

    private fun copySubtitleToDurable(videoUri: String, source: Uri, displayName: String): File? {
        if (videoUri.isBlank()) return null
        val target = durableSubtitleTarget(videoUri, displayName)
        return runCatching {
            val input = when (source.scheme) {
                null, "file" -> source.path?.let { File(it).inputStream() }
                else -> activity.contentResolver.openInputStream(source)
            } ?: return@runCatching null
            input.use { from ->
                target.outputStream().use { to -> from.copyTo(to) }
            }
            target
        }.getOrNull()
    }

    private fun moveSubtitleForSource(videoUri: String, file: File): File {
        val target = durableSubtitleTarget(videoUri, file.name)
        if (target.absolutePath == file.absolutePath) return file
        return runCatching {
            file.copyTo(target, overwrite = true)
            runCatching { file.delete() }
            target
        }.getOrDefault(file)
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

    private fun readText(uri: Uri, maxChars: Int, label: String): String =
        BoundedTextReader.read(
            { activity.contentResolver.openInputStream(uri) },
            maxChars,
            label,
        )

    private fun persistPermission(uri: Uri, intentFlags: Int, write: Boolean) {
        runCatching {
            val desired = if (write) Intent.FLAG_GRANT_WRITE_URI_PERMISSION else Intent.FLAG_GRANT_READ_URI_PERMISSION
            val takeFlags = (intentFlags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)) or desired
            activity.contentResolver.takePersistableUriPermission(uri, takeFlags)
        }
    }


    private fun ankiStatusName(): String = when (val status = anki.status()) {
        AnkiStatus.Ready -> "ready"
        AnkiStatus.NotInstalled -> "notInstalled"
        AnkiStatus.PermissionMissing -> "permissionMissing"
        is AnkiStatus.Error -> "error:" + status.message
    }

    private fun ankiPayload(): Map<String, Any?> = mapOf(
        "status" to ankiStatusName(),
        "decks" to anki.decks().map { mapOf("id" to it.id, "name" to it.name) },
        "models" to anki.models().map { mapOf("id" to it.id, "name" to it.name) },
        "mapping" to store.loadAnkiMappingJson(),
    )

    private fun mappingFrom(raw: String?): AnkiFieldMapping {
        val json = raw ?: store.loadAnkiMappingJson() ?: return AnkiFieldMapping()
        val map = dev.rizurinn.hiyori.data.dictionary.MiniJson.objectOrNull(json)
            ?: return AnkiFieldMapping()
        val fields = LinkedHashMap<AnkiField, String>()
        (map["fields"] as? Map<*, *>)?.forEach { (key, value) ->
            AnkiField.fromKey(key?.toString())?.let { field ->
                val name = value?.toString().orEmpty()
                if (name.isNotBlank()) fields[field] = name
            }
        }
        return AnkiFieldMapping(
            deckName = map["deckName"]?.toString()?.ifBlank { null } ?: AnkiFieldMapping.DEFAULT_DECK,
            noteType = map["noteType"]?.toString()?.ifBlank { null } ?: AnkiFieldMapping.DEFAULT_NOTE_TYPE,
            fields = fields,
        )
    }

    /**
     * Exports the selected (or every) mined word to AnkiDroid. When AnkiDroid is
     * missing or unpermissioned the caller gets a [fallback] flag plus the TSV
     * deck, so the UI can offer a share sheet instead of failing.
     */
    /**
     * Mines one card straight into AnkiDroid with rich media: trims the cue
     * audio (`.m4a`) and grabs the cue-start frame (`.jpg`) from the active
     * video, imports both through AnkiDroid's media collection, and adds the
     * note with the configured field mapping (`Audio` / `Image` / AI fields).
     *
     * Degrades gracefully: a silent video skips the audio field, an undecodable
     * frame skips the image field, and without AnkiDroid the caller still gets
     * the TSV fallback with the same text fields.
     */
    private fun mineToAnki(call: MethodCall): Map<String, Any?> {
        val record = call.toVocabularyRecord()
        require(record.expression.isNotBlank() || record.sentence.isNotBlank()) {
            "Kartu kosong: pilih kata atau kalimat dulu."
        }
        val mapping = mappingFrom(call.argument<String>("mapping"))
        val withMedia = call.bool("withMedia") || call.argumentsMap()["withMedia"] == null
        val extractor = AnkiMediaExtractor(activity.applicationContext)
        extractor.pruneStale()

        var audioName: String? = null
        var imageName: String? = null
        var audioPath: String? = null
        var imagePath: String? = null
        val status = anki.status()

        val videoUri = externalVideoUri
        if (status == AnkiStatus.Ready && withMedia && videoUri != null) {
            val audio = runCatching { extractor.clipAudio(videoUri, record.startMs, record.endMs) }.getOrNull()
            val frame = runCatching { extractor.frame(videoUri, record.startMs) }.getOrNull()
            audioPath = audio?.path
            imagePath = frame?.path
            audio?.let { file ->
                audioName = mediaUri(file)?.let { uri ->
                    anki.addMedia(uri, file.name, "audio/mp4").getOrNull()
                }
            }
            frame?.let { file ->
                imageName = mediaUri(file)?.let { uri ->
                    anki.addMedia(uri, file.name, "image/jpeg").getOrNull()
                }
            }
        }

        if (status != AnkiStatus.Ready) {
            return mapOf(
                "status" to ankiStatusName(),
                "fallback" to true,
                "deck" to tsvDeck(listOf(record), mapping),
                "exported" to 0,
                "audio" to audioPath,
                "image" to imagePath,
            )
        }
        val deck = anki.decks().firstOrNull { it.name == mapping.deckName }
            ?: anki.decks().firstOrNull()
            ?: return mapOf("status" to "noDeck", "fallback" to true, "exported" to 0)
        val model = anki.models().firstOrNull { it.name == mapping.noteType }
            ?: anki.models().firstOrNull()
            ?: return mapOf("status" to "noDeck", "fallback" to true, "exported" to 0)
        val notes = anki.fields(model.id)
        val media = AnkiNoteBuilder.MinedMedia(audioFileName = audioName, imageFileName = imageName)
        val values = AnkiNoteBuilder.orderedValues(record, mapping, notes, media)
        return anki.addNote(deck.id, model.id, values).fold(
            onSuccess = {
                mapOf(
                    "status" to "ready",
                    "fallback" to false,
                    "exported" to 1,
                    "noteId" to it,
                    "deckName" to deck.name,
                    "audio" to audioName,
                    "image" to imageName,
                    "audioPath" to audioPath,
                    "imagePath" to imagePath,
                )
            },
            onFailure = { error ->
                mapOf(
                    "status" to "error",
                    "fallback" to true,
                    "exported" to 0,
                    "error" to error.message,
                    "deck" to tsvDeck(listOf(record), mapping),
                )
            },
        )
    }

    private fun mediaUri(file: File): Uri? = runCatching {
        androidx.core.content.FileProvider.getUriForFile(
            activity.applicationContext,
            "${activity.packageName}.fileprovider",
            file,
        )
    }.getOrNull()

    private fun exportToAnki(call: MethodCall): Map<String, Any?> {
        val mapping = mappingFrom(call.argument<String>("mapping"))
        val ids = (call.argument<List<*>>("ids") ?: emptyList<Any?>())
            .mapNotNull { (it as? Number)?.toLong() }
        val all = vocabulary.list()
        val records = if (ids.isEmpty()) all else all.filter { it.id in ids }

        val status = anki.status()
        if (status != AnkiStatus.Ready) {
            return mapOf(
                "status" to ankiStatusName(),
                "fallback" to true,
                "deck" to tsvDeck(records, mapping),
                "exported" to 0,
                "total" to records.size,
            )
        }

        val deck = anki.decks().firstOrNull { it.name == mapping.deckName }
            ?: anki.decks().firstOrNull()
        val model = anki.models().firstOrNull { it.name == mapping.noteType }
            ?: anki.models().firstOrNull()
        if (deck == null || model == null) {
            return mapOf(
                "status" to "noDeck",
                "fallback" to true,
                "deck" to tsvDeck(records, mapping),
                "exported" to 0,
                "total" to records.size,
            )
        }
        val noteFields = anki.fields(model.id)
        var exported = 0
        var firstError: String? = null
        records.forEach { record ->
            val values = AnkiNoteBuilder.orderedValues(record, mapping, noteFields)
            val outcome = anki.addNote(deck.id, model.id, values)
            outcome.onSuccess { exported++ }
                .onFailure { if (firstError == null) firstError = it.message }
        }
        return mapOf(
            "status" to if (firstError == null) "ready" else "partial",
            "fallback" to false,
            "exported" to exported,
            "total" to records.size,
            "deck" to "",
            "deckName" to deck.name,
            "error" to firstError,
        )
    }

    private fun tsvDeck(records: List<VocabularyRecord>, mapping: AnkiFieldMapping): String =
        buildString {
            appendLine(AnkiNoteBuilder.tsvHeader(mapping))
            records.forEach { appendLine(AnkiNoteBuilder.tsvRow(it, mapping)) }
        }

    private fun shareVocabularyCsv(rawMapping: String?) {
        val mapping = mappingFrom(rawMapping)
        val deck = tsvDeck(vocabulary.list(), mapping)
        val share = Intent(Intent.ACTION_SEND).apply {
            type = "text/csv"
            putExtra(Intent.EXTRA_SUBJECT, "Hiyori vocabulary deck")
            putExtra(Intent.EXTRA_TEXT, deck)
        }
        activity.startActivity(Intent.createChooser(share, "Export vocabulary deck"))
    }

    private fun exportVocabulary(uri: Uri): Map<String, Any?> {
        val records = vocabulary.list()
        val json = VocabularyCodec.toJson(records)
        activity.contentResolver.openOutputStream(uri, "wt")
            ?.bufferedWriter(Charsets.UTF_8)
            ?.use { it.write(json) }
            ?: error("Lokasi ekspor tidak dapat ditulis.")
        persistPermission(uri, Intent.FLAG_GRANT_WRITE_URI_PERMISSION, write = true)
        return mapOf("exported" to records.size, "uri" to uri.toString())
    }

    private fun importVocabulary(uri: Uri): Map<String, Any?> {
        val json = readText(uri, MAX_CARD_FILE_CHARS, "Backup kosakata")
        val records = VocabularyCodec.fromJson(json)
        require(records.isNotEmpty()) { "Backup tidak berisi kartu kosakata yang valid." }
        val total = vocabulary.replaceAll(records)
        return mapOf(
            "imported" to records.size,
            "total" to total,
            "vocabulary" to vocabulary.list().map(VocabularyCodec::toMap),
        )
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
        io.execute {
            vocabularyStore?.close()
            dictionary.close()
        }
        io.shutdown()
    }

    private enum class PendingAction {
        VIDEO,
        SUBTITLE,
        IMPORT_CARDS,
        EXPORT_JSON,
        EXPORT_CSV,
        IMPORT_DICTIONARY,
        EXPORT_VOCAB,
        IMPORT_VOCAB,
    }

    private enum class CardFormat { JSON, CSV }

    private companion object {
        const val CHANNEL = "dev.rizurinn.hiyori/app"
        const val SUBTITLES_DIR = "subtitles"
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

private fun MethodCall.toVocabularyRecord(): VocabularyRecord {
    val map = argumentsMap()
    return VocabularyRecord(
        id = long("id"),
        expression = string("expression"),
        reading = string("reading"),
        pitchAccent = (map["pitchAccent"] as? List<*>)?.mapNotNull { (it as? Number)?.toInt() }.orEmpty(),
        meaning = string("meaning"),
        sentence = string("sentence"),
        sourceTitle = string("sourceTitle"),
        startMs = long("startMs"),
        endMs = long("endMs"),
        language = string("language").ifBlank { "JAPANESE" },
        learningState = (map["learningState"] as? Number)?.toInt() ?: 0,
        aiTranslation = string("aiTranslation"),
    )
}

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
