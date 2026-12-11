package dev.rizurinn.hiyori.data.dictionary

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class YomichanArchiveGuardTest {
    @Test
    fun recognisesTermBanksAtAnyDepth() {
        assertTrue(BankFile.isYomichanArchive(listOf("term_bank_1.json")))
        assertTrue(
            BankFile.isYomichanArchive(
                listOf("[Content_Types].xml", "index.json", "dict/term_bank_12.json"),
            ),
        )
    }

    @Test
    fun rejectsArchivesWithoutTermBanks() {
        assertFalse(BankFile.isYomichanArchive(emptyList()))
        assertFalse(BankFile.isYomichanArchive(listOf("README.md", "data.json")))
        assertFalse(BankFile.isYomichanArchive(listOf("term_meta_bank_1.json")))
    }

    @Test
    fun classifiesBankKinds() {
        assertEquals(BankKind.TERM, BankFile.kindOf("term_bank_3.json"))
        assertEquals(BankKind.TERM, BankFile.kindOf("nested/term_bank_3.json"))
        assertEquals(BankKind.META, BankFile.kindOf("term_meta_bank_1.json"))
        assertNull(BankFile.kindOf("index.json"))
        assertNull(BankFile.kindOf("my_term_bank_1.json"))
    }
}
