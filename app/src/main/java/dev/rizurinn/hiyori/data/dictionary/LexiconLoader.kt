package dev.rizurinn.hiyori.data.dictionary

import dev.rizurinn.hiyori.data.JapaneseSegmenter
import dev.rizurinn.hiyori.data.lexicon.InMemoryLexicon
import dev.rizurinn.hiyori.data.lexicon.MappedLexicon
import java.io.File

/**
 * Opens the installed lexicon, or falls back to the built-in segmenter.
 *
 * v2.0 ships no lexicon in the APK, so until the IPADIC pack is downloaded the app still
 * segments every character and tokens stay tappable. A truncated or foreign file left behind
 * by an interrupted write is discarded instead of failing the whole warm-up.
 */
internal object LexiconLoader {

    /** Per-character segmentation for a device without the IPADIC lexicon. */
    fun builtIn(): JapaneseSegmenter = JapaneseSegmenter(InMemoryLexicon(emptyList()))

    /** Maps [file]; null (and the file removed) when it is missing, truncated or not a HYLX file. */
    fun open(file: File): MappedLexicon? {
        if (!file.isFile) return null
        return try {
            MappedLexicon.open(file)
        } catch (error: Exception) {
            file.delete()
            null
        }
    }
}
