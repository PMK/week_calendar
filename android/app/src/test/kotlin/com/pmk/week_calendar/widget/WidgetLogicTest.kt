package com.pmk.week_calendar.widget

import java.util.Calendar
import java.util.Locale
import java.util.TimeZone
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class WidgetLogicTest {
    private val tz: TimeZone = TimeZone.getTimeZone("Europe/Amsterdam")

    private fun at(year: Int, month: Int, day: Int, hour: Int = 0, minute: Int = 0): Long =
        Calendar.getInstance(tz).apply {
            clear()
            set(year, month - 1, day, hour, minute)
        }.timeInMillis

    private fun utcDay(year: Int, month: Int, day: Int): Long =
        Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            clear()
            set(year, month - 1, day)
        }.timeInMillis

    private fun timed(title: String, begin: Long, minutes: Int = 60) =
        WidgetEvent(title, begin, begin + minutes * 60_000L, allDay = false, color = 0)

    private fun allDay(title: String, year: Int, month: Int, day: Int, days: Int = 1) =
        WidgetEvent(
            title,
            utcDay(year, month, day),
            utcDay(year, month, day) + days * 86_400_000L,
            allDay = true,
            color = 0,
        )

    // Thursday 2026-12-03 10:30 local.
    private val now = at(2026, 12, 3, 10, 30)

    @Test
    fun `up next layout follows width only`() {
        assertEquals(UpNextLayout.TINY, WidgetLogic.upNextLayoutFor(70))
        assertEquals(UpNextLayout.SMALL, WidgetLogic.upNextLayoutFor(110))
        assertEquals(UpNextLayout.SMALL, WidgetLogic.upNextLayoutFor(219))
        assertEquals(UpNextLayout.WIDE, WidgetLogic.upNextLayoutFor(220))
        // With the week number, 3 cells (222-276dp) stay without Tomorrow.
        assertEquals(UpNextLayout.SMALL, WidgetLogic.upNextLayoutFor(276, showWeekNumber = true))
        assertEquals(UpNextLayout.WIDE, WidgetLogic.upNextLayoutFor(296, showWeekNumber = true))
        assertEquals(UpNextLayout.TINY, WidgetLogic.upNextLayoutFor(70, showWeekNumber = true))
    }

    @Test
    fun `week layout is a strip on one row and a grid when taller`() {
        assertEquals(WeekLayout.STRIP, WidgetLogic.weekLayoutFor(104))
        assertEquals(WeekLayout.STRIP, WidgetLogic.weekLayoutFor(135))
        assertEquals(WeekLayout.GRID, WidgetLogic.weekLayoutFor(136))
        assertEquals(WeekLayout.GRID, WidgetLogic.weekLayoutFor(300))
    }

    @Test
    fun `strip dots follow the column width`() {
        assertEquals(1, WidgetLogic.stripDotsCapacity(138)) // 2 cells on a 5-column grid
        assertEquals(2, WidgetLogic.stripDotsCapacity(170)) // 2 cells on a 4-column grid
        assertEquals(3, WidgetLogic.stripDotsCapacity(360))
    }

    @Test
    fun `narrow grid fits at least one dot per day`() {
        // Two cells (~170dp): (73 - 28) / 8 = 5 dots under each day title.
        assertEquals(5, WidgetLogic.gridDotsCapacity(170))
        assertEquals(3, WidgetLogic.gridDotsCapacity(130))
        assertEquals(1, WidgetLogic.gridDotsCapacity(110))
    }

    @Test
    fun `dots keep the first colors and count the rest`() {
        val items = (1..5).map { WidgetEvent("e$it", 0, 1, false, it) }
        assertEquals(listOf(1, 2, 3) to 2, WidgetLogic.dots(items))
        assertEquals(listOf(1, 2) to 0, WidgetLogic.dots(items.take(2)))
        assertEquals(listOf(1, 2) to 3, WidgetLogic.dots(items, max = 2))
    }

    @Test
    fun `rows that fit never drop below the minimum`() {
        assertEquals(4, WidgetLogic.rowsThatFit(120, 40))
        assertEquals(1, WidgetLogic.rowsThatFit(30, 40))
        assertEquals(2, WidgetLogic.rowsThatFit(30, 40, min = 2))
    }

    @Test
    fun `up next prefers ongoing or next timed item over all-day`() {
        val events = listOf(
            allDay("Holiday", 2026, 12, 3),
            timed("Ended", at(2026, 12, 3, 8)),
            timed("Ongoing", at(2026, 12, 3, 10)),
            timed("Later", at(2026, 12, 3, 14)),
        )
        assertEquals("Ongoing", WidgetLogic.upNext(events, now)?.title)
        assertEquals(
            "Now · until 11:00",
            WidgetLogic.whenLabel(WidgetLogic.upNext(events, now)!!, now, tz),
        )
    }

    @Test
    fun `up next falls back to all-day and is null when nothing is ahead`() {
        assertEquals(
            "Holiday",
            WidgetLogic.upNext(listOf(allDay("Holiday", 2026, 12, 4)), now)?.title,
        )
        assertNull(WidgetLogic.upNext(listOf(timed("Ended", at(2026, 12, 3, 8))), now))
    }

    @Test
    fun `items on a day put all-day first and respect UTC all-day dates`() {
        val events = listOf(
            timed("Standup", at(2026, 12, 4, 9)),
            allDay("Pay rent", 2026, 12, 4),
            timed("Late", at(2026, 12, 4, 23, 30), minutes = 60), // runs past midnight
            timed("Thursday", at(2026, 12, 3, 9)),
        )
        val friday = 20261204
        assertEquals(
            listOf("Pay rent", "Standup", "Late"),
            WidgetLogic.itemsOn(events, friday, tz).map { it.title },
        )
        assertEquals(
            listOf("Late"),
            WidgetLogic.itemsOn(events, 20261205, tz).map { it.title },
        )
        // An all-day event ending at the next UTC midnight does not leak into it.
        assertEquals(emptyList<WidgetEvent>(), WidgetLogic.itemsOn(listOf(allDay("x", 2026, 12, 3)), friday, tz))
    }

    @Test
    fun `labels use today, tomorrow and weekdays`() {
        assertEquals("Today 14:00", WidgetLogic.whenLabel(timed("a", at(2026, 12, 3, 14)), now, tz))
        assertEquals("Tomorrow 09:05", WidgetLogic.whenLabel(timed("a", at(2026, 12, 4, 9, 5)), now, tz))
        assertEquals("Mon 09:00", WidgetLogic.whenLabel(timed("a", at(2026, 12, 7, 9)), now, tz))
        assertEquals("Tomorrow · All day", WidgetLogic.whenLabel(allDay("a", 2026, 12, 4), now, tz))
        assertEquals("Today · All day", WidgetLogic.whenLabel(allDay("a", 2026, 12, 3), now, tz))
        assertEquals("09:00 Standup", WidgetLogic.rowText(timed("Standup", at(2026, 12, 4, 9)), tz))
        assertEquals("Pay rent", WidgetLogic.rowText(allDay("Pay rent", 2026, 12, 4), tz))
    }

    @Test
    fun `day rows collapse overflow into a more line or a count`() {
        val items = listOf(
            timed("A", at(2026, 12, 4, 9)),
            timed("B", at(2026, 12, 4, 10)),
            timed("C", at(2026, 12, 4, 11)),
        )
        assertEquals(
            listOf("09:00 A", "10:00 B", "11:00 C"),
            WidgetLogic.dayRows(items, 3, tz).map { it.second },
        )
        val two = WidgetLogic.dayRows(items, 2, tz)
        assertEquals(listOf("09:00 A", "+2 more"), two.map { it.second })
        assertNull(two.last().first)
        assertEquals(listOf("09:00 A +2"), WidgetLogic.dayRows(items, 1, tz).map { it.second })
        assertEquals(emptyList<Pair<WidgetEvent?, String>>(), WidgetLogic.dayRows(emptyList(), 2, tz))
    }

    @Test
    fun `agenda groups upcoming items under day headers`() {
        val events = listOf(
            timed("Ended", at(2026, 12, 3, 8)),
            timed("Later today", at(2026, 12, 3, 14)),
            allDay("Holiday", 2026, 12, 4),
            timed("Standup", at(2026, 12, 4, 9)),
            timed("Review", at(2026, 12, 7, 10)),
        )
        assertEquals(
            listOf(
                "Today · Thu 3", "14:00 Later today",
                "Tomorrow · Fri 4", "Holiday", "09:00 Standup",
                "Mon 7", "10:00 Review",
            ),
            WidgetLogic.agendaLines(events, now, tz, maxLines = 20).map { it.text },
        )
        // Cutting never leaves a header without items.
        assertEquals(
            listOf("Today · Thu 3", "14:00 Later today"),
            WidgetLogic.agendaLines(events, now, tz, maxLines = 3).map { it.text },
        )
        assertNull(WidgetLogic.agendaLines(events, now, tz, maxLines = 3).first().event)
        assertEquals(emptyList<AgendaLine>(), WidgetLogic.agendaLines(emptyList(), now, tz, 5))
    }

    @Test
    fun `month grid covers six weeks from the week start`() {
        val monday = WidgetLogic.monthGrid(now, tz, startsOnSunday = false)
        assertEquals(6, monday.size)
        assertEquals(listOf(20261130, 20261201, 20261202, 20261203, 20261204, 20261205, 20261206), monday[0])
        assertEquals(20270110, monday[5][6])
        val sunday = WidgetLogic.monthGrid(now, tz, startsOnSunday = true)
        assertEquals(20261129, sunday[0][0])
        // February 2027 starts on a Monday.
        val february = WidgetLogic.monthGrid(at(2027, 2, 10), tz, startsOnSunday = false)
        assertEquals(20270201, february[0][0])
        assertEquals("December 2026", WidgetLogic.monthTitle(now, tz))
    }

    @Test
    fun `month rows window starts at the current week when short`() {
        val grid = WidgetLogic.monthGrid(at(2026, 12, 20), tz, startsOnSunday = false)
        assertEquals(grid, WidgetLogic.visibleMonthRows(grid, 20261220, fit = 6))
        val three = WidgetLogic.visibleMonthRows(grid, 20261220, fit = 3)
        assertEquals(listOf(20261214, 20261221, 20261228), three.map { it[0] })
        // Near the end the window slides back so it stays full.
        val late = WidgetLogic.visibleMonthRows(grid, 20270105, fit = 3)
        assertEquals(3, late.size)
        assertEquals(20270104, late.last()[0])
    }

    @Test
    fun `day header labels today and tomorrow`() {
        assertEquals("Today · Thu 3", WidgetLogic.dayHeaderLabel(at(2026, 12, 3), now, tz))
        assertEquals("Tomorrow · Fri 4", WidgetLogic.dayHeaderLabel(at(2026, 12, 4), now, tz))
        assertEquals("Sat 5", WidgetLogic.dayHeaderLabel(at(2026, 12, 5), now, tz))
    }

    @Test
    fun `week start follows Monday or Sunday setting`() {
        assertEquals(at(2026, 11, 30), WidgetLogic.weekStart(now, tz, startsOnSunday = false))
        assertEquals(at(2026, 11, 29), WidgetLogic.weekStart(now, tz, startsOnSunday = true))
        val sunday = at(2026, 12, 6, 12)
        assertEquals(at(2026, 11, 30), WidgetLogic.weekStart(sunday, tz, startsOnSunday = false))
        assertEquals(at(2026, 12, 6), WidgetLogic.weekStart(sunday, tz, startsOnSunday = true))
    }

    @Test
    fun `week numbers follow the locale's week rules`() {
        val iso = Locale.forLanguageTag("nl-NL")
        assertEquals(49, WidgetLogic.weekNumber(now, tz, iso))
        assertEquals(53, WidgetLogic.weekNumber(at(2026, 12, 31), tz, iso))
        assertEquals(53, WidgetLogic.weekNumber(at(2027, 1, 3), tz, iso))
        assertEquals(1, WidgetLogic.weekNumber(at(2027, 1, 4), tz, iso))

        // US: weeks start on Sunday and week 1 contains January 1.
        val us = Locale.US
        assertEquals(49, WidgetLogic.weekNumber(now, tz, us))
        assertEquals(50, WidgetLogic.weekNumber(at(2026, 12, 6), tz, us))
        assertEquals(1, WidgetLogic.weekNumber(at(2026, 12, 31), tz, us))
        assertEquals(1, WidgetLogic.weekNumber(at(2027, 1, 2), tz, us))
        assertEquals(2, WidgetLogic.weekNumber(at(2027, 1, 3), tz, us))
    }

    @Test
    fun `displayed week number uses the middle of the week the app shows`() {
        val sunday = at(2026, 12, 13, 12)
        // Monday start shows Dec 7-13: week 50 in both locales.
        assertEquals(50, WidgetLogic.displayedWeekNumber(sunday, tz, false, Locale.US))
        assertEquals(50, WidgetLogic.displayedWeekNumber(sunday, tz, false, Locale.forLanguageTag("nl-NL")))
        // Sunday start shows Dec 13-19: week 51 in both locales.
        assertEquals(51, WidgetLogic.displayedWeekNumber(sunday, tz, true, Locale.US))
        assertEquals(51, WidgetLogic.displayedWeekNumber(sunday, tz, true, Locale.forLanguageTag("nl-NL")))
        // Week across New Year: US calls it week 1 of 2027, ISO week 53.
        assertEquals(1, WidgetLogic.displayedWeekNumber(at(2026, 12, 29), tz, true, Locale.US))
        assertEquals(53, WidgetLogic.displayedWeekNumber(at(2026, 12, 29), tz, false, Locale.forLanguageTag("nl-NL")))
    }

    @Test
    fun `week rules follow the time zone region, not only the language`() {
        val dec28 = at(2026, 12, 28, 12)
        // English (US) phone set to the Netherlands: ISO week 53, not US week 1 of 2027.
        val usInNl = WidgetLogic.weekRulesLocale(Locale.US, "NL")
        assertEquals("en", usInNl.language)
        assertEquals("NL", usInNl.country)
        assertEquals(53, WidgetLogic.displayedWeekNumber(dec28, tz, false, usInNl))
        assertEquals(53, WidgetLogic.displayedWeekNumber(dec28, tz, true, usInNl))
        assertEquals(53, WidgetLogic.weekNumber(at(2027, 1, 3), tz, usInNl))
        assertEquals(1, WidgetLogic.weekNumber(at(2027, 1, 4), tz, usInNl))
        // Dutch phone in the Netherlands stays ISO.
        assertEquals(53, WidgetLogic.displayedWeekNumber(dec28, tz, false, WidgetLogic.weekRulesLocale(Locale.forLanguageTag("nl-NL"), "NL")))
        // Dutch phone in the US counts US weeks.
        assertEquals(1, WidgetLogic.displayedWeekNumber(dec28, tz, false, WidgetLogic.weekRulesLocale(Locale.forLanguageTag("nl-NL"), "US")))
        // UTC (001), no region or a bad value keep the language's region.
        for (region in listOf("001", null, "nl")) {
            assertEquals(1, WidgetLogic.displayedWeekNumber(dec28, tz, false, WidgetLogic.weekRulesLocale(Locale.US, region)))
        }
    }

    @Test
    fun `week rules always count Gregorian weeks`() {
        for (tag in listOf("ja-JP-u-ca-japanese", "th-TH-u-ca-buddhist", "nl-NL-u-ca-hebrew", "ar-SA-u-ca-islamic")) {
            val locale = WidgetLogic.weekRulesLocale(Locale.forLanguageTag(tag), "NL")
            assertEquals("gregory", locale.getUnicodeLocaleType("ca"), tag)
            assertEquals(true, Calendar.getInstance(tz, locale) is java.util.GregorianCalendar, tag)
            assertEquals(53, WidgetLogic.displayedWeekNumber(at(2026, 12, 28, 12), tz, false, locale), tag)
        }
        // Legacy Japanese imperial locale still parses.
        val legacy = WidgetLogic.weekRulesLocale(Locale("ja", "JP", "JP"), "JP")
        assertEquals(true, Calendar.getInstance(tz, legacy) is java.util.GregorianCalendar)
    }

    @Test
    fun `next refresh is the nearest boundary, midnight or at least a minute away`() {
        val events = listOf(timed("Next", at(2026, 12, 3, 11)))
        assertEquals(at(2026, 12, 3, 11), WidgetLogic.nextRefresh(events, now, tz))
        assertEquals(at(2026, 12, 4), WidgetLogic.nextRefresh(emptyList(), now, tz))
        val soon = listOf(timed("Soon", now + 10_000L))
        assertEquals(now + 60_000L, WidgetLogic.nextRefresh(soon, now, tz))
    }

    @Test
    fun currentDateLabelsFollowTheLocale() {
        val saturday = at(2026, 12, 19, 10)
        assertEquals("SAT", WidgetLogic.weekdayName(saturday, tz, Locale.US, short = true))
        assertEquals("SATURDAY", WidgetLogic.weekdayName(saturday, tz, Locale.US, short = false))
        assertEquals("ZATERDAG", WidgetLogic.weekdayName(saturday, tz, Locale.forLanguageTag("nl-NL"), short = false))
        assertEquals("Dec", WidgetLogic.shortMonthName(saturday, tz, Locale.US))
        assertEquals("Dec", WidgetLogic.shortMonthName(saturday, tz, Locale.forLanguageTag("nl-NL")))
    }

    @Test
    fun currentDateItemCountAndDots() {
        assertEquals("No items", WidgetLogic.itemCountLabel(0))
        assertEquals("1 item", WidgetLogic.itemCountLabel(1))
        assertEquals("5 items", WidgetLogic.itemCountLabel(5))
        assertEquals(1, WidgetLogic.dateDotsCapacity(40))
        assertEquals(4, WidgetLogic.dateDotsCapacity(70))
        assertEquals(8, WidgetLogic.dateDotsCapacity(240))
    }

    @Test
    fun fixedCalendarDates() {
        val fixed = CalendarSystem.FIXED_13
        assertEquals(SystemDate(2026, 1, 28), WidgetLogic.systemDate(20260128, fixed))
        assertEquals(SystemDate(2026, 2, 1), WidgetLogic.systemDate(20260129, fixed))
        // Common year: June 17 is June 28, June 18 is Sol 1, Dec 31 is Year Day.
        assertEquals(SystemDate(2026, 6, 28), WidgetLogic.systemDate(20260617, fixed))
        assertEquals(SystemDate(2026, 7, 1), WidgetLogic.systemDate(20260618, fixed))
        assertEquals(SystemDate(2026, 13, 17), WidgetLogic.systemDate(20261219, fixed))
        assertEquals("YD", WidgetLogic.dayNumberLabel(20261231, fixed))
        // Leap year: June 17 is Leap Day, June 18 still Sol 1, Dec 31 Year Day.
        assertEquals("LD", WidgetLogic.dayNumberLabel(20280617, fixed))
        assertEquals(SystemDate(2028, 7, 1), WidgetLogic.systemDate(20280618, fixed))
        assertEquals("YD", WidgetLogic.dayNumberLabel(20281231, fixed))
        assertEquals("19", WidgetLogic.dayNumberLabel(20261219, CalendarSystem.GREGORIAN))
    }

    @Test
    fun springEquinoxCalendarDates() {
        val equinox = CalendarSystem.FIXED_13_EQUINOX
        // 2026: Year Day on Mar 20 (equinox 14:46 UTC) inside fixed March.
        assertEquals(SystemDate(2026, 3, 22), WidgetLogic.systemDate(20260319, equinox))
        assertEquals("YD", WidgetLogic.dayNumberLabel(20260320, equinox))
        assertEquals(WidgetLogic.monthKey(20260226, equinox), WidgetLogic.monthKey(20260320, equinox))
        assertEquals(SystemDate(2026, 3, 23), WidgetLogic.systemDate(20260321, equinox))
        assertEquals(SystemDate(2026, 13, 28), WidgetLogic.systemDate(20261231, equinox))
        // Leap year: Leap Day moves to June 18, Dec 31 is still December 28.
        assertEquals(SystemDate(2028, 6, 28), WidgetLogic.systemDate(20280617, equinox))
        assertEquals("LD", WidgetLogic.dayNumberLabel(20280618, equinox))
        assertEquals(SystemDate(2028, 13, 28), WidgetLogic.systemDate(20281231, equinox))
        // One Year Day each year, always on March 19-21.
        for (year in 1900..2100) {
            val yearDays = (319..321).filter { WidgetLogic.dayNumberLabel(year * 10000 + 300 + it % 100, equinox) == "YD" }
            assertEquals(1, yearDays.size, "$year")
        }
    }

    @Test
    fun yearDayVariantFollowsTheAppSetting() {
        val fixed = CalendarSystem.FIXED_13
        assertEquals(CalendarSystem.FIXED_13_EQUINOX, CalendarSystem.withFixed13Variant(fixed, "springEquinox"))
        assertEquals(fixed, CalendarSystem.withFixed13Variant(fixed, "internationalFixed"))
        assertEquals(fixed, CalendarSystem.withFixed13Variant(fixed, null))
        assertEquals(CalendarSystem.HEBREW, CalendarSystem.withFixed13Variant(CalendarSystem.HEBREW, "springEquinox"))
        assertEquals(false, CalendarSystem.FIXED_13_EQUINOX in CalendarSystem.choices)
        assertEquals(CalendarSystem.FIXED_13_EQUINOX, CalendarSystem.fromKey("fixed13Equinox"))
    }

    @Test
    fun fixedCalendarMonthWidget() {
        val fixed = CalendarSystem.FIXED_13
        val saturday = at(2026, 12, 19, 10)
        assertEquals("December 2026", WidgetLogic.monthTitle(saturday, tz, fixed))
        assertEquals("Sol 2026", WidgetLogic.monthTitle(at(2026, 6, 20), tz, fixed))
        // Fixed December starts on Thu Dec 3: the Monday row starts Nov 30.
        val grid = WidgetLogic.monthGrid(saturday, tz, startsOnSunday = false, system = fixed)
        assertEquals(20261130, grid.first().first())
        assertEquals(20261203, grid.first()[3])
        assertEquals(WidgetLogic.monthKey(20261203, fixed), WidgetLogic.monthKey(20261231, fixed))
        assertEquals("Dec", WidgetLogic.shortMonthLabel(saturday, tz, Locale.US, fixed))
        assertEquals("Year Day", WidgetLogic.shortMonthLabel(at(2026, 12, 31, 9), tz, Locale.US, fixed))
        assertEquals("Today · Sat 17", WidgetLogic.dayHeaderLabel(at(2026, 12, 19), saturday, tz, fixed))
    }

    @Test
    fun otherCalendarLabels() {
        // Same table as the app's test/calendar_systems_test.dart (ICU references,
        // Bangladesh's 2019 Bangla anchors and published 2026 Panchanga dates).
        val cases = listOf(
            Triple(CalendarSystem.GREGORIAN, "2026-12-19", "Dec 19" to "December 19, 2026"),
            Triple(CalendarSystem.FIXED_13, "2026-12-19", "Dec 17" to "December 17, 2026"),
            Triple(CalendarSystem.FIXED_13, "2028-06-17", "Leap Day" to "Leap Day, 2028"),
            Triple(CalendarSystem.FIXED_13_EQUINOX, "2026-03-19", "Mar 22" to "March 22, 2026"),
            Triple(CalendarSystem.FIXED_13_EQUINOX, "2026-03-20", "Year Day" to "Year Day, 2026"),
            Triple(CalendarSystem.FIXED_13_EQUINOX, "2026-03-21", "Mar 23" to "March 23, 2026"),
            Triple(CalendarSystem.FIXED_13_EQUINOX, "2026-12-19", "Dec 16" to "December 16, 2026"),
            Triple(CalendarSystem.FIXED_13_EQUINOX, "2026-12-31", "Dec 28" to "December 28, 2026"),
            Triple(CalendarSystem.FIXED_13_EQUINOX, "2028-06-18", "Leap Day" to "Leap Day, 2028"),
            Triple(CalendarSystem.FIXED_13_EQUINOX, "2044-03-19", "Year Day" to "Year Day, 2044"),
            Triple(CalendarSystem.FIXED_13_EQUINOX, "2007-03-21", "Year Day" to "Year Day, 2007"),
            Triple(CalendarSystem.CHINESE, "2026-12-19", "M11 11" to "Month 11 Day 11, Bing-wu (Horse)"),
            Triple(CalendarSystem.CHINESE, "2026-02-17", "M1 1" to "Month 1 Day 1, Bing-wu (Horse)"),
            Triple(CalendarSystem.CHINESE, "2023-03-22", "LM2 1" to "Leap Month 2 Day 1, Gui-mao (Rabbit)"),
            Triple(CalendarSystem.HEBREW, "2026-12-19", "Tev 9" to "Tevet 9, 5787"),
            Triple(CalendarSystem.HEBREW, "2026-09-12", "Tis 1" to "Tishrei 1, 5787"),
            Triple(CalendarSystem.HEBREW, "2024-03-11", "Ad2 1" to "Adar II 1, 5784"),
            Triple(CalendarSystem.ISLAMIC, "2026-12-19", "Raj 9" to "Rajab 9, 1448 AH"),
            Triple(CalendarSystem.ISLAMIC, "2026-02-18", "Ram 1" to "Ramadan 1, 1447 AH"),
            Triple(CalendarSystem.SOLAR_HIJRI, "2026-12-19", "Aza 28" to "Azar 28, 1405 AP"),
            Triple(CalendarSystem.SOLAR_HIJRI, "2026-03-21", "Far 1" to "Farvardin 1, 1405 AP"),
            Triple(CalendarSystem.SOLAR_HIJRI, "2026-03-20", "Esf 29" to "Esfand 29, 1404 AP"),
            Triple(CalendarSystem.SAKA, "2026-12-19", "Agr 28" to "Agrahayana 28, 1948 SE"),
            Triple(CalendarSystem.SAKA, "2024-03-21", "Cha 1" to "Chaitra 1, 1946 SE"),
            Triple(CalendarSystem.BUDDHIST, "2026-12-19", "Dec 19" to "December 19, 2569 BE"),
            Triple(CalendarSystem.JAPANESE, "2026-12-19", "Dec 19" to "December 19, Reiwa 8"),
            Triple(CalendarSystem.JAPANESE, "2019-04-30", "Apr 30" to "April 30, Heisei 31"),
            Triple(CalendarSystem.JAPANESE, "2019-05-01", "May 1" to "May 1, Reiwa 1"),
            Triple(CalendarSystem.BANGLA, "2026-12-16", "Pou 1" to "Poush 1, 1433 BS"),
            Triple(CalendarSystem.BANGLA, "2026-04-14", "Boi 1" to "Boishakh 1, 1433 BS"),
            Triple(CalendarSystem.BANGLA, "2028-02-21", "Fal 8" to "Falgun 8, 1434 BS"),
            Triple(CalendarSystem.GEEZ, "2026-12-19", "Tah 10" to "Tahsas 10, 2019 EC"),
            Triple(CalendarSystem.GEEZ, "2023-09-12", "Mes 1" to "Meskerem 1, 2016 EC"),
            Triple(CalendarSystem.PANCHANGA, "2026-12-19", "Mrg S10" to "Margashirsha Shukla 10, VS 2083"),
            Triple(CalendarSystem.PANCHANGA, "2026-03-03", "Pha S15" to "Phalguna Shukla 15, VS 2082"),
            Triple(CalendarSystem.PANCHANGA, "2026-05-17", "A.Jye S1" to "Adhika Jyeshtha Shukla 1, VS 2083"),
            Triple(CalendarSystem.PANCHANGA, "2026-06-16", "Jye S2" to "Jyeshtha Shukla 2, VS 2083"),
        )
        for ((system, day, labels) in cases) {
            val (year, month, date) = day.split("-").map { it.toInt() }
            assertEquals(labels.first, CalendarSystems.shortLabel(year, month, date, system), "$system $day")
            assertEquals(labels.second, CalendarSystems.longLabel(year, month, date, system), "$system $day")
        }
    }

    @Test
    fun lunarMonthWidgets() {
        val saturday = at(2026, 12, 19, 10)
        // Tevet 5787 starts on Fri Dec 11: the Monday row starts Dec 7.
        val hebrew = WidgetLogic.monthGrid(saturday, tz, startsOnSunday = false, system = CalendarSystem.HEBREW)
        assertEquals(20261207, hebrew.first().first())
        assertEquals(WidgetLogic.monthKey(20261211, CalendarSystem.HEBREW), WidgetLogic.monthKey(20261219, CalendarSystem.HEBREW))
        assertEquals("Tevet 5787", WidgetLogic.monthTitle(saturday, tz, CalendarSystem.HEBREW))
        // Chinese month 11 starts on Wed Dec 9.
        val chinese = WidgetLogic.monthGrid(saturday, tz, startsOnSunday = true, system = CalendarSystem.CHINESE)
        assertEquals(20261206, chinese.first().first())
        assertEquals("M11", WidgetLogic.shortMonthLabel(saturday, tz, Locale.US, CalendarSystem.CHINESE))
        // A leap month and the regular month with the same number differ.
        assertNotEquals(WidgetLogic.monthKey(20230322, CalendarSystem.CHINESE), WidgetLogic.monthKey(20230321, CalendarSystem.CHINESE))
        assertEquals("S10", WidgetLogic.dayNumberLabel(20261219, CalendarSystem.PANCHANGA))
        assertEquals("Today · Sat 9", WidgetLogic.dayHeaderLabel(at(2026, 12, 19), saturday, tz, CalendarSystem.ISLAMIC))
        assertEquals("Dec", WidgetLogic.shortMonthLabel(saturday, tz, Locale.US, CalendarSystem.BUDDHIST))
        assertEquals("December Reiwa 8", WidgetLogic.monthTitle(saturday, tz, CalendarSystem.JAPANESE))
    }
}
