package dev.rizurinn.hiyori.data.scan

/** Finds the subtitle file that belongs to a video in the same folder, by name only. */
object SubtitleMatcher {
    private val extensions = listOf("ass", "ssa", "srt", "vtt")
    private val japanese = setOf("ja", "jp", "jpn", "japanese", "jpsc", "jptc")
    private val neutral = setOf("cc", "sdh", "forced", "default")
    private val foreign = setOf(
        "en", "eng", "english", "id", "ind", "indo", "indonesian", "indonesia", "zh", "chi", "zho", "chs", "cht",
        "sc", "tc", "ko", "kor", "ms", "may", "th", "vi", "es", "spa", "fr", "fre", "de", "ger", "pt", "por", "ru", "ar",
    )
    private val tag = Regex("""[ ._\-\[(]+([A-Za-z]{2,10})[\])]?$""")
    private val brackets = Regex("""\[[^\]]*\]|\([^)]*\)|【[^】]*】""")
    private val release = Regex("""(?:^|[ ._-])(?:\d{3,4}p|[xh][.]?26[45]|hevc|web-?dl|web-?rip|blu-?ray|bd-?rip)(?:$|[ ._-]).*$""")
    private val seasonEpisode = Regex("""(?<![a-z0-9])s0*(\d{1,2})[ ._-]*e0*(\d{1,4})(?![0-9])""")
    private val episode = Regex("""(?<![a-z])(?:episode|ep|e)[ ._-]*0*(\d{1,4})(?![0-9])""")
    private val number = Regex("""^0*(\d+)(?:v\d+)?$""")
    private val separators = Regex("""[^\p{L}\p{N}]+""")

    fun isSubtitle(name: String): Boolean = name.substringAfterLast('.', "").lowercase() in extensions

    fun pick(video: String, names: Collection<String>): String? {
        val base = video.substringBeforeLast('.')
        return names.filter(::isSubtitle)
            .mapNotNull { name -> rank(base, name.substringBeforeLast('.'))?.let { it to name } }
            .minWithOrNull(
                compareBy({ it.first }, { extensions.indexOf(it.second.substringAfterLast('.').lowercase()) }, { it.second }),
            )?.second
    }

    /** Lower is closer; null when the file belongs to another episode or another language. */
    private fun rank(base: String, name: String): Int? {
        var stem = name
        var language = 1
        while (!stem.equals(base, ignoreCase = true)) {
            val match = tag.find(stem) ?: break
            when (match.groupValues[1].lowercase()) {
                in japanese -> language = 0
                in foreign -> return null
                !in neutral -> break
            }
            stem = stem.substring(0, match.range.first)
        }
        val video = words(base)
        val subtitle = words(stem)
        val closeness = when {
            stem.equals(base, ignoreCase = true) -> 0
            stem.startsWith(base, ignoreCase = true) && !stem[base.length].isLetterOrDigit() -> 1
            subtitle.isNotEmpty() && subtitle == video -> 2
            // "01.srt" beside "Show - 01.mkv".
            subtitle.size == 1 && subtitle[0].all(Char::isDigit) && subtitle[0] == video.lastOrNull() -> 3
            else -> return null
        }
        return closeness * 2 + language
    }

    /** Title and episode as comparable words, without release group, quality and zero padding. */
    private fun words(stem: String): List<String> = stem.lowercase()
        .replace(brackets, " ")
        .replace(release, " ")
        .replace(seasonEpisode) { m -> (if (m.groupValues[1] == "1") "" else " s${m.groupValues[1]}") + " ${m.groupValues[2]}" }
        .replace(episode) { " ${it.groupValues[1]}" }
        .split(separators)
        .filter(String::isNotEmpty)
        .map { word -> number.find(word)?.groupValues?.get(1) ?: word }
}
