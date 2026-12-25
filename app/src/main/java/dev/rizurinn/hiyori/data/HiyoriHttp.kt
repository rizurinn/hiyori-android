package dev.rizurinn.hiyori.data

import java.net.HttpURLConnection
import java.net.URL

/**
 * Shared `HttpURLConnection` plumbing for the dependency-free network clients
 * (subtitle search/download, AI explain and the DNS-over-HTTPS fallback).
 *
 * Timeouts, headers, charset and connection teardown live in one place so each
 * client only maps HTTP status codes to its own exception type.
 */
internal class HiyoriHttp(
    private val connectTimeoutMs: Int,
    private val readTimeoutMs: Int,
    private val userAgent: String = USER_AGENT,
) {
    /** Opens a connection with this client's timeouts, user agent and [headers]. */
    fun open(
        url: String,
        method: String = "GET",
        headers: Map<String, String> = emptyMap(),
    ): HttpURLConnection = (URL(url).openConnection() as HttpURLConnection).apply {
        connectTimeout = connectTimeoutMs
        readTimeout = readTimeoutMs
        requestMethod = method
        instanceFollowRedirects = true
        if (userAgent.isNotBlank()) setRequestProperty("User-Agent", userAgent)
        for ((name, value) in headers) setRequestProperty(name, value)
    }

    /** Reads a successful response body as UTF-8 text. */
    fun readText(connection: HttpURLConnection): String =
        connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }

    /** Writes a UTF-8 request body (used by the AI JSON POST endpoints). */
    fun writeText(connection: HttpURLConnection, body: String) {
        connection.outputStream.use { stream ->
            stream.write(body.toByteArray(Charsets.UTF_8))
        }
    }

    companion object {
        const val USER_AGENT = "Hiyori/2.0 (Android; Japanese immersion player)"
    }
}
