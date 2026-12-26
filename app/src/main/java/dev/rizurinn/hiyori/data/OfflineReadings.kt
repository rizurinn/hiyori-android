package dev.rizurinn.hiyori.data

import com.atilika.kuromoji.ipadic.Tokenizer

/** Lazy, shared IPADIC reader. No network or user dictionary needed. */
internal object OfflineReadings {
    private val tokenizer by lazy { Tokenizer() }
    fun tokenize(text: String): List<MorphemeToken> {
        if (text.isBlank()) return emptyList()
        return tokenizer.tokenize(text).mapNotNull { token ->
            val surface = token.surface
            if (surface.isBlank()) return@mapNotNull null
            val kana = token.reading?.takeUnless { it.isBlank() || it == "*" }
                ?.map { if (it in 'ァ'..'ヶ') it - 0x60 else it }?.joinToString("").orEmpty()
            val pos = when (token.partOfSpeechLevel1) {
                "名詞" -> PartOfSpeech.NOUN
                "動詞" -> PartOfSpeech.VERB
                "形容詞" -> PartOfSpeech.I_ADJECTIVE
                "副詞" -> PartOfSpeech.ADVERB
                "助詞" -> PartOfSpeech.PARTICLE
                "助動詞" -> PartOfSpeech.AUXILIARY
                "記号" -> PartOfSpeech.SYMBOL
                else -> PartOfSpeech.OTHER
            }
            MorphemeToken(
                surface = surface,
                reading = if (pos == PartOfSpeech.SYMBOL) surface else kana.ifEmpty { surface },
                baseForm = token.baseForm?.takeUnless { it == "*" } ?: surface,
                partOfSpeech = pos,
                startOffset = token.position,
                endOffset = token.position + surface.length,
                ruby = if (kana.isNotEmpty()) RubyAligner.align(surface, kana) else emptyList(),
            )
        }
    }
}
