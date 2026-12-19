package com.pmk.week_calendar

import java.net.URI
import java.util.Calendar
import java.util.TimeZone

class IcsException(message: String) : Exception(message)

/** One VEVENT. All-day events use UTC midnights, like CalendarContract. */
data class IcsEvent(
    val uid: String,
    val title: String,
    val description: String,
    val location: String,
    val start: Long,
    val end: Long,
    val allDay: Boolean,
    val timeZone: String,
    val rrule: String? = null,
    val exdates: List<Long> = emptyList(),
    /** Set on an override of one occurrence of the recurring event [uid]. */
    val recurrenceId: Long? = null,
)

data class IcsCalendar(val name: String?, val events: List<IcsEvent>)

/** Pure iCalendar (RFC 5545) reading for read-only subscriptions. */
object IcsParser {
    private val dateRegex = Regex("""^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$""")
    private val durationRegex =
        Regex("""^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$""")
    private val utc: TimeZone = TimeZone.getTimeZone("UTC")

    /** https URL to fetch, or null. webcal:// and webcals:// mean https://. */
    fun normalizeUrl(input: String): String? {
        val trimmed = input.trim()
        val url = Regex("^webcals?://", RegexOption.IGNORE_CASE).replace(trimmed, "https://")
        val uri = try {
            URI(url)
        } catch (_: Exception) {
            return null
        }
        if (!uri.scheme.equals("https", ignoreCase = true) || uri.host.isNullOrEmpty()) {
            return null
        }
        return url
    }

    fun parse(text: String, defaultZone: TimeZone = TimeZone.getDefault()): IcsCalendar {
        if (!text.contains("BEGIN:VCALENDAR")) {
            throw IcsException("This URL does not return an iCalendar (ICS) file.")
        }
        val lines = text.replace("\r\n", "\n").replace('\r', '\n')
            .replace(Regex("\n[ \t]"), "")
            .split('\n')

        var calendarName: String? = null
        val components = ArrayDeque<String>()
        var properties = mutableMapOf<String, Pair<Map<String, String>, String>>()
        var exdates = mutableListOf<Long>()
        val masters = mutableListOf<IcsEvent>()
        val overrides = mutableListOf<IcsEvent>()
        val cancelled = mutableListOf<Pair<String, Long>>()

        for (line in lines) {
            val (name, params, value) = splitLine(line) ?: continue
            when {
                name == "BEGIN" -> {
                    components.addLast(value.trim().uppercase())
                    if (components.last() == "VEVENT") {
                        properties = mutableMapOf()
                        exdates = mutableListOf()
                    }
                }
                name == "END" -> {
                    if (components.lastOrNull() == "VEVENT") {
                        val isCancelled =
                            properties["STATUS"]?.second?.trim().equals("CANCELLED", true)
                        val event = toEvent(properties, exdates, defaultZone)
                        when {
                            event == null -> Unit
                            event.recurrenceId != null && isCancelled ->
                                cancelled.add(event.uid to event.recurrenceId)
                            isCancelled -> Unit
                            event.recurrenceId != null -> overrides.add(event)
                            else -> masters.add(event)
                        }
                    }
                    components.removeLastOrNull()
                }
                components.lastOrNull() == "VCALENDAR" && name == "X-WR-CALNAME" ->
                    calendarName = unescape(value).trim().ifEmpty { null }
                components.lastOrNull() != "VEVENT" -> Unit
                name == "EXDATE" -> value.split(',').forEach { part ->
                    parseDate(part, params["TZID"], defaultZone)?.let { exdates.add(it.first) }
                }
                else -> properties.putIfAbsent(name, params to value)
            }
        }

        // A cancelled occurrence is an excluded date of its recurring event.
        val events = masters.map { master ->
            val extra = cancelled.filter { it.first == master.uid }.map { it.second }
            if (extra.isEmpty() || master.rrule == null) master
            else master.copy(exdates = master.exdates + extra)
        }
        return IcsCalendar(calendarName, events + overrides)
    }

    /** RFC 2445 DURATION for CalendarContract recurring events. */
    fun providerDuration(event: IcsEvent): String {
        val millis = event.end - event.start
        return if (event.allDay) {
            "P${(millis / 86_400_000L).coerceAtLeast(1)}D"
        } else {
            "PT${(millis / 1_000L).coerceAtLeast(0)}S"
        }
    }

    /** CalendarContract EXDATE: comma-separated UTC date-times. */
    fun providerExdates(times: List<Long>): String =
        times.joinToString(",") { time ->
            val c = Calendar.getInstance(utc).apply { timeInMillis = time }
            "%04d%02d%02dT%02d%02d%02dZ".format(
                c.get(Calendar.YEAR),
                c.get(Calendar.MONTH) + 1,
                c.get(Calendar.DAY_OF_MONTH),
                c.get(Calendar.HOUR_OF_DAY),
                c.get(Calendar.MINUTE),
                c.get(Calendar.SECOND),
            )
        }

    private fun toEvent(
        properties: Map<String, Pair<Map<String, String>, String>>,
        exdates: List<Long>,
        defaultZone: TimeZone,
    ): IcsEvent? {
        val (startParams, startValue) = properties["DTSTART"] ?: return null
        val (start, allDay) = parseDate(startValue, startParams["TZID"], defaultZone) ?: return null
        val zone = if (allDay) utc else zoneFor(startParams["TZID"]) ?: defaultZone
        val end = properties["DTEND"]?.let { (params, value) ->
            parseDate(value, params["TZID"], defaultZone)?.first
        } ?: properties["DURATION"]?.let { parseDuration(it.second)?.plus(start) }
            ?: (if (allDay) start + 86_400_000L else start)
        val title = properties["SUMMARY"]?.let { unescape(it.second).trim() }.orEmpty()
        return IcsEvent(
            uid = properties["UID"]?.second?.trim()?.ifEmpty { null }
                ?: "$start-${title.hashCode()}",
            title = title,
            description = properties["DESCRIPTION"]?.let { unescape(it.second) }.orEmpty(),
            location = properties["LOCATION"]?.let { unescape(it.second) }.orEmpty(),
            start = start,
            end = maxOf(end, start),
            allDay = allDay,
            timeZone = zone.id,
            rrule = properties["RRULE"]?.second?.trim()?.ifEmpty { null },
            exdates = exdates,
            recurrenceId = properties["RECURRENCE-ID"]?.let { (params, value) ->
                parseDate(value, params["TZID"], defaultZone)?.first
            },
        )
    }

    /** Millis and whether the value is a whole date (all-day). */
    private fun parseDate(value: String, tzid: String?, defaultZone: TimeZone): Pair<Long, Boolean>? {
        val match = dateRegex.find(value.trim()) ?: return null
        val g = match.groupValues
        if (g[4].isEmpty()) {
            return Calendar.getInstance(utc).apply {
                clear()
                set(g[1].toInt(), g[2].toInt() - 1, g[3].toInt())
            }.timeInMillis to true
        }
        val zone = if (g[7] == "Z") utc else zoneFor(tzid) ?: defaultZone
        return Calendar.getInstance(zone).apply {
            clear()
            set(g[1].toInt(), g[2].toInt() - 1, g[3].toInt(), g[4].toInt(), g[5].toInt(), g[6].toInt())
        }.timeInMillis to false
    }

    // shortcut: only IANA ids (also behind a /mozilla.org/... prefix); Windows
    // names fall back to the device zone, upgrade by reading VTIMEZONE if needed.
    private fun zoneFor(tzid: String?): TimeZone? {
        val id = tzid?.trim()?.trim('"')?.ifEmpty { null } ?: return null
        for (candidate in listOf(id, id.split('/').takeLast(2).joinToString("/"))) {
            val zone = TimeZone.getTimeZone(candidate)
            if (zone.id != "GMT" || candidate == "GMT") return zone
        }
        return null
    }

    private fun parseDuration(value: String): Long? {
        val g = durationRegex.find(value.trim())?.groupValues ?: return null
        fun n(i: Int) = g[i].toLongOrNull() ?: 0L
        val millis = ((n(2) * 7 + n(3)) * 86_400L + n(4) * 3_600L + n(5) * 60L + n(6)) * 1_000L
        return if (g[1] == "-") -millis else millis
    }

    private fun splitLine(line: String): Triple<String, Map<String, String>, String>? {
        var inQuotes = false
        var colon = -1
        for (i in line.indices) {
            when {
                line[i] == '"' -> inQuotes = !inQuotes
                line[i] == ':' && !inQuotes -> { colon = i; break }
            }
        }
        if (colon <= 0) return null
        val head = line.substring(0, colon).split(';')
        val params = head.drop(1).mapNotNull { param ->
            val parts = param.split('=', limit = 2)
            if (parts.size == 2) parts[0].trim().uppercase() to parts[1].trim().trim('"') else null
        }.toMap()
        return Triple(head[0].trim().uppercase(), params, line.substring(colon + 1))
    }

    private fun unescape(value: String): String = buildString {
        var i = 0
        while (i < value.length) {
            val c = value[i]
            if (c == '\\' && i + 1 < value.length) {
                val next = value[i + 1]
                append(if (next == 'n' || next == 'N') '\n' else next)
                i += 2
            } else {
                append(c)
                i++
            }
        }
    }
}
