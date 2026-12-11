package dev.rizurinn.hiyori.data

import java.io.ByteArrayInputStream
import java.nio.charset.Charset
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class BoundedTextReaderTest {
    private fun read(bytes: ByteArray, maxChars: Int = 10_000): String =
        BoundedTextReader.read({ ByteArrayInputStream(bytes) }, maxChars, "Subtitle")

    @Test
    fun readsUtf8Documents() {
        val text = "1\n00:00:01,000 --> 00:00:02,000\n今日はいい天気ですね。\n"

        assertEquals(text, read(text.toByteArray(Charsets.UTF_8)))
    }

    @Test
    fun fallsBackToShiftJisForLegacyTracks() {
        val text = "1\n00:00:01,000 --> 00:00:02,000\nこんにちは、世界。\n"
        val shiftJis = Charset.forName("windows-31j")

        assertEquals(text, read(text.toByteArray(shiftJis)))
    }

    @Test
    fun keepsTheDocumentUnderTheCharacterBudget() {
        val text = "あ".repeat(9_000)

        assertEquals(text, read(text.toByteArray(Charsets.UTF_8), maxChars = 10_000))
    }

    @Test
    fun rejectsDocumentsOverTheBudget() {
        try {
            read(ByteArray(9_000) { 'a'.code.toByte() }, maxChars = 4_000)
            fail("Expected the character budget to reject the document")
        } catch (error: IllegalArgumentException) {
            assertTrue(error.message.orEmpty().contains("terlalu besar"))
        }
    }

    @Test
    fun rejectsEmptyDocuments() {
        try {
            read(ByteArray(0))
            fail("Expected an empty document to be rejected")
        } catch (error: IllegalArgumentException) {
            assertTrue(error.message.orEmpty().contains("kosong"))
        }
    }

    @Test
    fun rejectsBytesThatAreNeitherUtf8NorShiftJis() {
        try {
            read(byteArrayOf(0xFF.toByte(), 0xFF.toByte(), 0xFF.toByte(), 0xFF.toByte()))
            fail("Expected undecodable bytes to be rejected")
        } catch (error: IllegalArgumentException) {
            assertTrue(error.message.orEmpty().contains("UTF-8"))
        }
    }

    @Test
    fun reportsAnUnopenableStream() {
        try {
            BoundedTextReader.read({ null }, 100, "Subtitle")
            fail("Expected a missing stream to be rejected")
        } catch (error: IllegalStateException) {
            assertTrue(error.message.orEmpty().contains("tidak dapat dibaca"))
        }
    }
}
