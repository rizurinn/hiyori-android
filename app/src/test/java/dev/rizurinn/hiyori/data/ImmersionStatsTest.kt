package dev.rizurinn.hiyori.data

import dev.rizurinn.hiyori.data.anki.AnkiNoteBuilder
import dev.rizurinn.hiyori.data.vocabulary.LearningState
import dev.rizurinn.hiyori.data.vocabulary.LearningState.KNOWN
import dev.rizurinn.hiyori.data.vocabulary.LearningState.LEARNING
import dev.rizurinn.hiyori.data.vocabulary.LearningState.NEW
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

class ImmersionStatsTest {
    @Test
    fun `days run from a monday to this sunday in local time`() {
        // 2026-12-26 is a Saturday.
        val today = LocalDate.of(2026, 12, 26)
        val days = ImmersionStats.days(
            listOf(ActivityDay(today, 30_000, 5), ActivityDay(LocalDate.of(2026, 1, 1), 1_000, 1)),
            // 18:00 UTC on Sunday is already Monday in Jakarta.
            savedAt = listOf(Instant.parse("2026-12-20T18:00:00Z"), Instant.parse("2026-12-20T10:00:00Z")).map { it.toEpochMilli() },
            today = today,
            zone = ZoneId.of("Asia/Jakarta"),
        )
        assertEquals(56, days.size)
        assertEquals(LocalDate.of(2026, 11, 2), days.first().date)
        assertEquals(LocalDate.of(2026, 12, 27), days.last().date)
        assertEquals(ImmersionStats.Day(today, 30_000, 5, 0), days[54])
        assertEquals(listOf(1, 1), days.subList(48, 50).map { it.words })
        assertEquals(30_000L, days.sumOf { it.watchMs })
    }

    @Test
    fun `anki raises and lapses a word but never overrules a manual choice`() {
        assertEquals(KNOWN, LearningState.afterReview(current = NEW, lastAnki = NEW, anki = KNOWN))
        assertEquals(LEARNING, LearningState.afterReview(current = KNOWN, lastAnki = KNOWN, anki = LEARNING))
        assertEquals("marked known by hand", KNOWN, LearningState.afterReview(current = KNOWN, lastAnki = NEW, anki = LEARNING))
        assertEquals("set back by hand", NEW, LearningState.afterReview(current = NEW, lastAnki = KNOWN, anki = KNOWN))
    }

    @Test
    fun `words edited in anki are compared without markup`() {
        assertEquals("食べる", AnkiNoteBuilder.plainText("<div><b>食べる</b>&nbsp;</div>\u200B"))
    }
}
