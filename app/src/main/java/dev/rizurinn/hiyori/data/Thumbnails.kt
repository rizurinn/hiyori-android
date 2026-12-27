package dev.rizurinn.hiyori.data

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import java.io.File
import java.security.MessageDigest

/** One small still per video, taken once and kept in the cache, which Android may empty at any time. */
class Thumbnails(private val context: Context) {
    private val directory = File(context.cacheDir, "thumbnails")

    /** Path of the picture, or null when the video gives none. An empty file remembers that, so it is asked once. */
    fun path(uri: String, durationMs: Long): String? {
        val name = MessageDigest.getInstance("SHA-1").digest(uri.toByteArray()).joinToString("") { "%02x".format(it) }
        val file = File(directory.apply { mkdirs() }, "$name.jpg")
        if (!file.exists()) {
            val part = File(file.path + ".part")
            part.outputStream().use { output ->
                frame(Uri.parse(uri), durationMs)?.apply { compress(Bitmap.CompressFormat.JPEG, 80, output) }?.recycle()
            }
            part.renameTo(file)
        }
        return file.path.takeIf { file.length() > 0L }
    }

    private fun frame(uri: Uri, durationMs: Long): Bitmap? = runCatching {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(context, uri)
            // A fifth in is past most openings and logos.
            retriever.getScaledFrameAtTime(durationMs * 200L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, 384, 216)
        } finally {
            retriever.release()
        }
    }.getOrNull()
}
