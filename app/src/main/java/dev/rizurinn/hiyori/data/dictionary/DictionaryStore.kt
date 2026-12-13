package dev.rizurinn.hiyori.data.dictionary

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.io.InputStream
import java.util.zip.GZIPInputStream

/**
 * Owns the installed dictionary artifacts in `noBackupFilesDir/dictionary`.
 *
 * A file counts as installed once it is at least [DictionaryArtifact.minBytes] long, which is
 * what [DictionaryInstaller.copyStream] guarantees by renaming a `.part` file only when complete.
 */
class DictionaryStore(private val context: Context) {

    val directory: File
        get() = File(context.noBackupFilesDir, "dictionary").apply { mkdirs() }

    fun file(artifact: DictionaryArtifact): File = File(directory, artifact.fileName)

    fun isInstalled(artifact: DictionaryArtifact): Boolean =
        DictionaryInstaller.isInstalled(file(artifact), artifact.minBytes)

    fun installedBytes(): Long = DictionaryArtifact.values()
        .filter { isInstalled(it) }
        .sumOf { file(it).length() }

    fun missingArtifacts(): List<DictionaryArtifact> =
        DictionaryArtifact.values().filterNot { isInstalled(it) }

    /** Installs a packaged copy when the APK carries one; false when it does not. */
    fun installPackaged(artifact: DictionaryArtifact, onProgress: ((Float) -> Unit)? = null): Boolean {
        if (isInstalled(artifact)) return true
        if (!isPackaged(artifact)) return false
        context.assets.open(artifact.packagedAsset, DictionaryInstaller.BUFFER_BYTES).use { input ->
            install(artifact, input, -1L, onProgress)
        }
        return isInstalled(artifact)
    }

    /** Streams [input] into the artifact's file; gzipped artifacts are inflated on the way. */
    fun install(
        artifact: DictionaryArtifact,
        input: InputStream,
        expectedBytes: Long = -1L,
        onProgress: ((Float) -> Unit)? = null,
    ) {
        val target = file(artifact)
        if (artifact.gzipped) {
            GZIPInputStream(input, DictionaryInstaller.BUFFER_BYTES).use {
                DictionaryInstaller.copyRaw(it, target, expectedBytes, onProgress)
            }
        } else {
            DictionaryInstaller.copyRaw(input, target, expectedBytes, onProgress)
        }
    }

    /** Opens the SQLite file, creating an empty database when nothing is installed yet. */
    fun openDatabase(): SQLiteDatabase =
        SQLiteDatabase.openOrCreateDatabase(file(DictionaryArtifact.DATABASE), null)

    fun isPackaged(artifact: DictionaryArtifact): Boolean =
        runCatching { context.assets.openFd(artifact.packagedAsset).close() }.isSuccess
}
