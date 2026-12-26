package dev.rizurinn.hiyori.data

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters

/** What was watched and read on one calendar day. */
data class ActivityDay(val day: LocalDate, val watchMs: Long, val lines: Int)

object ImmersionStats {
    data class Day(val date: LocalDate, val watchMs: Long, val lines: Int, val words: Int)

    /** Every day of the last [weeks] weeks, oldest first, from a Monday to this Sunday. [savedAt] are card creation times. */
    fun days(
        activity: List<ActivityDay>,
        savedAt: List<Long>,
        today: LocalDate,
        zone: ZoneId = ZoneId.systemDefault(),
        weeks: Int = 8,
    ): List<Day> {
        val watched = activity.associateBy { it.day }
        val words = savedAt.groupingBy { Instant.ofEpochMilli(it).atZone(zone).toLocalDate() }.eachCount()
        val first = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)).minusWeeks(weeks - 1L)
        return (0L until weeks * 7L).map(first::plusDays).map { date ->
            Day(date, watched[date]?.watchMs ?: 0L, watched[date]?.lines ?: 0, words[date] ?: 0)
        }
    }
}
