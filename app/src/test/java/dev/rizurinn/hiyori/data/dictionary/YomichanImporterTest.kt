package dev.rizurinn.hiyori.data.dictionary

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class YomichanImporterTest {

    /** Records every batch so the 500-row batching contract is observable. */
    private class RecordingSink : DictionaryTermSink {
        val batches = ArrayList<List<DictionaryTermRow>>()
        val metas = ArrayList<Triple<String, String?, Int?>>()
        var rowsSeen = 0

        override fun insertBatch(dictionaryId: Long, rows: List<DictionaryTermRow>): Int {
            batches += rows.toList()
            rowsSeen += rows.size
            return rows.size
        }

        override fun applyMeta(
            dictionaryId: Long,
            expression: String,
            pitchJson: String?,
            frequencyRank: Int?,
        ): Int {
            metas += Triple(expression, pitchJson, frequencyRank)
            return 1
        }
    }

    private fun termLine(expression: String, reading: String, gloss: String): String =
        """["$expression","$reading","n",[],500,"$gloss"]"""

    private fun metaLine(expression: String, mode: String, payload: String): String =
        """["$expression","$mode",$payload]"""

    @Test
    fun `flushes in batches of five hundred`() {
        val sink = RecordingSink()
        val lines = (1..1200).map { termLine("語$it", "ご$it", "word $it") }
        val summary = YomichanImporter(sink, batchSize = 500).import(
            listOf(BankFile.ofLines("term_bank_1.json", BankKind.TERM, lines)),
            dictionaryId = 7,
        )
        assertEquals(1200, summary.termsImported)
        assertEquals(3, summary.batches)
        assertEquals(listOf(500, 500, 200), sink.batches.map { it.size })
        assertEquals("語1", sink.batches.first().first().expression)
    }

    @Test
    fun `keeps every row that was streamed`() {
        val sink = RecordingSink()
        val lines = (1..37).map { termLine("語$it", "ご$it", "word $it") }
        YomichanImporter(sink, batchSize = 500).import(
            listOf(BankFile.ofLines("term_bank_1.json", BankKind.TERM, lines)),
            dictionaryId = 1,
        )
        assertEquals(37, sink.rowsSeen)
        assertEquals((1..37).map { "語$it" }, sink.batches.first().map { it.expression })
    }

    @Test
    fun `parses pitch and frequency metadata`() {
        val sink = RecordingSink()
        YomichanImporter(sink).import(
            listOf(
                BankFile.ofLines(
                    "term_meta_bank_1.json",
                    BankKind.META,
                    listOf(
                        metaLine("食べる", "pitch", """{"reading":"たべる","pitches":[1]}"""),
                        metaLine("食べる", "freq", "1500"),
                    ),
                ),
            ),
            dictionaryId = 1,
        )
        assertEquals("[1]", sink.metas[0].second)
        assertEquals(1500, sink.metas[1].third)
    }

    @Test
    fun `skips malformed and empty lines without dropping the batch`() {
        val sink = RecordingSink()
        val summary = YomichanImporter(sink).import(
            listOf(
                BankFile.ofLines(
                    "term_bank_1.json",
                    BankKind.TERM,
                    listOf(
                        termLine("語1", "ご1", "word 1"),
                        "not json",
                        "",
                        """["語2"]""",
                        termLine("語3", "ご3", "word 3"),
                    ),
                ),
            ),
            dictionaryId = 1,
        )
        assertEquals(2, summary.termsImported)
        assertEquals(3, summary.skippedLines)
        assertEquals(listOf("語1", "語3"), sink.batches.first().map { it.expression })
    }

    @Test
    fun `trailing commas of yomichan banks are tolerated`() {
        val sink = RecordingSink()
        YomichanImporter(sink).import(
            listOf(
                BankFile.ofLines(
                    "term_bank_1.json",
                    BankKind.TERM,
                    listOf(termLine("語1", "ご1", "word 1") + ","),
                ),
            ),
            dictionaryId = 1,
        )
        assertEquals(1, sink.rowsSeen)
    }

    @Test
    fun `term rows carry the shared pos vocabulary and glossary json`() {
        val sink = RecordingSink()
        YomichanImporter(sink).import(
            listOf(
                BankFile.ofLines(
                    "term_bank_1.json",
                    BankKind.TERM,
                    listOf("""["食べる","たべる","v1",["v1"],500,"to eat"]"""),
                ),
            ),
            dictionaryId = 1,
        )
        val row = sink.batches.first().first()
        assertEquals("verb", row.partOfSpeech)
        val glossary = MiniJson.objectOrNull(row.glossaryJson)
        val sense = (glossary!!["senses"] as List<*>).first() as Map<*, *>
        assertEquals(listOf("to eat"), sense["gloss"])
        assertEquals("a positive score marks a common word", 100, row.frequencyRank)
    }

    @Test
    fun `published banks hold every row on one line`() {
        val sink = RecordingSink()
        val summary = YomichanImporter(sink).import(
            listOf(
                BankFile.ofLines(
                    "term_bank_1.json",
                    BankKind.TERM,
                    listOf(
                        """[["橋","きょう","n anat","",-200,["pons"],1,""],""" +
                            """["橋","はし","n","",1999800,["bridge"],2,""],""" +
                            """["見る","みる","v1 vt","v1",1999800,["to see","to look"],3,""],""" +
                            """["一兆","いっちょう","forms","",-10201,["１兆"],4,""]]""",
                    ),
                ),
            ),
            dictionaryId = 1,
        )
        assertEquals(3, summary.termsImported)
        assertEquals("spelling lists are not meanings", 1, summary.skippedLines)
        val rows = sink.batches.flatten()
        assertEquals("verb", rows.last().partOfSpeech)
        assertEquals("はし", rows.filter { it.expression == "橋" }.minBy { it.frequencyRank }.reading)
    }

    @Test
    fun `meta lines map to the matching bank kind`() {
        assertEquals(BankKind.TERM, BankFile.kindOf("term_bank_3.json"))
        assertEquals(BankKind.META, BankFile.kindOf("nested/term_meta_bank_1.json"))
        assertEquals(null, BankFile.kindOf("index.json"))
        assertTrue(BankFile.kindOf("term_bank_1.json") == BankKind.TERM)
    }
}
