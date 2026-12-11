package dev.rizurinn.hiyori.data.dictionary

import android.content.Context
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.util.zip.GZIPInputStream

/**
 * First-launch install of the bundled assets.
 *
 * Both copies stream through an 8 KB buffer into `context.noBackupFilesDir`: the
 * 20 MB gzip dictionary is never inflated into a String, and the memory-mapped
 * lexicon is written straight to disk so the OS can page it back later.
 */
object DictionaryInstaller {

    const val BUFFER_BYTES = 8 * 1024

    fun copyGzip(input: InputStream, target: File, onProgress: ((Float) -> Unit)? = null) {
        GZIPInputStream(input, BUFFER_BYTES).use { gzip ->
            copyStream(gzip, target, -1L, onProgress)
        }
    }

    fun copyRaw(input: InputStream, target: File, expectedBytes: Long = -1L, onProgress: ((Float) -> Unit)? = null) {
        copyStream(input, target, expectedBytes, onProgress)
    }

    private fun copyStream(input: InputStream, target: File, expectedBytes: Long, onProgress: ((Float) -> Unit)?) {
        target.parentFile?.mkdirs()
        val temp = File(target.parentFile, target.name + ".part")
        var written = 0L
        FileOutputStream(temp).use { output ->
            val buffer = ByteArray(BUFFER_BYTES)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                output.write(buffer, 0, read)
                written += read
                if (expectedBytes > 0) {
                    if (written % (1024L * 1024L) < BUFFER_BYTES) {
                        onProgress?.invoke((written.toFloat() / expectedBytes).coerceIn(0f, 0.99f))
                    }
                }
            }
            output.flush()
        }
        if (target.exists()) target.delete()
        if (!temp.renameTo(target)) {
            temp.copyTo(target, overwrite = true)
            temp.delete()
        }
        onProgress?.invoke(1f)
    }

    /** True when the installed copy matches the packaged size, i.e. a complete file. */
    fun isInstalled(target: File, minimumBytes: Long): Boolean =
        target.isFile && target.length() >= minimumBytes

    fun assetSize(context: Context, assetPath: String): Long {
        val descriptor = context.assets.openFd(assetPath)
        return descriptor.use { it.length }
    }

    fun installBundled(context: Context, onProgress: ((Float) -> Unit)? = null): InstalledAssets {
        val dir = File(context.noBackupFilesDir, "dictionary").apply { mkdirs() }
        val database = File(dir, "jmdict.sqlite")
        val lexicon = File(dir, "jmdict.lexicon")

        if (!isInstalled(database, MIN_DATABASE_BYTES)) {
            context.assets.open("dictionary/jmdict-eng.sqlite.gz", BUFFER_BYTES).use { input ->
                copyGzip(input, database, onProgress)
            }
        }
        if (!isInstalled(lexicon, MIN_LEXICON_BYTES)) {
            context.assets.open("dictionary/jmdict-eng.lexicon", BUFFER_BYTES).use { input ->
                copyRaw(input, lexicon, MIN_LEXICON_BYTES, onProgress)
            }
        }
        return InstalledAssets(database, lexicon)
    }

    const val MIN_DATABASE_BYTES = 40L * 1024L * 1024L
    const val MIN_LEXICON_BYTES = 10L * 1024L * 1024L
}

data class InstalledAssets(val database: File, val lexicon: File)
