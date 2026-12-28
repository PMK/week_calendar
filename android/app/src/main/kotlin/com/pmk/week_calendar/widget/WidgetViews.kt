package com.pmk.week_calendar.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import com.pmk.week_calendar.LauncherIconManager
import com.pmk.week_calendar.MainActivity
import com.pmk.week_calendar.R
import java.util.Locale
import java.util.TimeZone

/** RemoteViews pieces shared by the widgets. */
object WidgetViews {
    fun startsOnSunday(context: Context): Boolean =
        context.getSharedPreferences(LauncherIconManager.settingsName, Context.MODE_PRIVATE)
            .getString("weekStartDay", null) == "sunday"

    /** Week rules of where the device is set to be; see [WidgetLogic.weekRulesLocale]. */
    fun weekRulesLocale(tz: TimeZone = TimeZone.getDefault()): Locale {
        val region = try {
            android.icu.util.TimeZone.getRegion(tz.id)
        } catch (_: IllegalArgumentException) {
            null // Custom ids like GMT+01:00 have no region.
        }
        return WidgetLogic.weekRulesLocale(Locale.getDefault(), region)
    }

    fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun permissionMessage(context: Context) =
        RemoteViews(context.packageName, R.layout.widget_up_next).apply {
            setTextViewText(R.id.next_label, "WEEK CALENDAR")
            setTextViewText(R.id.next_title, "Open Week Calendar to allow calendar access.")
            setViewVisibility(R.id.next_color, View.GONE)
            setViewVisibility(R.id.side_panel, View.GONE)
        }

    fun row(context: Context, event: WidgetEvent, text: String) =
        RemoteViews(context.packageName, R.layout.widget_row).apply {
            setTextViewText(R.id.row_text, text)
            setInt(R.id.row_color, "setColorFilter", event.color)
        }

    fun emptyRow(context: Context, text: String) =
        RemoteViews(context.packageName, R.layout.widget_row).apply {
            setTextViewText(R.id.row_text, text)
            setViewVisibility(R.id.row_color, View.INVISIBLE)
        }

    /** Portrait size in dp: launchers report min width and max height for portrait. */
    fun sizeDp(manager: AppWidgetManager, widgetId: Int): Pair<Int, Int> {
        val options = manager.getAppWidgetOptions(widgetId)
        return options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110) to
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 40)
    }
}

/**
 * Shared provider plumbing: render every widget, schedule the next refresh,
 * redraw on resize and drop per-widget settings on removal.
 */
abstract class CalendarWidgetProvider : AppWidgetProvider() {
    /** Draws one widget and returns when its content next changes. */
    abstract fun render(context: Context, manager: AppWidgetManager, widgetId: Int, now: Long, tz: TimeZone): Long

    override fun onUpdate(context: Context, manager: AppWidgetManager, widgetIds: IntArray) {
        val tz = TimeZone.getDefault()
        val now = System.currentTimeMillis()
        var refreshAt = WidgetLogic.startOfDay(now, tz, 1)
        for (id in widgetIds) {
            refreshAt = minOf(refreshAt, render(context, manager, id, now, tz))
        }
        WidgetRefresh.scheduleAt(context, javaClass, refreshAt)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        widgetId: Int,
        newOptions: Bundle,
    ) {
        render(context, manager, widgetId, System.currentTimeMillis(), TimeZone.getDefault())
    }

    override fun onDeleted(context: Context, widgetIds: IntArray) {
        WidgetPrefs.delete(context, widgetIds)
    }
}
