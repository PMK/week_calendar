package com.pmk.week_calendar

import java.util.Calendar
import java.util.TimeZone
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test

class IcsParserTest {
    private val amsterdam: TimeZone = TimeZone.getTimeZone("Europe/Amsterdam")

    private fun at(zone: String, y: Int, m: Int, d: Int, h: Int = 0, min: Int = 0): Long =
        Calendar.getInstance(TimeZone.getTimeZone(zone)).apply {
            clear()
            set(y, m - 1, d, h, min)
        }.timeInMillis

    private fun ics(vararg lines: String) =
        (listOf("BEGIN:VCALENDAR", "VERSION:2.0", "X-WR-CALNAME:Team") + lines + "END:VCALENDAR")
            .joinToString("\r\n")

    @Test
    fun normalizesAndValidatesUrls() {
        assertEquals("https://example.com/a.ics", IcsParser.normalizeUrl(" https://example.com/a.ics "))
        assertEquals("https://example.com/a.ics", IcsParser.normalizeUrl("webcal://example.com/a.ics"))
        assertEquals("https://example.com/a.ics", IcsParser.normalizeUrl("WEBCALS://example.com/a.ics"))
        assertNull(IcsParser.normalizeUrl("http://example.com/a.ics"))
        assertNull(IcsParser.normalizeUrl("ftp://example.com/a.ics"))
        assertNull(IcsParser.normalizeUrl("https://"))
        assertNull(IcsParser.normalizeUrl("not a url"))
    }

    @Test
    fun rejectsNonCalendarText() {
        assertThrows(IcsException::class.java) { IcsParser.parse("<html></html>") }
    }

    @Test
    fun readsTimedAndAllDayEvents() {
        val calendar = IcsParser.parse(
            ics(
                "BEGIN:VEVENT",
                "UID:a",
                "SUMMARY:Stand\\, up",
                "DESCRIPTION:Line one\\nline",
                "  two",
                "DTSTART;TZID=America/New_York:20261219T090000",
                "DTEND;TZID=America/New_York:20261219T093000",
                "BEGIN:VALARM",
                "SUMMARY:Alarm text",
                "END:VALARM",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:b",
                "SUMMARY:Holiday",
                "DTSTART;VALUE=DATE:20261225",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:c",
                "SUMMARY:Call",
                "DTSTART:20261220T100000Z",
                "DURATION:PT1H",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:d",
                "SUMMARY:Floating",
                "DTSTART;TZID=\"/mozilla.org/20050126_1/Europe/Amsterdam\":20261221T080000",
                "END:VEVENT",
            ),
            amsterdam,
        )
        assertEquals("Team", calendar.name)
        val (a, b, c, d) = calendar.events
        assertEquals("Stand, up", a.title)
        assertEquals("Line one\nline two", a.description)
        assertEquals(at("America/New_York", 2026, 12, 19, 9), a.start)
        assertEquals(at("America/New_York", 2026, 12, 19, 9, 30), a.end)
        assertEquals("America/New_York", a.timeZone)
        assertEquals(true, b.allDay)
        assertEquals(at("UTC", 2026, 12, 25), b.start)
        assertEquals(at("UTC", 2026, 12, 26), b.end)
        assertEquals("UTC", b.timeZone)
        assertEquals(at("UTC", 2026, 12, 20, 11) - at("UTC", 2026, 12, 20, 10), c.end - c.start)
        assertEquals(at("Europe/Amsterdam", 2026, 12, 21, 8), d.start)
        assertEquals(d.start, d.end)
    }

    @Test
    fun readsRecurrenceExceptionsAndCancellations() {
        val events = IcsParser.parse(
            ics(
                "BEGIN:VEVENT",
                "UID:weekly",
                "SUMMARY:Gym",
                "DTSTART:20261201T180000Z",
                "DTEND:20261201T190000Z",
                "RRULE:FREQ=WEEKLY;COUNT=5",
                "EXDATE:20261208T180000Z,20261215T180000Z",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:weekly",
                "RECURRENCE-ID:20261222T180000Z",
                "STATUS:CANCELLED",
                "DTSTART:20261222T180000Z",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:weekly",
                "RECURRENCE-ID:20261229T180000Z",
                "SUMMARY:Gym late",
                "DTSTART:20261229T200000Z",
                "DTEND:20261229T210000Z",
                "END:VEVENT",
                "BEGIN:VEVENT",
                "UID:gone",
                "STATUS:CANCELLED",
                "DTSTART:20261229T200000Z",
                "END:VEVENT",
            ),
            amsterdam,
        ).events
        assertEquals(2, events.size)
        val (master, override) = events
        assertEquals("FREQ=WEEKLY;COUNT=5", master.rrule)
        assertEquals("PT3600S", IcsParser.providerDuration(master))
        assertEquals(
            "20261208T180000Z,20261215T180000Z,20261222T180000Z",
            IcsParser.providerExdates(master.exdates),
        )
        assertEquals("weekly", override.uid)
        assertEquals(at("UTC", 2026, 12, 29, 18), override.recurrenceId)
        assertEquals("Gym late", override.title)
    }
}
