package com.pmk.week_calendar.widget

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** A calendar instance as the widgets need it. All-day bounds are UTC midnights. */
data class WidgetEvent(
    val title: String,
    val begin: Long,
    val end: Long,
    val allDay: Boolean,
    val color: Int,
)

/** Up next widget layout by width (the widget is always one row high). */
enum class UpNextLayout { TINY, SMALL, WIDE }

/** Week view widget layout by height. */
enum class WeekLayout { STRIP, GRID }

/** Calendar widget modes, chosen per widget. */
enum class CalendarMode(val label: String) {
    MONTH("Month"),
    AGENDA("Agenda"),
    TWO_DAYS("Today and tomorrow"),
}

/** One agenda line: a day header (event == null) or an item. */
data class AgendaLine(val text: String, val event: WidgetEvent?)

/**
 * Pure widget logic (no Android APIs) so it can be unit tested on the JVM.
 * Days are compared as `yyyymmdd` ints in the device time zone; all-day events
 * are read in UTC because CalendarContract stores them as UTC midnights.
 */
object WidgetLogic {
    const val SMALL_MIN_WIDTH_DP = 110
    const val WIDE_MIN_WIDTH_DP = 220
    /** With the week number shown, Tomorrow needs 4 cells (3 cells is ~222-276dp). */
    const val WIDE_WITH_WEEK_NUMBER_MIN_WIDTH_DP = 290
    const val GRID_MIN_HEIGHT_DP = 136
    const val GRID_TEXT_MIN_WIDTH_DP = 250
    const val ROW_HEIGHT_DP = 20
    private val utc: TimeZone = TimeZone.getTimeZone("UTC")

    fun upNextLayoutFor(widthDp: Int, showWeekNumber: Boolean = false): UpNextLayout = when {
        widthDp < SMALL_MIN_WIDTH_DP -> UpNextLayout.TINY
        widthDp < (if (showWeekNumber) WIDE_WITH_WEEK_NUMBER_MIN_WIDTH_DP else WIDE_MIN_WIDTH_DP) ->
            UpNextLayout.SMALL
        else -> UpNextLayout.WIDE
    }

    /** One launcher row is too short for the 3/4 grid; it gets a 7-day strip. */
    fun weekLayoutFor(heightDp: Int): WeekLayout =
        if (heightDp >= GRID_MIN_HEIGHT_DP) WeekLayout.GRID else WeekLayout.STRIP

    /**
     * Dots that fit under a day title in a grid column too narrow for text rows:
     * half the width minus widget padding (~24dp), day padding (12dp) and room for
     * "+N" (16dp), 8dp per dot. At least one.
     */
    fun gridDotsCapacity(widthDp: Int): Int = maxOf(1, ((widthDp - 24) / 2 - 12 - 16) / 8)

    /**
     * Dots per day in the 7-column strip: column width (width minus ~16dp
     * padding, over 7) minus ~4dp breathing room, 8dp per dot, between 1 and 3.
     */
    fun stripDotsCapacity(widthDp: Int): Int = (((widthDp - 16) / 7 - 4) / 8).coerceIn(1, 3)

    /** Up to [max] item colors for a day strip, plus how many items are left out. */
    fun dots(items: List<WidgetEvent>, max: Int = 3): Pair<List<Int>, Int> =
        items.take(max).map { it.color } to maxOf(0, items.size - max)

    /** Dots in the current date widget: width minus padding (~20dp) and "+N" (~16dp), 8dp per dot. */
    fun dateDotsCapacity(widthDp: Int): Int = ((widthDp - 36) / 8).coerceIn(1, 8)

    fun itemCountLabel(count: Int): String = when (count) {
        0 -> "No items"
        1 -> "1 item"
        else -> "$count items"
    }

    fun dayOfMonth(millis: Long, tz: TimeZone): Int =
        Calendar.getInstance(tz).apply { timeInMillis = millis }.get(Calendar.DAY_OF_MONTH)

    /** Weekday in the system language, upper case like the other widget labels: `SAT` or `SATURDAY`. */
    fun weekdayName(millis: Long, tz: TimeZone, locale: Locale, short: Boolean): String =
        localized(if (short) "EEE" else "EEEE", millis, tz, locale).trimEnd('.').uppercase(locale)

    /** Stand-alone short month in the system language: `Dec`. */
    fun shortMonthName(millis: Long, tz: TimeZone, locale: Locale): String =
        localized("LLL", millis, tz, locale).trimEnd('.').replaceFirstChar { it.titlecase(locale) }

    private fun localized(pattern: String, millis: Long, tz: TimeZone, locale: Locale): String =
        SimpleDateFormat(pattern, locale).apply { timeZone = tz }.format(Date(millis))

    /** One-line rows that fit in [heightDp] after [reservedDp]; at least [min]. */
    fun rowsThatFit(heightDp: Int, reservedDp: Int, min: Int = 1): Int =
        maxOf(min, (heightDp - reservedDp) / ROW_HEIGHT_DP)

    fun dayKey(millis: Long, tz: TimeZone): Int {
        val calendar = Calendar.getInstance(tz).apply { timeInMillis = millis }
        return calendar.get(Calendar.YEAR) * 10000 +
            (calendar.get(Calendar.MONTH) + 1) * 100 +
            calendar.get(Calendar.DAY_OF_MONTH)
    }

    /** Start of the day [days] after the day containing [millis], in [tz]. */
    fun startOfDay(millis: Long, tz: TimeZone, days: Int = 0): Long =
        Calendar.getInstance(tz).apply {
            timeInMillis = millis
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            add(Calendar.DAY_OF_MONTH, days)
        }.timeInMillis

    /** Whether [event] covers the local day [day] (a `yyyymmdd` key). */
    fun occursOn(event: WidgetEvent, day: Int, tz: TimeZone): Boolean {
        val zone = if (event.allDay) utc else tz
        val first = dayKey(event.begin, zone)
        // End is exclusive; a zero-length event still belongs to its start day.
        val last = dayKey(maxOf(event.begin, event.end - 1), zone)
        return day in first..last
    }

    /** Items on [day]: all-day first, then by start time. */
    fun itemsOn(events: List<WidgetEvent>, day: Int, tz: TimeZone): List<WidgetEvent> =
        events.filter { occursOn(it, day, tz) }
            .sortedWith(compareBy<WidgetEvent>({ !it.allDay }, { it.begin }))

    /**
     * The next timed item that has not ended (ongoing items count). Falls back to
     * the first all-day item that has not ended when nothing timed is ahead.
     */
    fun upNext(events: List<WidgetEvent>, now: Long): WidgetEvent? {
        val pending = events.filter { it.end > now }.sortedBy { it.begin }
        return pending.firstOrNull { !it.allDay } ?: pending.firstOrNull()
    }

    fun timeLabel(millis: Long, tz: TimeZone): String {
        val calendar = Calendar.getInstance(tz).apply { timeInMillis = millis }
        return String.format(
            Locale.ROOT,
            "%02d:%02d",
            calendar.get(Calendar.HOUR_OF_DAY),
            calendar.get(Calendar.MINUTE),
        )
    }

    /** "Today", "Tomorrow" or a short weekday for the day of [millis]. */
    fun dayLabel(millis: Long, now: Long, tz: TimeZone): String {
        val day = dayKey(millis, tz)
        return when (day) {
            dayKey(now, tz) -> "Today"
            dayKey(startOfDay(now, tz, 1), tz) -> "Tomorrow"
            else -> shortWeekday(millis, tz)
        }
    }

    /** "Today 14:00", "Now · until 15:00", "Tomorrow · All day", ... */
    fun whenLabel(event: WidgetEvent, now: Long, tz: TimeZone): String = when {
        event.allDay -> {
            val day = dayKey(now, tz)
            if (occursOn(event, day, tz)) {
                "Today · All day"
            } else {
                // All-day begin is a UTC midnight; label that calendar date.
                val local = Calendar.getInstance(tz).apply {
                    val u = Calendar.getInstance(utc).apply { timeInMillis = event.begin }
                    clear()
                    set(u.get(Calendar.YEAR), u.get(Calendar.MONTH), u.get(Calendar.DAY_OF_MONTH))
                }.timeInMillis
                "${dayLabel(local, now, tz)} · All day"
            }
        }
        event.begin <= now -> "Now · until ${timeLabel(event.end, tz)}"
        else -> "${dayLabel(event.begin, now, tz)} ${timeLabel(event.begin, tz)}"
    }

    /** One-line row text, e.g. "09:00 Standup"; all-day items show only the title. */
    fun rowText(event: WidgetEvent, tz: TimeZone): String =
        if (event.allDay) event.title else "${timeLabel(event.begin, tz)} ${event.title}"

    /**
     * Rows for one day in [rows] lines: items, with the last line replaced by
     * "+N more" when they do not fit. With a single line the count is appended
     * to the first item instead. A null event marks the "+N more" line.
     */
    fun dayRows(items: List<WidgetEvent>, rows: Int, tz: TimeZone): List<Pair<WidgetEvent?, String>> {
        if (items.size <= rows) return items.map { it to rowText(it, tz) }
        if (rows <= 1) {
            val first = items.first()
            return listOf(first to "${rowText(first, tz)} +${items.size - 1}")
        }
        val shown = items.take(rows - 1)
        return shown.map<WidgetEvent, Pair<WidgetEvent?, String>> { it to rowText(it, tz) } +
            (null to "+${items.size - shown.size} more")
    }

    /** "Today · Sun 6", "Tomorrow · Mon 7" or "Tue 8" for the day starting at [dayStart]. */
    fun dayHeaderLabel(dayStart: Long, now: Long, tz: TimeZone): String {
        val date = "${shortWeekday(dayStart, tz)} ${dayKey(dayStart, tz) % 100}"
        return when (val label = dayLabel(dayStart, now, tz)) {
            "Today", "Tomorrow" -> "$label · $date"
            else -> date
        }
    }

    /**
     * Agenda from today for [days] days: a header per day that has items, then its
     * items. Cut to [maxLines] without ending on a lone header.
     */
    fun agendaLines(
        events: List<WidgetEvent>,
        now: Long,
        tz: TimeZone,
        maxLines: Int,
        days: Int = 14,
    ): List<AgendaLine> {
        val lines = mutableListOf<AgendaLine>()
        for (offset in 0 until days) {
            val dayStart = startOfDay(now, tz, offset)
            // Today hides what already ended.
            val items = itemsOn(events, dayKey(dayStart, tz), tz)
                .filter { offset > 0 || it.end > now }
            if (items.isEmpty()) continue
            lines.add(AgendaLine(dayHeaderLabel(dayStart, now, tz), null))
            items.forEach { lines.add(AgendaLine(rowText(it, tz), it)) }
        }
        val cut = lines.take(maxOf(0, maxLines))
        return if (cut.lastOrNull()?.event == null) cut.dropLast(1) else cut
    }

    /** 6x7 day keys for the month of [now], starting on Monday or Sunday. */
    fun monthGrid(now: Long, tz: TimeZone, startsOnSunday: Boolean): List<List<Int>> {
        val first = Calendar.getInstance(tz).apply {
            timeInMillis = startOfDay(now, tz)
            set(Calendar.DAY_OF_MONTH, 1)
        }.timeInMillis
        val start = weekStart(first, tz, startsOnSunday)
        return (0 until 6).map { week ->
            (0 until 7).map { day -> dayKey(startOfDay(start, tz, week * 7 + day), tz) }
        }
    }

    /**
     * Which month rows to show when only [fit] rows fit: all six when they fit,
     * else a window that starts at the row containing [today].
     */
    fun visibleMonthRows(grid: List<List<Int>>, today: Int, fit: Int): List<List<Int>> {
        if (fit >= grid.size) return grid
        val todayRow = grid.indexOfFirst { today in it }.coerceAtLeast(0)
        val from = minOf(todayRow, grid.size - maxOf(1, fit))
        return grid.subList(from, from + maxOf(1, fit))
    }

    fun monthTitle(now: Long, tz: TimeZone): String {
        val calendar = Calendar.getInstance(tz).apply { timeInMillis = now }
        val month = arrayOf(
            "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December",
        )[calendar.get(Calendar.MONTH)]
        return "$month ${calendar.get(Calendar.YEAR)}"
    }

    /** Monday- or Sunday-based week start containing [now]. */
    fun weekStart(now: Long, tz: TimeZone, startsOnSunday: Boolean): Long {
        val calendar = Calendar.getInstance(tz).apply { timeInMillis = startOfDay(now, tz) }
        val weekday = calendar.get(Calendar.DAY_OF_WEEK) // Sunday = 1
        val offset = if (startsOnSunday) weekday - Calendar.SUNDAY else (weekday + 5) % 7
        calendar.add(Calendar.DAY_OF_MONTH, -offset)
        return calendar.timeInMillis
    }

    fun shortWeekday(millis: Long, tz: TimeZone): String {
        val calendar = Calendar.getInstance(tz).apply { timeInMillis = millis }
        return arrayOf("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")[
            calendar.get(Calendar.DAY_OF_WEEK) - 1,
        ]
    }

    /**
     * Week number of the day containing [millis] by [locale]'s week rules (first day of
     * the week and minimal days in week 1): ISO-8601 for e.g. nl-NL, Sunday-based for en-US.
     */
    fun weekNumber(millis: Long, tz: TimeZone, locale: Locale = Locale.getDefault()): Int =
        Calendar.getInstance(tz, locale).apply { timeInMillis = millis }.get(Calendar.WEEK_OF_YEAR)

    /**
     * Number of the week containing [now] as the app shows it (Monday or Sunday start),
     * taken from its middle day, so widgets, icon and the app title always agree.
     */
    fun displayedWeekNumber(
        now: Long,
        tz: TimeZone,
        startsOnSunday: Boolean,
        locale: Locale = Locale.getDefault(),
    ): Int = weekNumber(startOfDay(weekStart(now, tz, startsOnSunday), tz, 3), tz, locale)

    /** Earliest moment the shown content can change: next start/end or midnight. */
    fun nextRefresh(events: List<WidgetEvent>, now: Long, tz: TimeZone): Long {
        val boundaries = events.flatMap { listOf(it.begin, it.end) }.filter { it > now }
        val midnight = startOfDay(now, tz, 1)
        return maxOf(now + 60_000L, minOf(midnight, boundaries.minOrNull() ?: midnight))
    }
}
