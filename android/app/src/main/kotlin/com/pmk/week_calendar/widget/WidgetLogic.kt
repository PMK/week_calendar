package com.pmk.week_calendar.widget

import java.util.Calendar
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

/**
 * Pure widget logic (no Android APIs) so it can be unit tested on the JVM.
 * Days are compared as `yyyymmdd` ints in the device time zone; all-day events
 * are read in UTC because CalendarContract stores them as UTC midnights.
 */
object WidgetLogic {
    const val SMALL_MIN_WIDTH_DP = 110
    const val WIDE_MIN_WIDTH_DP = 220
    const val GRID_MIN_HEIGHT_DP = 136
    const val ROW_HEIGHT_DP = 20
    private val utc: TimeZone = TimeZone.getTimeZone("UTC")

    fun upNextLayoutFor(widthDp: Int): UpNextLayout = when {
        widthDp < SMALL_MIN_WIDTH_DP -> UpNextLayout.TINY
        widthDp < WIDE_MIN_WIDTH_DP -> UpNextLayout.SMALL
        else -> UpNextLayout.WIDE
    }

    /** One launcher row is too short for the 3/4 grid; it gets a 7-day strip. */
    fun weekLayoutFor(heightDp: Int): WeekLayout =
        if (heightDp >= GRID_MIN_HEIGHT_DP) WeekLayout.GRID else WeekLayout.STRIP

    /** Up to [max] item colors for a day strip, plus how many items are left out. */
    fun dots(items: List<WidgetEvent>, max: Int = 3): Pair<List<Int>, Int> =
        items.take(max).map { it.color } to maxOf(0, items.size - max)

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

    /** Timed items after [next], in start order. */
    fun upcomingAfter(
        events: List<WidgetEvent>,
        next: WidgetEvent?,
        now: Long,
        limit: Int,
    ): List<WidgetEvent> =
        events.filter { !it.allDay && it.end > now && it != next && (next == null || it.begin >= next.begin) }
            .sortedBy { it.begin }
            .take(limit)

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

    /** Short form for a 1x1 widget: "Now", "14:00", "Tmrw 09:00", "Mon", "All day". */
    fun shortWhenLabel(event: WidgetEvent, now: Long, tz: TimeZone): String {
        val full = whenLabel(event, now, tz).replace("Tomorrow", "Tmrw")
        return when {
            full.startsWith("Now") -> "Now"
            full == "Today · All day" -> "All day"
            full.endsWith(" · All day") -> full.removeSuffix(" · All day")
            full.startsWith("Today ") -> full.removePrefix("Today ")
            else -> full
        }
    }

    /** One-line row text, e.g. "09:00 Standup" or "Tue 09:00 Standup". */
    fun rowText(event: WidgetEvent, tz: TimeZone, withDay: Boolean = false, now: Long = 0): String {
        if (event.allDay) return event.title
        val time = timeLabel(event.begin, tz)
        return if (withDay) "${dayLabel(event.begin, now, tz)} $time ${event.title}" else "$time ${event.title}"
    }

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

    /** ISO-8601 week number of the day containing [millis]. */
    fun isoWeek(millis: Long, tz: TimeZone): Int =
        Calendar.getInstance(tz).apply {
            firstDayOfWeek = Calendar.MONDAY
            minimalDaysInFirstWeek = 4
            timeInMillis = millis
        }.get(Calendar.WEEK_OF_YEAR)

    /** Earliest moment the shown content can change: next start/end or midnight. */
    fun nextRefresh(events: List<WidgetEvent>, now: Long, tz: TimeZone): Long {
        val boundaries = events.flatMap { listOf(it.begin, it.end) }.filter { it > now }
        val midnight = startOfDay(now, tz, 1)
        return maxOf(now + 60_000L, minOf(midnight, boundaries.minOrNull() ?: midnight))
    }
}
