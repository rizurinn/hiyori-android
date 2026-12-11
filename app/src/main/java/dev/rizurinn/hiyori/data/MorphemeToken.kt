package dev.rizurinn.hiyori.data

/**
 * Coarse part-of-speech vocabulary shared by the tokenizer, the dictionary query
 * ranker and the Anki field mapper.
 *
 * The native tokenizer emits these values, the offline dictionary stores them as a
 * space-separated tag string (JMdict part-of-speech tags are kept verbatim in
 * [DictionaryHit.tags]), so both sides agree on one enum instead of free text.
 */
enum class PartOfSpeech {
    NOUN,
    VERB,
    I_ADJECTIVE,
    NA_ADJECTIVE,
    ADVERB,
    PARTICLE,
    AUXILIARY,
    EXPRESSION,
    PREFIX,
    SUFFIX,
    COUNTER,
    NUMERAL,
    INTERJECTION,
    CONJUNCTION,
    SYMBOL,
    OTHER,
    ;

    companion object {
        fun fromWire(value: String?): PartOfSpeech = when (value) {
            "noun" -> NOUN
            "verb" -> VERB
            "i-adj" -> I_ADJECTIVE
            "na-adj" -> NA_ADJECTIVE
            "adverb" -> ADVERB
            "particle" -> PARTICLE
            "auxiliary" -> AUXILIARY
            "expression" -> EXPRESSION
            "prefix" -> PREFIX
            "suffix" -> SUFFIX
            "counter" -> COUNTER
            "numeral" -> NUMERAL
            "interjection" -> INTERJECTION
            "conjunction" -> CONJUNCTION
            "symbol" -> SYMBOL
            else -> OTHER
        }

        /** JMdict/Yomichan style tag (for example `v5`, `adj-i`) to the shared enum. */
        fun fromJmdictTag(tag: String): PartOfSpeech = when (tag) {
            "n", "n-adv", "n-t", "n-suf", "n-pref" -> NOUN
            "v1", "v5", "vs", "vk", "vz", "vi", "vt", "vn", "v5u", "v5k", "v5s", "v5t", "v5n",
            "v5b", "v5m", "v5r", "v5g", "v5uru", "v4", "v2", "va", "v-unspec",
            -> VERB
            "adj-i", "adj-ix" -> I_ADJECTIVE
            "adj-na" -> NA_ADJECTIVE
            "adv", "adv-to" -> ADVERB
            "prt" -> PARTICLE
            "aux", "aux-v", "aux-adj" -> AUXILIARY
            "exp" -> EXPRESSION
            "pref" -> PREFIX
            "suf" -> SUFFIX
            "ctr" -> COUNTER
            "num" -> NUMERAL
            "int" -> INTERJECTION
            "conj" -> CONJUNCTION
            "sym" -> SYMBOL
            else -> OTHER
        }

        /** Deinflection flags (`v1`, `v5`, `vs`, `vk`, `vz`, `adj-i`) that match this POS. */
        fun deinflectionFlags(pos: PartOfSpeech): Int = when (pos) {
            VERB -> DeinflectRules.VERB_ICHIDAN or DeinflectRules.VERB_GODAN or
                DeinflectRules.VERB_SURU or DeinflectRules.VERB_KURU or DeinflectRules.VERB_ZURU
            I_ADJECTIVE -> DeinflectRules.ADJ_I
            else -> 0
        }
    }
}

/** Wire value read by the Flutter presentation layer and stored in `terms.pos`. */
fun PartOfSpeech.wireName(): String = when (this) {
    PartOfSpeech.NOUN -> "noun"
    PartOfSpeech.VERB -> "verb"
    PartOfSpeech.I_ADJECTIVE -> "i-adj"
    PartOfSpeech.NA_ADJECTIVE -> "na-adj"
    PartOfSpeech.ADVERB -> "adverb"
    PartOfSpeech.PARTICLE -> "particle"
    PartOfSpeech.AUXILIARY -> "auxiliary"
    PartOfSpeech.EXPRESSION -> "expression"
    PartOfSpeech.PREFIX -> "prefix"
    PartOfSpeech.SUFFIX -> "suffix"
    PartOfSpeech.COUNTER -> "counter"
    PartOfSpeech.NUMERAL -> "numeral"
    PartOfSpeech.INTERJECTION -> "interjection"
    PartOfSpeech.CONJUNCTION -> "conjunction"
    PartOfSpeech.SYMBOL -> "symbol"
    PartOfSpeech.OTHER -> "other"
}

/** One mora-aligned ruby run: [text] is the surface slice, [reading] its kana. */
data class RubyRun(
    val text: String,
    val reading: String,
    val startOffset: Int,
    val endOffset: Int,
)

/**
 * A segmented Japanese morpheme, the unit the reader taps and the dictionary query
 * resolves. Offsets index the original cue/paragraph string in UTF-16 units.
 */
data class MorphemeToken(
    val surface: String,
    val reading: String,
    val baseForm: String,
    val partOfSpeech: PartOfSpeech,
    val startOffset: Int,
    val endOffset: Int,
    val pitchAccent: List<Int> = emptyList(),
    val ruby: List<RubyRun> = emptyList(),
    /** Number of deinflection steps applied; 0 means the surface is the dictionary form. */
    val deinflectionDepth: Int = 0,
)
