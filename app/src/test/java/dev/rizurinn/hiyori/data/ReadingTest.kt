package dev.rizurinn.hiyori.data

import org.junit.Assert.*
import org.junit.Test

class ReadingTest {
    @Test fun `fresh install provides Japanese reading and aligned ruby without a dictionary import`() {
        val text = "映画を見ました。"
        val tokens = OfflineReadings.tokenize(text)
        assertEquals(text, tokens.joinToString("") { it.surface })
        assertEquals("えいがをみました。", tokens.joinToString("") { it.reading })
        assertEquals("えいが", tokens.first().ruby.single().reading)
        assertTrue(tokens.all { text.substring(it.startOffset, it.endOffset) == it.surface })
        assertTrue(OfflineReadings.tokenize("福井銘菓じゃねえよ！").any { it.reading == "ふくい" })
    }
}
