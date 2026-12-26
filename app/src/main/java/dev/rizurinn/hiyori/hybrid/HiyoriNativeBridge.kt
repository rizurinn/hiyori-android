package dev.rizurinn.hiyori.hybrid

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import java.io.File
import dev.rizurinn.hiyori.data.AjattCatalog
import dev.rizurinn.hiyori.data.ImmersionStats
import dev.rizurinn.hiyori.data.backup.HiyoriBackup
import dev.rizurinn.hiyori.data.scan.MediaScanner
import dev.rizurinn.hiyori.data.scan.ScanLibrary
import dev.rizurinn.hiyori.data.scan.ScannedVideo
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
    private val scanner = MediaScanner(activity.applicationContext, store)
    private val io = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "hiyori-dictionary-io").apply { isDaemon = true }
    }
    // Slow catalogues must not hold up the dictionary, the player or other results.
    private val aiIo = Executors.newSingleThreadExecutor()
    private val catalogIo = Executors.newFixedThreadPool(4)
    private val ajatt = AjattCatalog(activity.cacheDir)
    private val sources = listOf("ajatt", "jimaku")
    private var pendingResult: MethodChannel.Result? = null
    private var pendingAction: PendingAction? = null
    private var pendingAnkiPermission: MethodChannel.Result? = null
    private var pendingVideoPermission: MethodChannel.Result? = null
    private var pendingBackupKeys = false
    private var pendingExportText: String? = null
    private var externalVideoUri: Uri? = initialVideoUri
    private var pendingSubtitleLanguage: StudyLanguage = store.loadLanguage()
    private var pendingSubtitleVideoUri: String? = null
    private var pendingRelinkUri: String? = null

    init {
        channel.setMethodCallHandler(this)
        // A video shared in while the app was cold arrives as the launch
        // intent; keep its read grant across restarts when the sender allows it.
        initialVideoUri?.let { uri ->
            persistPermission(
                uri,
                activity.intent?.flags ?: Intent.FLAG_GRANT_READ_URI_PERMISSION,
                write = false,
            )
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "bootstrap" -> {
                    // Load the index now so the first subtitle search does not wait for it.
                    if (store.subtitleSourceEnabled("ajatt")) catalogIo.execute { runCatching { ajatt.refresh() } }
                    onIo(result) { bootstrapPayload() }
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
                "parseSubtitle" -> onIo(result) { subtitlePayload(Uri.parse(call.string("uri")), call.language()) }
                // Two different jobs used to share this method name: opening the
                // provider's catalogue in the browser (`openSubtitleSearch`, this
                // handler) and running the in-app search (`searchSubtitles`). The
                // in-app search overwrote the handler, so the catalogue button
                // silently did nothing.
                "openSubtitleSearch" -> {
                    val url = subtitleSearchUrl(call.string("source"), call.string("query"))
                    try {
                        activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                        result.success(null)
                    } catch (error: android.content.ActivityNotFoundException) {
                        result.error(
                            "NO_BROWSER",
                            "Tidak ada browser untuk membuka katalog subtitle.",
                            null,
                        )
                    }
                }
                "searchSubtitles" -> onIo(result, catalogIo) {
                    val source = call.string("source")
                    val query = call.string("query").trim()
                    require(query.isNotBlank()) { "Masukkan judul." }
                    require(source in sources && store.subtitleSourceEnabled(source)) { "Sumber tidak aktif." }
                    val hits = when (source) {
                        "ajatt" -> ajatt.search(query)
                        else -> {
                            require(!store.loadJimakuApiKey().isNullOrBlank()) { "Atur kunci Jimaku dahulu." }
                            val episode = call.argument<Number>("episode")?.toInt()?.takeIf { it >= 0 }
                            subtitleWebClient().searchJimaku(query, episode)
                        }
                    }
                    hits.map(SubtitleHit::toPayload)
                }
                "subtitleFiles" -> onIo(result, catalogIo) {
                    val hit = SubtitleHit.fromMap(call.argumentsMap())
                    require(hit.isDirectory && hit.source == "ajatt" && store.subtitleSourceEnabled("ajatt")) { "Judul tidak tersedia." }
                    ajatt.files(hit).map(SubtitleHit::toPayload)
                }
                "downloadSubtitle" -> onIo(result) { downloadSubtitle(call) }
                "selectSubtitleFile" -> onIo(result) { selectSubtitleFile(call) }
                "subtitleSearchUrl" -> result.success(
                    subtitleSearchUrl(call.string("source"), call.string("query")),
                )
                "setJimakuApiKey" -> {
                    store.saveJimakuApiKey(call.string("apiKey").trim().ifBlank { null })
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
                    for (source in sources) {
                        (args["${source}Enabled"] as? Boolean)?.let { store.saveSubtitleSourceEnabled(source, it) }
                    }
                    result.success(subtitleSourceSettingsPayload())
                }
                "explainSentence" -> onIo(result, aiIo) { explainSentence(call) }
                "translateSubtitles" -> onIo(result, catalogIo) { translateSubtitles(call) }
                "setAutoTranslate" -> {
                    store.saveAutoTranslate(call.bool("enabled"))
                    result.success(null)
                }
                "aiProfiles" -> onIo(result) { loadAiProfiles() }
                "saveAiProfiles" -> onIo(result) { saveAiProfiles(call) }
                "testAiProfile" -> onIo(result, aiIo) { testAiProfile(call) }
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
                "clearAiCache" -> onIo(result, aiIo) {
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
                    val text = call.string("text")
                    val tokens = if (call.language() == StudyLanguage.JAPANESE) {
                        dev.rizurinn.hiyori.data.OfflineReadings.tokenize(text)
                    } else {
                        if (!dictionary.isDatabaseReady()) dictionary.ensureReady()
                        dictionary.tokenize(text)
                    }
                    tokens.map { it.toWordToken().toPayload() }
                }
                "lookup" -> onIo(result) {
                    if (!dictionary.isDatabaseReady()) dictionary.ensureReady()
                    val surface = call.string("surface")
                    val pos = call.string("partOfSpeech").takeIf { it.isNotBlank() }
                        ?.let(PartOfSpeech::fromWire)
                    lookupResult(surface, pos, call.string("baseForm")).toPayload()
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
                "dictionaries" -> onIo(result) { dictionaryList() }
                "setDictionaryEnabled" -> onIo(result) {
                    dictionary.setDictionaryEnabled(call.long("id"), call.bool("enabled"))
                    dictionaryList()
                }
                "deleteDictionary" -> onIo(result) {
                    dictionary.deleteDictionary(call.long("id"))
                    dictionaryList()
                }
                "downloadDictionary" -> onIo(result, catalogIo) {
                    if (!dictionary.isDatabaseReady()) dictionary.ensureReady()
                    dictionary.downloadJmdict { emitProgress("import", it) }
                    dictionaryList()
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
                        "vocabulary" to vocabularyList(),
                    )
                }
                "mineToAnki" -> onIo(result) { mineToAnki(call) }
                "vocabulary" -> onIo(result) {
                    vocabularyList()
                }
                "deleteVocabulary" -> onIo(result) {
                    vocabulary.delete(call.long("id"))
                    vocabularyList()
                }
                "setVocabularyState" -> onIo(result) {
                    vocabulary.setState(call.long("id"), call.argument<Number>("state")?.toInt() ?: 0)
                    vocabularyList()
                }
                "exportSubtitle" -> {
                    pendingExportText = call.string("text")
                    launchCreateDocument(PendingAction.EXPORT_SUBTITLE, "application/x-subrip", call.string("name"), result)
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
                    mapOf("fields" to anki.models().firstOrNull { it.id == call.long("modelId") }?.fields.orEmpty())
                }
                "ankiRequestPermission" -> if (anki.status() != AnkiStatus.PermissionMissing || pendingAnkiPermission != null) {
                    result.success(ankiStatusName())
                } else {
                    pendingAnkiPermission = result
                    activity.requestPermissions(arrayOf(AnkiDroidApi.PERMISSION), AnkiDroidApi.REQUEST_CODE)
                }
                "ankiExport" -> onIo(result) {
                    exportToAnki(call)
                }
                "syncAnki" -> onIo(result, catalogIo) {
                    val status = ankiStatusName()
                    if (status != "ready") return@onIo mapOf("status" to status)
                    val states = anki.progress(mappingFrom(call.argument<String>("mapping")))
                    // The cards belong to the dictionary thread; AnkiDroid may take a while to answer.
                    io.submit(
                        java.util.concurrent.Callable {
                            mapOf(
                                "status" to status,
                                "changed" to vocabulary.applyReviews(states),
                                "vocabulary" to vocabularyList(),
                            )
                        },
                    ).get()
                }
                "recordActivity" -> onIo(result) {
                    vocabulary.addActivity(
                        java.time.LocalDate.now(),
                        call.long("watchMs").coerceAtLeast(0L),
                        call.long("lines").toInt().coerceAtLeast(0),
                    )
                    null
                }
                "immersionStats" -> onIo(result) {
                    ImmersionStats.days(vocabulary.activity(), vocabulary.list().map { it.createdAt }, java.time.LocalDate.now())
                        .map { mapOf("date" to it.date.toString(), "watchMs" to it.watchMs, "lines" to it.lines, "words" to it.words) }
                }
                "exportBackup" -> {
                    pendingBackupKeys = call.bool("includeKeys")
                    launchCreateDocument(PendingAction.EXPORT_BACKUP, "application/zip", backupName(), result)
                }
                "shareBackup" -> onIo(result) {
                    val directory = File(activity.cacheDir, "backup").apply { deleteRecursively(); mkdirs() }
                    val file = File(directory, backupName())
                    file.outputStream().use { backup().write(it, call.bool("includeKeys")) }
                    val uri = mediaUri(file) ?: error("Cadangan tidak dapat dibagikan.")
                    val share = Intent(Intent.ACTION_SEND).setType("application/zip").putExtra(Intent.EXTRA_STREAM, uri)
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    activity.runOnUiThread { activity.startActivity(Intent.createChooser(share, "Bagikan cadangan Hiyori")) }
                    null
                }
                "importBackup" -> launchOpenDocument(
                    PendingAction.IMPORT_BACKUP,
                    arrayOf("application/zip", "application/x-zip-compressed", "application/octet-stream"),
                    result,
                )
                "scanSettings" -> onIo(result, catalogIo) { scanPayload() }
                "saveScanSettings" -> onIo(result, catalogIo) {
                    val settings = store.loadScanSettings()
                    store.saveScanSettings(
                        settings.copy(
                            gallery = call.argument<Boolean>("gallery") ?: settings.gallery,
                            minDurationMs = call.argument<Number>("minDurationMs")?.toLong() ?: settings.minDurationMs,
                            keywords = call.argument<List<*>>("keywords")?.map { it.toString() } ?: settings.keywords,
                            folders = settings.folders - call.string("removeFolder"),
                            excludedFolders = settings.excludedFolders - call.string("removeExcluded"),
                        ),
                    )
                    if (call.bool("showHidden")) store.saveHiddenVideos(emptySet())
                    scanPayload()
                }
                "pickScanFolder" -> {
                    val action = if (call.bool("exclude")) PendingAction.EXCLUDE_FOLDER else PendingAction.SCAN_FOLDER
                    if (reservePicker(action, result)) {
                        activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), REQUEST_DOCUMENT)
                    }
                }
                "requestVideoAccess" -> if (scanner.galleryAccess() == "full" || pendingVideoPermission != null) {
                    result.success(scanner.galleryAccess())
                } else {
                    pendingVideoPermission = result
                    activity.requestPermissions(scanner.videoPermissions().toTypedArray(), REQUEST_VIDEO_PERMISSION)
                }
                "openAllFilesAccess" -> {
                    val own = Intent(
                        android.provider.Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                        Uri.parse("package:${activity.packageName}"),
                    )
                    runCatching { activity.startActivity(own) }.recoverCatching {
                        activity.startActivity(Intent(android.provider.Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
                    }.getOrThrow()
                    result.success(null)
                }
                "scanMedia" -> onIo(result, catalogIo) {
                    val relinks = scanner.scan(store.loadSources())
                    // Library entries are written on the UI thread everywhere else too.
                    activity.runOnUiThread { relinks.forEach { (from, video) -> store.moveSource(from, video.uri, video.name) } }
                    val videos = scanner.videos()
                    mapOf("videos" to videos.size, "subtitles" to videos.count { it.subtitleUri != null })
                }
                "setReaderPreferences" -> {
                    call.argument<Boolean>("hideKnown")?.let(store::saveHideKnownReadings)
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
                    store.saveSubtitleDisplay(call.argument("languages"), call.argument("placement"), call.argument("blur"))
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
                    scanner.hide(call.string("uri"))
                    result.success(mapOf("sources" to libraryPayload()))
                }
                "refreshSources" -> result.success(mapOf("sources" to libraryPayload()))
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
    private fun <T> onIo(result: MethodChannel.Result, executor: java.util.concurrent.Executor = io, work: () -> T) {
        executor.execute {
            val outcome = runCatching(work)
            activity.runOnUiThread {
                outcome
                    .onSuccess(result::success)
                    .onFailure { error ->
                        result.error(
                            when (error) {
                                is SubtitleWebException -> error.code
                                is AiTranslationClient.AiClientException -> error.code
                                is java.net.SocketTimeoutException -> SubtitleWebClient.CODE_TIMEOUT
                                is java.io.IOException -> SubtitleWebClient.CODE_OFFLINE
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

    private fun dictionaryList(): List<Map<String, Any?>> {
        if (!dictionary.isDatabaseReady()) dictionary.ensureReady()
        return dictionary.dictionaries().map(DictionaryInfo::toPayload)
    }

    private fun vocabularyList(): List<Map<String, Any?>> =
        vocabulary.list().map(VocabularyCodec::toMap)

    private fun dictionaryStatus(): Map<String, Any?> = mapOf(
        "ready" to dictionary.isReady(),
        "dictionaries" to dictionaryList(),
    )

    private fun lookupResult(surface: String, partOfSpeech: PartOfSpeech?, lemma: String): LookupResult {
        val hits = dictionary.lookup(surface, partOfSpeech, lemma)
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
            "vocabulary" to vocabularyList(),
            "readerFontScale" to store.loadReaderFontScale(),
            "rubyScale" to store.loadRubyScale(),
            "furiganaVisible" to store.loadFuriganaVisible(),
            "pitchVisible" to store.loadPitchVisible(),
            "themeMode" to store.loadThemeMode(),
            "autoTranslate" to store.loadAutoTranslate(),
            "subtitleDisplay" to store.loadSubtitleDisplay(),
            "ankiMapping" to store.loadAnkiMappingJson(),
            "ankiStatus" to ankiStatusName(),
            "hideKnownReadings" to store.loadHideKnownReadings(),
            "sources" to libraryPayload(),
            "externalVideo" to externalVideoUri?.let(::videoPayload),
        )
    }

    /** Opened videos first, then scanned ones that were never opened, folder by folder. */
    private fun libraryPayload(): List<Map<String, Any?>> {
        val opened = store.loadSources()
        val scanned = scanner.videos()
        val found = scanned.associateBy { it.uri }
        val known = opened.mapTo(HashSet()) { it.uri }
        return opened.map { source ->
            val video = found[source.uri] ?: return@map source.toPayload()
            source.copy(
                subtitleName = if (source.hasSubtitle) source.subtitleName else video.subtitleName,
                durationMs = if (source.durationMs > 0L) source.durationMs else video.durationMs,
            ).toPayload() + ("folder" to video.folder)
        } + scanned.filter { it.uri !in known }.map { video ->
            MediaSource(
                uri = video.uri,
                title = video.name,
                subtitleName = video.subtitleName,
                positionMs = store.loadPlaybackPosition(Uri.parse(video.uri)),
                durationMs = video.durationMs,
            ).toPayload() + ("folder" to video.folder)
        }
    }

    private fun scanPayload(): Map<String, Any?> {
        val settings = store.loadScanSettings()
        val granted = activity.contentResolver.persistedUriPermissions.filter { it.isReadPermission }.map { it.uri.toString() }
        return mapOf(
            "enabled" to settings.enabled,
            "gallery" to settings.gallery,
            "minDurationMs" to settings.minDurationMs,
            "keywords" to settings.keywords,
            "folders" to settings.folders.map {
                mapOf("uri" to it, "label" to treePath(Uri.parse(it)), "readable" to (it in granted))
            },
            "excludedFolders" to settings.excludedFolders,
            "galleryAccess" to scanner.galleryAccess(),
            "allFiles" to scanner.hasAllFiles(),
            "hidden" to store.loadHiddenVideos().size,
            "videos" to scanner.videos().size,
        )
    }

    private fun treePath(tree: Uri): String =
        ScanLibrary.normalizePath(android.provider.DocumentsContract.getTreeDocumentId(tree))

    private fun addScanFolder(uri: Uri, exclude: Boolean): Map<String, Any?> {
        val settings = store.loadScanSettings()
        if (exclude) {
            store.saveScanSettings(settings.copy(excludedFolders = (settings.excludedFolders + treePath(uri)).distinct()))
        } else {
            activity.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            store.saveScanSettings(settings.copy(folders = (settings.folders + uri.toString()).distinct()))
        }
        return scanPayload()
    }

    private fun backup() =
        HiyoriBackup(store, vocabulary, aiCache, File(activity.filesDir, SUBTITLES_DIR))

    private fun backupName() = "hiyori-cadangan-${java.time.LocalDate.now()}.zip"

    private fun exportBackup(uri: Uri): Boolean {
        try {
            (activity.contentResolver.openOutputStream(uri, "wt") ?: error("Lokasi ekspor tidak dapat ditulis."))
                .use { backup().write(it, pendingBackupKeys) }
        } catch (error: Exception) {
            // Half a backup looks like a whole one in a file manager.
            runCatching { android.provider.DocumentsContract.deleteDocument(activity.contentResolver, uri) }
            throw error
        }
        return true
    }

    private fun importBackup(uri: Uri): Map<String, Any?> {
        val restored = backup().restore {
            activity.contentResolver.openInputStream(uri) ?: error("Cadangan tidak dapat dibaca.")
        }
        return mapOf(
            "cards" to restored.cards,
            "translations" to restored.translations,
            "keysMissing" to restored.keysMissing,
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
        if (action == PendingAction.SCAN_FOLDER || action == PendingAction.EXCLUDE_FOLDER) {
            onIo(result, catalogIo) { addScanFolder(uri, exclude = action == PendingAction.EXCLUDE_FOLDER) }
            return true
        }
        if (action == PendingAction.EXPORT_BACKUP) {
            onIo(result) { exportBackup(uri) }
            return true
        }
        if (action == PendingAction.IMPORT_BACKUP) {
            onIo(result) { importBackup(uri) }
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
        if (action == PendingAction.EXPORT_SUBTITLE) {
            val text = pendingExportText.orEmpty()
            pendingExportText = null
            onIo(result) {
                activity.contentResolver.openOutputStream(uri, "wt")?.bufferedWriter(Charsets.UTF_8)?.use { it.write(text) }
                    ?: error("Lokasi ekspor tidak dapat ditulis.")
                true
            }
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
                    val title = videoPayload(uri)["title"] as? String ?: ""
                    // A relink moves the dead entry to the new file, with its subtitle and position.
                    val replaced = pendingRelinkUri.also { pendingRelinkUri = null }?.takeIf { it != uri.toString() }
                    replaced?.let { store.moveSource(it, uri.toString(), title) }
                    store.recordSource(uri, title)
                    val payload = videoPayload(uri)
                    if (replaced != null) {
                        payload + ("replacedUri" to replaced)
                    } else {
                        payload
                    }
                }
                PendingAction.SUBTITLE,
                PendingAction.IMPORT_CARDS,
                PendingAction.EXPORT_JSON,
                PendingAction.EXPORT_SUBTITLE,
                PendingAction.EXPORT_BACKUP,
                PendingAction.IMPORT_BACKUP,
                PendingAction.SCAN_FOLDER,
                PendingAction.EXCLUDE_FOLDER,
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
        // Not on [io]: a large dictionary takes a minute and readings must keep loading meanwhile.
        onIo(result, catalogIo) {
            if (!dictionary.isReady()) dictionary.ensureReady { emitProgress("install", it) }
            val title = queryDisplayName(uri)?.substringBeforeLast('.')
            val summary = dictionary.importZip(uri, title) { progress: ImportProgress ->
                emitProgress("import", progress.fraction)
            }
            mapOf(
                "terms" to summary.termsImported,
                "meta" to summary.metaApplied,
                "skipped" to summary.skippedLines,
                "dictionaries" to dictionaryList(),
            )
        }
    }

    fun receiveExternalVideo(
        uri: Uri,
        intentFlags: Int = Intent.FLAG_GRANT_READ_URI_PERMISSION,
    ) {
        persistPermission(uri, intentFlags, write = false)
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
            // Picks from Recent or Videos have ids like "video:18" in the URI, so ask the provider first.
            "title" to (runCatching { queryDisplayName(uri) }.getOrNull()?.takeIf(String::isNotBlank)
                ?: saved?.title
                ?: (uri.lastPathSegment ?: "Local video").substringAfterLast('/')),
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
            val scanned = scanner.find(uri.toString())
            val readable = canRead(uri)
            val subtitle = if (readable && saved?.hasSubtitle != true) scanned?.let(::siblingSubtitle) else null
            activity.runOnUiThread {
                if (readable) {
                    if (saved != null || scanned != null) {
                        store.recordSource(uri, videoPayload(uri)["title"] as? String ?: "")
                    }
                    if (subtitle != null) {
                        store.recordSourceSubtitle(uri, scanned?.subtitleName, scanned?.subtitleUri, subtitle.absolutePath)
                    }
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

    /** The subtitle found beside a scanned video, copied like a picked one; null when it has no usable dialogue. */
    private fun siblingSubtitle(video: ScannedVideo): File? {
        val uri = Uri.parse(video.subtitleUri ?: return null)
        return runCatching {
            subtitlePayload(uri, store.loadLanguage())
            copySubtitleToDurable(video.uri, uri, video.subtitleName ?: "subtitle")
        }.getOrNull()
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
        val displayName = (if (uri.scheme == "content") queryDisplayName(uri) else null) ?: uri.lastPathSegment ?: "subtitle"
        val cues = SubtitleParser.parse(text, displayName, language)
        require(cues.isNotEmpty()) {
            "Tidak ada dialog ${language.displayName} yang valid dalam subtitle SRT/VTT/ASS ini."
        }
        return mapOf(
            "uri" to uri.toString(),
            // Same dialogue, same id: translations survive a second download of the file.
            "id" to AiCacheDb.cacheKey(cues.joinToString("\n") { it.text }, "subtitle", language.bcp47),
            "name" to displayName,
            "mimeType" to subtitleMimeType(uri, displayName),
            "language" to language.bcp47,
            "cues" to cues.map(SubtitleCue::toPayload),
        )
    }

    /** Fresh client per call so a just-saved Jimaku key takes effect immediately. */
    private fun subtitleWebClient(): SubtitleWebClient =
        SubtitleWebClient(jimakuApiKey = store.loadJimakuApiKey())

    private fun subtitleSourceSettingsPayload(): Map<String, Any?> = mapOf(
        "jimakuApiKeySet" to !store.loadJimakuApiKey().isNullOrBlank(),
    ) + sources.associate { "${it}Enabled" to store.subtitleSourceEnabled(it) }

    private var aiCacheStore: AiCacheDb? = null
    private val aiCache: AiCacheDb
        @Synchronized get() = aiCacheStore ?: AiCacheDb.open(activity.applicationContext).also { aiCacheStore = it }
    private val aiClient = AiTranslationClient()
    // A batch of lines takes a model far longer than one sentence.
    private val subtitleAi = AiTranslationClient(readTimeoutMs = 120_000)

    /** One translation (or null) per line. Cached lines cost nothing; `cacheOnly` never goes online. */
    private fun translateSubtitles(call: MethodCall): List<String?> {
        fun strings(name: String) = (call.argument<List<*>>(name) ?: emptyList<Any?>()).map { it.toString() }
        val lines = strings("lines")
        val language = store.loadAiTargetLanguage()
        val rows = strings("rows")
        val subtitle = call.string("subtitleId")
        // Per file and row, because the same words can mean something else in another scene. The model
        // is left out: switching models must not translate a whole episode again.
        val keys = lines.mapIndexed { i, line -> AiCacheDb.cacheKey("${rows.getOrNull(i)}|$line", "subtitle-2|$subtitle", language) }
        val known = keys.map { aiCache.get(it)?.translation }.toMutableList()
        val missing = known.indices.filter { known[it] == null }
        if (missing.isEmpty() || call.bool("cacheOnly")) return known
        val answers = subtitleAi.translateLines(
            store.loadAiProfiles(), language, missing.map(lines::get), strings("context"), call.string("title"),
        )
        for ((index, text) in answers) {
            val line = missing[index]
            known[line] = text
            aiCache.put(keys[line], dev.rizurinn.hiyori.data.AiExplanation(text, "", emptyList()))
        }
        return known
    }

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
        val key = AiCacheDb.cacheKey(sentence, primary.model + "#tone-1", targetLanguage)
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
        val saved = store.loadAiProfiles()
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
                ).retainingKey(saved)
            }
        }
        val targetLanguage = args["targetLanguage"]?.toString()?.ifBlank { "Bahasa Indonesia" }
            ?: "Bahasa Indonesia"
        require(profiles.all { !it.enabled || it.isConfigured }) { "Isi API key dan model untuk profil aktif." }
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
        ).retainingKey(store.loadAiProfiles())
        require(profile.isConfigured) { "Isi API key dan model terlebih dahulu." }
        return aiClient.testProfile(profile, call.string("targetLanguage").ifBlank { store.loadAiTargetLanguage() })
    }

    /** Browser fallback for sources without a usable REST or directory API. */
    private fun subtitleSearchUrl(source: String, rawQuery: String): String {
        val query = rawQuery.substringBeforeLast('.').trim()
        val encoded = query.takeIf { it.isNotEmpty() }?.let(Uri::encode)
        return when (source.lowercase()) {
            "jimaku" -> "https://jimaku.cc/" + (encoded?.let { "?query=$it" } ?: "")
            else -> "https://github.com/orgs/Nekomoekissaten-SUB/projects/1" +
                (encoded?.let { "?query=$it" } ?: "")
        }
    }

    // Owned by the serial IO executor. No filesystem path crosses back from Dart.
    private data class Pack(val id: String, val files: List<File>, val video: String, val language: StudyLanguage)
    private var pendingPack: Pack? = null

    private fun downloadSubtitle(call: MethodCall): Map<String, Any?> {
        val hit = SubtitleHit.fromMap(call.argumentsMap())
        require(hit.source in sources && store.subtitleSourceEnabled(hit.source)) { "Sumber tidak aktif." }
        require(!hit.isDirectory) { "Pilih berkas episode." }
        val video = call.string("videoUri")
        val root = File(activity.cacheDir, "subtitle-packs").apply { mkdirs() }
        pendingPack?.files?.firstOrNull()?.parentFile?.deleteRecursively()
        pendingPack = null
        val id = java.util.UUID.randomUUID().toString()
        val dir = File(root, id)
        try {
            val client = subtitleWebClient()
            val downloaded = client.download(hit, dir).file
            val files = if (downloaded.extension.equals("zip", true)) {
                client.extractSubtitles(downloaded, dir).sortedBy { it.name }
            } else listOf(downloaded)
            if (files.size == 1) return installSubtitle(files.single(), video, call.language())
            pendingPack = Pack(id, files, video, call.language())
            return mapOf("archiveId" to id, "choices" to files.map { it.name })
        } finally {
            if (pendingPack == null) dir.deleteRecursively()
        }
    }

    private fun selectSubtitleFile(call: MethodCall): Map<String, Any?>? {
        val pack = pendingPack?.takeIf { it.id == call.string("archiveId") }
            ?: error("Arsip kedaluwarsa. Unduh ulang.")
        pendingPack = null
        try {
            val index = call.argument<Number>("index")?.toInt() ?: return null
            return installSubtitle(pack.files[index], pack.video, pack.language)
        } finally {
            pack.files.first().parentFile?.deleteRecursively()
        }
    }

    private fun installSubtitle(file: File, video: String, language: StudyLanguage): Map<String, Any?> {
        // Validate first; a broken download cannot overwrite a working subtitle.
        val parsed = subtitlePayload(Uri.fromFile(file), language)
        val dir = File(activity.filesDir, SUBTITLES_DIR).apply { mkdirs() }
        val target = SubtitleWebClient.uniqueFile(dir, sourceSubtitleId(video) + "_" + file.name)
        val uri = Uri.fromFile(target).toString()
        try {
            file.copyTo(target)
            if (video.isNotBlank()) {
                store.recordSourceSubtitle(Uri.parse(video), file.name, uri, target.absolutePath)
            }
        } catch (e: Exception) {
            target.delete()
            throw e
        }
        return parsed + mapOf("uri" to uri, "linked" to video.isNotBlank(), "subtitlePath" to target.absolutePath)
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
    /** Android's answer to the AnkiDroid or video permission dialog. */
    fun onRequestPermissionsResult(requestCode: Int) {
        if (requestCode == REQUEST_VIDEO_PERMISSION) {
            pendingVideoPermission?.success(scanner.galleryAccess())
            pendingVideoPermission = null
        }
        if (requestCode != AnkiDroidApi.REQUEST_CODE) return
        pendingAnkiPermission?.success(ankiStatusName())
        pendingAnkiPermission = null
    }

    private fun mineToAnki(call: MethodCall): Map<String, Any?> {
        val record = call.toVocabularyRecord()
        require(record.expression.isNotBlank() || record.sentence.isNotBlank()) {
            "Kartu kosong: pilih kata atau kalimat dulu."
        }
        if (anki.status() != AnkiStatus.Ready) return mapOf("status" to ankiStatusName(), "exported" to 0)
        val target = anki.target(mappingFrom(call.argument<String>("mapping")))
        // Prefer the URI the running player actually has: `externalVideoUri` is
        // only set when the video was shared in from another app, so cards
        // mined from a picker-opened video used to lose their audio/frame.
        val video = call.string("videoUri").takeIf { it.isNotBlank() }?.let(Uri::parse) ?: externalVideoUri
        val withMedia = call.bool("withMedia") || call.argumentsMap()["withMedia"] == null
        val sent = sendToAnki(target, record, video.takeIf { withMedia })
        return mapOf(
            "status" to if (sent.state == SentState.PRESENT) "duplicate" else "ready",
            "exported" to if (sent.state == SentState.ADDED) 1 else 0,
            "deckName" to target.deck.name,
            "audio" to sent.media.audioFileName,
            "image" to sent.media.imageFileName,
        )
    }

    private enum class SentState { ADDED, COMPLETED, PRESENT }
    private class Sent(val state: SentState, val media: AnkiNoteBuilder.MinedMedia)

    /** Adds [record], or gives the card already in Anki the audio and picture it still lacks. */
    private fun sendToAnki(target: AnkiDroidApi.Target, record: VocabularyRecord, video: Uri?): Sent {
        val present = anki.find(target, record)
        if (present != null && (video == null || !anki.lacksMedia(target, present))) {
            return Sent(SentState.PRESENT, AnkiNoteBuilder.MinedMedia())
        }
        val media = if (video == null) AnkiNoteBuilder.MinedMedia() else {
            val extractor = AnkiMediaExtractor(activity.applicationContext)
            extractor.pruneStale()
            fun import(file: File?) = file?.let(::mediaUri)?.let { anki.addMedia(it, file.name).getOrNull() }
            AnkiNoteBuilder.MinedMedia(
                audioFileName = import(runCatching { extractor.clipAudio(video, record.startMs, record.endMs) }.getOrNull()),
                imageFileName = import(runCatching { extractor.frame(video, record.startMs) }.getOrNull()),
            )
        }
        return when {
            present == null -> { anki.add(target, record, media); Sent(SentState.ADDED, media) }
            media.isEmpty -> Sent(SentState.PRESENT, media)
            else -> { anki.complete(target, present, record, media); Sent(SentState.COMPLETED, media) }
        }
    }

    private fun mediaUri(file: File): Uri? = runCatching {
        androidx.core.content.FileProvider.getUriForFile(
            activity.applicationContext,
            "${activity.packageName}.fileprovider",
            file,
        )
    }.getOrNull()

    private fun exportToAnki(call: MethodCall): Map<String, Any?> {
        val ids = (call.argument<List<*>>("ids") ?: emptyList<Any?>())
            .mapNotNull { (it as? Number)?.toLong() }
        val all = vocabulary.list()
        val records = if (ids.isEmpty()) all else all.filter { it.id in ids }
        if (anki.status() != AnkiStatus.Ready) {
            return mapOf("status" to ankiStatusName(), "exported" to 0, "total" to records.size)
        }

        val target = anki.target(mappingFrom(call.argument<String>("mapping")))
        // Cards store the title only, so the video is found through the library.
        val withMedia = call.argumentsMap()["withMedia"] != false
        val videos = if (!withMedia) emptyMap() else store.loadSources().associate { it.title to it.uri }
        val sent = ArrayList<Sent>()
        var firstError: String? = null
        records.forEach { record ->
            runCatching { sent += sendToAnki(target, record, videos[record.sourceTitle]?.let(Uri::parse)) }
                .onFailure { if (firstError == null) firstError = it.message ?: it.javaClass.simpleName }
        }
        return mapOf(
            "status" to if (firstError == null) "ready" else "error",
            "exported" to sent.count { it.state == SentState.ADDED },
            "completed" to sent.count { it.state == SentState.COMPLETED },
            "skipped" to sent.count { it.state == SentState.PRESENT },
            "bare" to if (!withMedia) 0 else sent.count { it.state == SentState.ADDED && it.media.isEmpty },
            "total" to records.size,
            "deckName" to target.deck.name,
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
            "vocabulary" to vocabularyList(),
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
            pendingPack?.files?.firstOrNull()?.parentFile?.deleteRecursively()
            vocabularyStore?.close()
            dictionary.close()
        }
        aiIo.execute { aiCacheStore?.close() }
        aiIo.shutdown()
        catalogIo.shutdownNow()
        io.shutdown()
    }

    private enum class PendingAction {
        VIDEO,
        SUBTITLE,
        IMPORT_CARDS,
        EXPORT_JSON,
        EXPORT_CSV,
        EXPORT_SUBTITLE,
        IMPORT_DICTIONARY,
        EXPORT_VOCAB,
        IMPORT_VOCAB,
        EXPORT_BACKUP,
        IMPORT_BACKUP,
        SCAN_FOLDER,
        EXCLUDE_FOLDER,
    }

    private enum class CardFormat { JSON, CSV }

    private companion object {
        const val CHANNEL = "dev.rizurinn.hiyori/app"
        const val SUBTITLES_DIR = "subtitles"
        const val REQUEST_DOCUMENT = 7012
        const val REQUEST_VIDEO_PERMISSION = 7014
        const val MAX_SUBTITLE_CHARS = 5_000_000
        const val MAX_CARD_FILE_CHARS = 10_000_000
    }
}
