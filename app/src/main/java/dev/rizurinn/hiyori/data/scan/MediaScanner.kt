package dev.rizurinn.hiyori.data.scan

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import dev.rizurinn.hiyori.data.LocalStore
import dev.rizurinn.hiyori.data.MediaSource
import org.json.JSONArray
import java.io.File

/**
 * Finds videos in the folders the learner chose and, when switched on, in Android's own video library.
 *
 * Results live in one file so the library is complete right after a start; settings are applied when it
 * is read, so a new filter shows at once. Subtitles beside a video are readable inside chosen folders;
 * beside a gallery video only with all-files access.
 */
class MediaScanner(private val context: Context, private val store: LocalStore) {
    private val file = File(context.filesDir, "scanned_videos.json")

    @Volatile
    private var cached: List<ScannedVideo>? = null

    private fun all(): List<ScannedVideo> = cached ?: runCatching {
        val array = JSONArray(file.readText())
        (0 until array.length()).map { ScannedVideo.fromJson(array.getJSONObject(it)) }
    }.getOrDefault(emptyList()).also { cached = it }

    fun videos(): List<ScannedVideo> {
        val settings = store.loadScanSettings()
        val hidden = store.loadHiddenVideos()
        return all().filter { it.path !in hidden && settings.allows(it) }
    }

    fun find(uri: String): ScannedVideo? = all().firstOrNull { it.uri == uri }

    fun hide(uri: String) {
        find(uri)?.let { store.saveHiddenVideos(store.loadHiddenVideos() + it.path) }
    }

    /** Scans, stores the result and returns the history entries that found their file again. */
    @Synchronized
    fun scan(history: List<MediaSource>): Map<String, ScannedVideo> {
        val settings = store.loadScanSettings()
        val before = all().associateBy { it.path }
        val listed = settings.folders.flatMap { folder(Uri.parse(it), settings) } +
            if (settings.gallery) gallery(settings) else emptyList()
        val measured = ScanLibrary.distinct(listed).map { video ->
            if (video.durationMs > 0L) return@map video
            val known = before[video.path]?.takeIf { it.sizeBytes == video.sizeBytes && it.durationMs > 0L }
            video.copy(durationMs = known?.durationMs ?: durationOf(Uri.parse(video.uri)))
        }
        val result = ScanLibrary.reconcile(measured, history, ::sizeOf)
        val videos = result.videos.sortedBy { ScanLibrary.naturalKey(it.path) }
        val array = JSONArray()
        videos.forEach { array.put(it.toJson()) }
        val part = File(file.path + ".part")
        part.writeText(array.toString())
        check(part.renameTo(file)) { "Hasil pemindaian tidak dapat disimpan." }
        cached = videos
        return result.relinks
    }

    private class Child(val id: String, val name: String, val mime: String, val size: Long)

    private fun folder(tree: Uri, settings: ScanSettings): List<ScannedVideo> {
        val videos = ArrayList<ScannedVideo>()
        val queue = ArrayDeque<Pair<String, Int>>()
        queue += (runCatching { DocumentsContract.getTreeDocumentId(tree) }.getOrNull() ?: return emptyList()) to 0
        while (queue.isNotEmpty() && videos.size < MAX_VIDEOS) {
            val (id, depth) = queue.removeFirst()
            if (settings.excludesFolder(ScanLibrary.normalizePath(id))) continue
            // A folder that cannot be read (revoked access, removed card) is skipped, not fatal.
            val children = runCatching { children(tree, id) }.getOrDefault(emptyList())
            val names = children.filter { it.mime != DocumentsContract.Document.MIME_TYPE_DIR }.associateBy { it.name }
            for (child in children) {
                if (child.mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    if (depth < MAX_DEPTH && !child.name.startsWith('.')) queue += child.id to depth + 1
                } else if (isVideo(child)) {
                    val subtitle = SubtitleMatcher.pick(child.name, names.keys)?.let(names::getValue)
                    videos += ScannedVideo(
                        uri = DocumentsContract.buildDocumentUriUsingTree(tree, child.id).toString(),
                        name = child.name,
                        path = ScanLibrary.normalizePath(child.id),
                        sizeBytes = child.size,
                        subtitleUri = subtitle?.let { DocumentsContract.buildDocumentUriUsingTree(tree, it.id).toString() },
                        subtitleName = subtitle?.name,
                    )
                }
            }
        }
        return videos
    }

    private fun children(tree: Uri, id: String): List<Child> = context.contentResolver.query(
        DocumentsContract.buildChildDocumentsUriUsingTree(tree, id),
        arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
        ),
        null, null, null,
    )?.use { cursor ->
        buildList {
            while (cursor.moveToNext()) {
                add(Child(cursor.getString(0), cursor.getString(1).orEmpty(), cursor.getString(2).orEmpty(), cursor.getLong(3)))
            }
        }
    }.orEmpty()

    private fun isVideo(child: Child): Boolean =
        child.mime.startsWith("video/") || child.name.substringAfterLast('.', "").lowercase() in VIDEO_EXTENSIONS

    private fun gallery(settings: ScanSettings): List<ScannedVideo> {
        if (galleryAccess() == "none") return emptyList()
        val siblings = HashMap<File, List<String>>()
        return context.contentResolver.query(
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL),
            arrayOf(
                MediaStore.Video.Media._ID,
                MediaStore.Video.Media.DISPLAY_NAME,
                MediaStore.Video.Media.SIZE,
                MediaStore.Video.Media.DURATION,
                MediaStore.Video.Media.DATA,
                MediaStore.Video.Media.VOLUME_NAME,
            ),
            null, null, null,
        )?.use { cursor ->
            buildList {
                while (cursor.moveToNext() && size < MAX_VIDEOS) {
                    val path = cursor.getString(4) ?: continue
                    val normalized = ScanLibrary.normalizePath(path)
                    if (settings.excludesFolder(normalized)) continue
                    val name = cursor.getString(1) ?: path.substringAfterLast('/')
                    val directory = File(path).parentFile
                    val subtitle = if (directory == null || !hasAllFiles()) null else {
                        SubtitleMatcher.pick(name, siblings.getOrPut(directory) { directory.list().orEmpty().filter(SubtitleMatcher::isSubtitle) })
                    }
                    add(
                        ScannedVideo(
                            uri = MediaStore.Video.Media.getContentUri(cursor.getString(5), cursor.getLong(0)).toString(),
                            name = name,
                            path = normalized,
                            sizeBytes = cursor.getLong(2),
                            durationMs = cursor.getLong(3),
                            gallery = true,
                            subtitleUri = subtitle?.let { Uri.fromFile(File(directory, it)).toString() },
                            subtitleName = subtitle,
                        ),
                    )
                }
            }
        }.orEmpty()
    }

    private fun durationOf(uri: Uri): Long = runCatching {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(context, uri)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        } finally {
            retriever.release()
        }
    }.getOrDefault(0L)

    /** Null when the file can no longer be read. */
    private fun sizeOf(uri: String): Long? = runCatching {
        val parsed = Uri.parse(uri)
        context.contentResolver.openFileDescriptor(parsed, "r")!!.use { it.statSize }.takeIf { it > 0 }
            ?: context.contentResolver.query(parsed, arrayOf(OpenableColumns.SIZE), null, null, null)
                ?.use { if (it.moveToFirst()) it.getLong(0) else 0L } ?: 0L
    }.getOrNull()

    /** `full`, `partial` (Android 14+: only videos the user picked) or `none`. */
    fun galleryAccess(): String = when {
        hasAllFiles() || granted(videoPermissions().first()) -> "full"
        videoPermissions().drop(1).any(::granted) -> "partial"
        else -> "none"
    }

    fun hasAllFiles(): Boolean = Environment.isExternalStorageManager()

    fun videoPermissions(): List<String> = when {
        Build.VERSION.SDK_INT >= 34 ->
            listOf(Manifest.permission.READ_MEDIA_VIDEO, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        Build.VERSION.SDK_INT >= 33 -> listOf(Manifest.permission.READ_MEDIA_VIDEO)
        else -> listOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    private fun granted(permission: String): Boolean =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private companion object {
        const val MAX_DEPTH = 12
        const val MAX_VIDEOS = 5_000
        val VIDEO_EXTENSIONS = setOf("mkv", "mp4", "m4v", "webm", "avi", "mov", "m2ts", "wmv", "flv", "ogm")
    }
}
