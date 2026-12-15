package dev.rizurinn.hiyori.data

import org.json.JSONObject
import java.net.InetAddress
import java.net.URL
import java.net.UnknownHostException
import java.util.concurrent.ConcurrentHashMap

/**
 * DNS-over-HTTPS fallback for networks whose system resolver blocks or drops
 * anime-subtitle domains (a common Indonesian ISP behaviour reported on-device).
 *
 * Tries the system resolver first; on failure asks public DoH endpoints and caches
 * answers briefly. Pure JVM, so the parsing/logic runs in unit tests without network.
 */
class SubtitleDnsFallback(
    /** Fetches one URL's body; injectable so tests never touch the network. */
    private val fetchJson: (String) -> String = ::httpGet,
    private val clockMs: () -> Long = System::currentTimeMillis,
    private val systemResolve: (String) -> InetAddress? = { host ->
        runCatching { InetAddress.getByName(host) }.getOrNull()
    },
) {
    private data class Entry(val address: String, val resolvedAtMs: Long)

    private val cache = ConcurrentHashMap<String, Entry>()

    /** Best-effort IPv4 address for [host], or null when every path fails. */
    fun resolve(host: String): String? {
        if (host.isBlank()) return null
        cache[host]?.let { cached ->
            if (clockMs() - cached.resolvedAtMs < CACHE_TTL_MS) return cached.address
            cache.remove(host)
        }
        val doh = resolveOverHttps(host)
        if (doh != null) {
            cache[host] = Entry(doh, clockMs())
            return doh
        }
        return systemResolve(host)?.hostAddress
    }

    /** DoH-only lookup, bypassing the cache and the system resolver (diagnostics path). */
    fun resolveOverHttpsOnly(host: String): String? {
        if (host.isBlank()) return null
        return resolveOverHttps(host)
    }

    private fun resolveOverHttps(host: String): String? {
        val encoded = java.net.URLEncoder.encode(host, Charsets.UTF_8.name())
        for (endpoint in DOH_ENDPOINTS) {
            val answer = runCatching { fetchJson(endpoint.format(encoded)) }.getOrNull() ?: continue
            val addresses = parseDohAnswer(answer)
            if (addresses.isNotEmpty()) return addresses.first()
        }
        return null
    }

    companion object {
        const val CACHE_TTL_MS = 5L * 60 * 1000
        val DOH_ENDPOINTS = listOf(
            "https://cloudflare-dns.com/dns-query?name=%s&type=A&accept=application/dns-json",
            "https://dns.google/resolve?name=%s&type=A",
        )

        /** IPv4 addresses (DNS type A) inside a DoH JSON answer, in wire order. */
        fun parseDohAnswer(body: String): List<String> = runCatching {
            val answer = JSONObject(body).optJSONArray("Answer") ?: return emptyList()
            buildList {
                for (index in 0 until answer.length()) {
                    val record = answer.optJSONObject(index) ?: continue
                    if (record.optInt("type") != 1) continue
                    val data = record.optString("data", "")
                    if (isDottedQuad(data)) add(data)
                }
            }
        }.getOrDefault(emptyList())

        private fun isDottedQuad(value: String): Boolean {
            val parts = value.split('.')
            if (parts.size != 4) return false
            return parts.all { part -> part.toIntOrNull() in 0..255 }
        }

        private fun httpGet(url: String): String {
            val connection = URL(url).openConnection() as java.net.HttpURLConnection
            connection.connectTimeout = 4_000
            connection.readTimeout = 4_000
            connection.setRequestProperty("accept", "application/dns-json")
            try {
                if (connection.responseCode !in 200..299) throw UnknownHostException(url)
                return connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            } finally {
                connection.disconnect()
            }
        }
    }
}
