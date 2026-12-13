package dev.rizurinn.hiyori.data.dictionary

import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

/**
 * Streams a dictionary artifact into [DictionaryStore].
 *
 * The URL is supplied by the caller: Phase 1 delivers the engine and the not-installed state,
 * and the Settings entry point that hands it a URL lands with the dictionary hosting work.
 */
class DictionaryDownloader(private val store: DictionaryStore) {

    fun download(
        artifact: DictionaryArtifact,
        url: String,
        onProgress: ((Float) -> Unit)? = null,
    ): Boolean {
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            connectTimeout = CONNECT_TIMEOUT_MS
            readTimeout = READ_TIMEOUT_MS
            instanceFollowRedirects = true
            setRequestProperty("Accept-Encoding", "identity")
        }
        try {
            val code = connection.responseCode
            if (code !in 200..299) throw IOException("Unduhan kamus gagal (HTTP $code)")
            connection.inputStream.use { stream ->
                store.install(artifact, stream, connection.contentLengthLong, onProgress)
            }
        } finally {
            connection.disconnect()
        }
        if (!store.isInstalled(artifact)) {
            throw IOException("Berkas kamus tidak lengkap setelah diunduh")
        }
        return true
    }

    private companion object {
        const val CONNECT_TIMEOUT_MS = 15_000
        const val READ_TIMEOUT_MS = 30_000
    }
}
