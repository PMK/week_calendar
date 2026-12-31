package com.pmk.week_calendar.widget

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.CalendarContract
import com.pmk.week_calendar.IcsSubscriptions
import com.pmk.week_calendar.LauncherIconManager

/** Reads calendar instances for widgets straight from CalendarContract. */
object WidgetData {
    fun hasCalendarPermission(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.READ_CALENDAR) ==
            PackageManager.PERMISSION_GRANTED

    /** Instances overlapping [from, to); [calendarIds] empty means all calendars. */
    fun events(context: Context, from: Long, to: Long, calendarIds: Set<String>): List<WidgetEvent> {
        if (!hasCalendarPermission(context)) return emptyList()
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon().also {
            ContentUris.appendId(it, from)
            ContentUris.appendId(it, to)
        }.build()
        val ids = calendarIds.mapNotNull { it.toLongOrNull() }
        val selection = if (ids.isEmpty()) {
            null
        } else {
            "${CalendarContract.Instances.CALENDAR_ID} IN (${ids.joinToString(",")})"
        }
        val events = mutableListOf<WidgetEvent>()
        try {
            context.contentResolver.query(
                uri,
                arrayOf(
                    CalendarContract.Instances.TITLE,
                    CalendarContract.Instances.BEGIN,
                    CalendarContract.Instances.END,
                    CalendarContract.Instances.ALL_DAY,
                    CalendarContract.Instances.DISPLAY_COLOR,
                ),
                selection,
                null,
                "${CalendarContract.Instances.BEGIN} ASC",
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    events.add(
                        WidgetEvent(
                            title = cursor.getString(0)?.trim().takeUnless { it.isNullOrEmpty() }
                                ?: "(No title)",
                            begin = cursor.getLong(1),
                            end = cursor.getLong(2),
                            allDay = cursor.getInt(3) != 0,
                            color = cursor.getInt(4),
                        ),
                    )
                }
            }
        } catch (_: SecurityException) {
            return emptyList()
        }
        return events
    }

    /** Calendars to offer in widget settings: id to "Name · account". */
    fun calendars(context: Context): List<Pair<String, String>> {
        if (!hasCalendarPermission(context)) return emptyList()
        val calendars = mutableListOf<Pair<String, String>>()
        context.contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI,
            arrayOf(
                CalendarContract.Calendars._ID,
                CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                CalendarContract.Calendars.ACCOUNT_NAME,
                CalendarContract.Calendars.ACCOUNT_TYPE,
            ),
            "${CalendarContract.Calendars.ACCOUNT_TYPE} != ? OR " +
                "${CalendarContract.Calendars.ACCOUNT_NAME} = ?",
            arrayOf(CalendarContract.ACCOUNT_TYPE_LOCAL, IcsSubscriptions.ACCOUNT_NAME),
            "${CalendarContract.Calendars.ACCOUNT_NAME} ASC, ${CalendarContract.Calendars.CALENDAR_DISPLAY_NAME} ASC",
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                calendars.add(cursor.getLong(0).toString() to "${cursor.getString(1)} · ${cursor.getString(2)}")
            }
        }
        return calendars
    }
}

/** Per-widget settings. */
object WidgetPrefs {
    private const val NAME = "week_calendar_widgets"

    private fun prefs(context: Context) = context.getSharedPreferences(NAME, Context.MODE_PRIVATE)

    fun calendarIds(context: Context, widgetId: Int): Set<String> =
        prefs(context).getStringSet("calendars_$widgetId", emptySet()) ?: emptySet()

    /** Up next: show the week number at 2x1 and wider (1x1 always shows it). */
    fun showWeekNumber(context: Context, widgetId: Int): Boolean =
        prefs(context).getBoolean("week_number_$widgetId", true)

    /** Current date: today's items as a number instead of color dots. */
    fun countAsNumber(context: Context, widgetId: Int): Boolean =
        prefs(context).getBoolean("count_number_$widgetId", false)

    /** Per-widget calendar type; null follows the app's Settings > Calendar type. */
    fun calendarSystemOverride(context: Context, widgetId: Int): CalendarSystem? =
        CalendarSystem.fromKey(prefs(context).getString("calendar_system_$widgetId", null))

    /**
     * The calendar type a widget labels dates with: its override, else the app's;
     * 13-month fixed follows the app's Year Day setting either way.
     */
    fun calendarSystem(context: Context, widgetId: Int): CalendarSystem {
        val app = context.getSharedPreferences(LauncherIconManager.settingsName, Context.MODE_PRIVATE)
        val system = calendarSystemOverride(context, widgetId)
            ?: CalendarSystem.fromKey(app.getString("calendarSystem", null))
            ?: CalendarSystem.GREGORIAN
        return CalendarSystem.withFixed13Variant(system, app.getString("fixed13Variant", null))
    }

    fun mode(context: Context, widgetId: Int): CalendarMode =
        CalendarMode.entries.firstOrNull { it.name == prefs(context).getString("mode_$widgetId", null) }
            ?: CalendarMode.MONTH

    fun save(
        context: Context,
        widgetId: Int,
        calendarIds: Set<String>,
        showWeekNumber: Boolean,
        mode: CalendarMode,
        countAsNumber: Boolean = false,
        calendarSystemOverride: CalendarSystem? = null,
    ) {
        prefs(context).edit()
            .putStringSet("calendars_$widgetId", calendarIds)
            .putBoolean("week_number_$widgetId", showWeekNumber)
            .putString("mode_$widgetId", mode.name)
            .putBoolean("count_number_$widgetId", countAsNumber)
            .putString("calendar_system_$widgetId", calendarSystemOverride?.key)
            .apply()
    }

    fun delete(context: Context, widgetIds: IntArray) {
        val editor = prefs(context).edit()
        for (id in widgetIds) {
            editor.remove("calendars_$id").remove("mode_$id")
                .remove("week_number_$id").remove("count_number_$id").remove("calendar_system_$id")
        }
        editor.apply()
    }
}

/** Triggers widget redraws: now (after app changes) and at the next boundary. */
object WidgetRefresh {
    private val providers = listOf(
        UpNextWidgetProvider::class.java,
        WeekWidgetProvider::class.java,
        CalendarModesWidgetProvider::class.java,
        CurrentDateWidgetProvider::class.java,
    )

    private fun updateIntent(context: Context, provider: Class<*>): Intent {
        val ids = AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, provider))
        return Intent(context, provider)
            .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
    }

    fun updateAll(context: Context) {
        for (provider in providers) {
            context.sendBroadcast(updateIntent(context, provider))
        }
    }

    /** Inexact alarm per provider; good enough for a glanceable widget and needs no permission. */
    fun scheduleAt(context: Context, provider: Class<*>, atMillis: Long) {
        val pending = PendingIntent.getBroadcast(
            context,
            providers.indexOf(provider).coerceAtLeast(0),
            updateIntent(context, provider),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        context.getSystemService(AlarmManager::class.java)?.set(AlarmManager.RTC, atMillis, pending)
    }
}
