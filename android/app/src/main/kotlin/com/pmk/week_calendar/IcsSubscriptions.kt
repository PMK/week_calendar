package com.pmk.week_calendar

import android.content.ContentProviderOperation
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.provider.CalendarContract
import com.pmk.week_calendar.widget.WidgetRefresh
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.TimeZone

/**
 * Read-only ICS subscriptions, stored as local CalendarProvider calendars so
 * the app, its widgets and other calendar apps all read them via Instances.
 * The feed URL is kept in CAL_SYNC1 and the last refresh time in CAL_SYNC2.
 */
object IcsSubscriptions {
    const val ACCOUNT_NAME = "Week Calendar"
    private const val ACCOUNT_TYPE = CalendarContract.ACCOUNT_TYPE_LOCAL
    private const val REFRESH_AFTER_MILLIS = 60 * 60 * 1000L
    private const val MAX_BYTES = 20 * 1024 * 1024
    private const val BATCH_SIZE = 200

    private val selection =
        "${CalendarContract.Calendars.ACCOUNT_TYPE} = ? AND " +
            "${CalendarContract.Calendars.ACCOUNT_NAME} = ? AND " +
            "${CalendarContract.Calendars.CAL_SYNC1} IS NOT NULL"
    private val selectionArgs = arrayOf(ACCOUNT_TYPE, ACCOUNT_NAME)

    fun isSubscription(accountName: String?, accountType: String?) =
        accountType == ACCOUNT_TYPE && accountName == ACCOUNT_NAME

    private fun asSyncAdapter(uri: Uri): Uri = uri.buildUpon()
        .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
        .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_NAME, ACCOUNT_NAME)
        .appendQueryParameter(CalendarContract.Calendars.ACCOUNT_TYPE, ACCOUNT_TYPE)
        .build()

    private fun calendarUri(id: Long) =
        asSyncAdapter(ContentUris.withAppendedId(CalendarContract.Calendars.CONTENT_URI, id))

    // The provider allows no selection on an id URI, so ownership goes in the selection.
    private fun ownedCalendar(id: Long) =
        "${CalendarContract.Calendars._ID} = $id AND $selection"

    fun list(context: Context): List<Map<String, Any?>> {
        val rows = mutableListOf<Map<String, Any?>>()
        context.contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI,
            arrayOf(
                CalendarContract.Calendars._ID,
                CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                CalendarContract.Calendars.CAL_SYNC1,
                CalendarContract.Calendars.CALENDAR_COLOR,
            ),
            selection,
            selectionArgs,
            "${CalendarContract.Calendars.CALENDAR_DISPLAY_NAME} ASC",
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                rows.add(
                    mapOf(
                        "id" to cursor.getLong(0).toString(),
                        "name" to cursor.getString(1).orEmpty(),
                        "url" to cursor.getString(2).orEmpty(),
                        "color" to (cursor.getInt(3).toLong() and 0xffffffffL),
                    ),
                )
            }
        }
        return rows
    }

    /** Validates and downloads [input] first, so a bad URL never adds a calendar. */
    fun subscribe(context: Context, input: String, color: Int): String {
        val url = IcsParser.normalizeUrl(input)
            ?: throw IcsException("Enter an https:// or webcal:// URL.")
        if (list(context).any { it["url"] == url }) {
            throw IcsException("You are already subscribed to this URL.")
        }
        val calendar = IcsParser.parse(download(url))
        val values = ContentValues().apply {
            put(CalendarContract.Calendars.ACCOUNT_NAME, ACCOUNT_NAME)
            put(CalendarContract.Calendars.ACCOUNT_TYPE, ACCOUNT_TYPE)
            put(CalendarContract.Calendars.OWNER_ACCOUNT, ACCOUNT_NAME)
            put(CalendarContract.Calendars.NAME, url)
            put(
                CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                calendar.name ?: Uri.parse(url).host ?: url,
            )
            put(CalendarContract.Calendars.CALENDAR_COLOR, color)
            put(
                CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
                CalendarContract.Calendars.CAL_ACCESS_READ,
            )
            put(CalendarContract.Calendars.CALENDAR_TIME_ZONE, TimeZone.getDefault().id)
            put(CalendarContract.Calendars.VISIBLE, 1)
            put(CalendarContract.Calendars.SYNC_EVENTS, 1)
            put(CalendarContract.Calendars.CAL_SYNC1, url)
        }
        val uri = context.contentResolver.insert(
            asSyncAdapter(CalendarContract.Calendars.CONTENT_URI),
            values,
        ) ?: throw IcsException("Could not create the calendar.")
        val id = ContentUris.parseId(uri)
        try {
            replaceEvents(context, id, calendar)
        } catch (error: Exception) {
            context.contentResolver.delete(calendarUri(id), null, null)
            throw error
        }
        WidgetRefresh.updateAll(context)
        return id.toString()
    }

    /** Deleting the calendar as its sync adapter removes its events too. */
    fun unsubscribe(context: Context, id: Long) {
        context.contentResolver.delete(
            asSyncAdapter(CalendarContract.Calendars.CONTENT_URI),
            ownedCalendar(id),
            selectionArgs,
        )
        WidgetRefresh.updateAll(context)
    }

    fun setColor(context: Context, id: Long, color: Int) {
        context.contentResolver.update(
            asSyncAdapter(CalendarContract.Calendars.CONTENT_URI),
            ContentValues().apply { put(CalendarContract.Calendars.CALENDAR_COLOR, color) },
            ownedCalendar(id),
            selectionArgs,
        )
        WidgetRefresh.updateAll(context)
    }

    /**
     * Downloads every subscription refreshed over an hour ago (all with
     * [force]). A failing feed keeps its last events. True if any changed.
     */
    fun refreshAll(context: Context, force: Boolean): Boolean {
        val due = mutableListOf<Pair<Long, String>>()
        context.contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI,
            arrayOf(
                CalendarContract.Calendars._ID,
                CalendarContract.Calendars.CAL_SYNC1,
                CalendarContract.Calendars.CAL_SYNC2,
            ),
            selection,
            selectionArgs,
            null,
        )?.use { cursor ->
            val now = System.currentTimeMillis()
            while (cursor.moveToNext()) {
                val last = cursor.getString(2)?.toLongOrNull() ?: 0L
                if (force || now - last > REFRESH_AFTER_MILLIS) {
                    due.add(cursor.getLong(0) to cursor.getString(1))
                }
            }
        }
        var changed = false
        for ((id, url) in due) {
            try {
                replaceEvents(context, id, IcsParser.parse(download(url)))
                changed = true
            } catch (_: Exception) {
                // ponytail: offline or broken feed; retried on the next refresh.
            }
        }
        if (changed) WidgetRefresh.updateAll(context)
        return changed
    }

    private fun download(url: String): String {
        val connection = try {
            URL(url).openConnection() as HttpURLConnection
        } catch (_: Exception) {
            throw IcsException("Enter an https:// or webcal:// URL.")
        }
        try {
            connection.connectTimeout = 15_000
            connection.readTimeout = 30_000
            connection.setRequestProperty("Accept", "text/calendar, */*")
            connection.setRequestProperty("User-Agent", "WeekCalendar")
            val code = try {
                connection.responseCode
            } catch (_: Exception) {
                throw IcsException("Could not reach the server. Check the URL and your connection.")
            }
            if (code !in 200..299) {
                throw IcsException("The server answered HTTP $code.")
            }
            val output = ByteArrayOutputStream()
            connection.inputStream.use { input ->
                val buffer = ByteArray(16 * 1024)
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    output.write(buffer, 0, read)
                    if (output.size() > MAX_BYTES) {
                        throw IcsException("The calendar file is larger than 20 MB.")
                    }
                }
            }
            return output.toString(Charsets.UTF_8.name())
        } finally {
            connection.disconnect()
        }
    }

    /** Replaces all events of calendar [id]; recurring masters go in before their overrides. */
    private fun replaceEvents(context: Context, id: Long, calendar: IcsCalendar) {
        val eventsUri = asSyncAdapter(CalendarContract.Events.CONTENT_URI)
        context.contentResolver.delete(
            eventsUri,
            "${CalendarContract.Events.CALENDAR_ID} = ?",
            arrayOf(id.toString()),
        )
        val ordered = calendar.events.sortedBy { if (it.recurrenceId == null) 0 else 1 }
        val masterUids = ordered.filter { it.rrule != null }.map { it.uid }.toSet()
        ordered.chunked(BATCH_SIZE).forEach { chunk ->
            val operations = ArrayList<ContentProviderOperation>()
            for (event in chunk) {
                val values = ContentValues().apply {
                    put(CalendarContract.Events.CALENDAR_ID, id)
                    put(CalendarContract.Events.TITLE, event.title)
                    put(CalendarContract.Events.DESCRIPTION, event.description)
                    put(CalendarContract.Events.EVENT_LOCATION, event.location)
                    put(CalendarContract.Events.DTSTART, event.start)
                    put(CalendarContract.Events.EVENT_TIMEZONE, event.timeZone)
                    put(CalendarContract.Events.ALL_DAY, if (event.allDay) 1 else 0)
                    if (event.rrule != null && event.recurrenceId == null) {
                        put(CalendarContract.Events._SYNC_ID, event.uid)
                        put(CalendarContract.Events.RRULE, event.rrule)
                        put(CalendarContract.Events.DURATION, IcsParser.providerDuration(event))
                        if (event.exdates.isNotEmpty()) {
                            put(CalendarContract.Events.EXDATE, IcsParser.providerExdates(event.exdates))
                        }
                    } else {
                        put(CalendarContract.Events.DTEND, event.end)
                    }
                    // An override without its recurring event is shown as a plain event.
                    if (event.recurrenceId != null && event.uid in masterUids) {
                        put(CalendarContract.Events.ORIGINAL_SYNC_ID, event.uid)
                        put(CalendarContract.Events.ORIGINAL_INSTANCE_TIME, event.recurrenceId)
                        put(CalendarContract.Events.ORIGINAL_ALL_DAY, if (event.allDay) 1 else 0)
                    }
                }
                operations.add(ContentProviderOperation.newInsert(eventsUri).withValues(values).build())
            }
            context.contentResolver.applyBatch(CalendarContract.AUTHORITY, operations)
        }
        context.contentResolver.update(
            calendarUri(id),
            ContentValues().apply {
                put(CalendarContract.Calendars.CAL_SYNC2, System.currentTimeMillis().toString())
            },
            null,
            null,
        )
    }
}
