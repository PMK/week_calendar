package com.pmk.week_calendar.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.view.View
import android.widget.RemoteViews
import com.pmk.week_calendar.R
import java.util.TimeZone

/**
 * "Week view" widget, 2x1 and bigger.
 * - One row high: a 7-day strip (weekday, date, up to 3 item color dots).
 * - Taller: the app's 3/4 day grid, items one line each, overflow as "+N more".
 */
class WeekWidgetProvider : CalendarWidgetProvider() {
    override fun render(context: Context, manager: AppWidgetManager, widgetId: Int, now: Long, tz: TimeZone): Long =
        renderWidget(context, manager, widgetId, now, tz)

    companion object {
        fun renderWidget(context: Context, manager: AppWidgetManager, widgetId: Int, now: Long, tz: TimeZone): Long {
            val (widthDp, heightDp) = WidgetViews.sizeDp(manager, widgetId)
            val start = WidgetLogic.weekStart(now, tz, WidgetViews.startsOnSunday(context))
            val events = WidgetData.events(
                context,
                start,
                WidgetLogic.startOfDay(start, tz, 7),
                WidgetPrefs.calendarIds(context, widgetId),
            )
            val system = WidgetPrefs.calendarSystem(context, widgetId)
            val views = when {
                !WidgetData.hasCalendarPermission(context) -> WidgetViews.permissionMessage(context)
                WidgetLogic.weekLayoutFor(heightDp) == WeekLayout.GRID ->
                    grid(context, events, start, now, tz, widthDp, heightDp, system)
                else -> strip(context, events, start, now, tz, widthDp, system)
            }
            views.setOnClickPendingIntent(R.id.widget_root, WidgetViews.openApp(context))
            manager.updateAppWidget(widgetId, views)
            return WidgetLogic.nextRefresh(events, now, tz)
        }

        private fun strip(
            context: Context,
            events: List<WidgetEvent>,
            start: Long,
            now: Long,
            tz: TimeZone,
            widthDp: Int,
            system: CalendarSystem,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_week_strip)
            views.setTextViewText(R.id.week_title, "Week ${WidgetLogic.displayedWeekNumber(now, tz, WidgetViews.startsOnSunday(context), WidgetViews.weekRulesLocale(tz))}")
            views.removeAllViews(R.id.strip_days)
            val today = WidgetLogic.dayKey(now, tz)
            // Seven columns in two cells only fit a one-letter weekday.
            val shortNames = widthDp < 250
            for (index in 0 until 7) {
                val dayStart = WidgetLogic.startOfDay(start, tz, index)
                val day = WidgetLogic.dayKey(dayStart, tz)
                val weekday = WidgetLogic.shortWeekday(dayStart, tz)
                val (colors, extra) = WidgetLogic.dots(
                    WidgetLogic.itemsOn(events, day, tz),
                    max = WidgetLogic.stripDotsCapacity(widthDp),
                )
                val dayViews = RemoteViews(context.packageName, R.layout.widget_week_strip_day).apply {
                    setTextViewText(R.id.strip_weekday, if (shortNames) weekday.take(1) else weekday)
                    setTextViewText(R.id.strip_date, WidgetLogic.dayNumberLabel(day, system))
                    if (day == today) {
                        setInt(R.id.strip_day_root, "setBackgroundResource", R.drawable.widget_today_background)
                    }
                    removeAllViews(R.id.strip_dots)
                    for (color in colors) {
                        addView(
                            R.id.strip_dots,
                            RemoteViews(context.packageName, R.layout.widget_dot_item).apply {
                                setInt(R.id.dot, "setColorFilter", color)
                            },
                        )
                    }
                    if (extra > 0) {
                        setTextViewText(R.id.strip_more, "+$extra")
                        setViewVisibility(R.id.strip_more, View.VISIBLE)
                    }
                }
                views.addView(R.id.strip_days, dayViews)
            }
            return views
        }

        private fun dotsRow(context: Context, items: List<WidgetEvent>, max: Int): RemoteViews {
            val (colors, extra) = WidgetLogic.dots(items, max)
            return RemoteViews(context.packageName, R.layout.widget_dots_row).apply {
                removeAllViews(R.id.dots_container)
                for (color in colors) {
                    addView(
                        R.id.dots_container,
                        RemoteViews(context.packageName, R.layout.widget_dot_item).apply {
                            setInt(R.id.dot, "setColorFilter", color)
                        },
                    )
                }
                if (extra > 0) {
                    setTextViewText(R.id.dots_more, "+$extra")
                    setViewVisibility(R.id.dots_more, View.VISIBLE)
                }
            }
        }

        private fun grid(
            context: Context,
            events: List<WidgetEvent>,
            start: Long,
            now: Long,
            tz: TimeZone,
            widthDp: Int,
            heightDp: Int,
            system: CalendarSystem,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_week)
            // Narrow grids (2 cells wide) have no room for text: show color dots.
            val dotsOnly = widthDp < WidgetLogic.GRID_TEXT_MIN_WIDTH_DP
            views.setTextViewText(R.id.week_title, "Week ${WidgetLogic.displayedWeekNumber(now, tz, WidgetViews.startsOnSunday(context), WidgetViews.weekRulesLocale(tz))}")
            views.removeAllViews(R.id.week_left)
            views.removeAllViews(R.id.week_right)
            val today = WidgetLogic.dayKey(now, tz)
            // Title (~24dp incl. margin) and widget padding (24dp); day titles sit
            // left of their items.
            val columnDp = heightDp - 48
            for (index in 0 until 7) {
                val dayStart = WidgetLogic.startOfDay(start, tz, index)
                val day = WidgetLogic.dayKey(dayStart, tz)
                val daysInColumn = if (index < 3) 3 else 4
                val rows = WidgetLogic.rowsThatFit(columnDp / daysInColumn, reservedDp = 3)
                val items = WidgetLogic.itemsOn(events, day, tz)
                val dayLayout = if (dotsOnly) R.layout.widget_week_day_dots else R.layout.widget_week_day
                val dayViews = RemoteViews(context.packageName, dayLayout).apply {
                    setTextViewText(
                        R.id.day_title,
                        "${WidgetLogic.shortWeekday(dayStart, tz)} ${WidgetLogic.dayNumberLabel(day, system)}",
                    )
                    if (index == 0 || index == 3) {
                        setViewVisibility(R.id.day_divider, View.GONE)
                    }
                    if (day == today) {
                        setInt(R.id.week_day_root, "setBackgroundResource", R.drawable.widget_today_background)
                    }
                    removeAllViews(R.id.day_items)
                    if (dotsOnly) {
                        if (items.isNotEmpty()) {
                            addView(R.id.day_items, dotsRow(context, items, WidgetLogic.gridDotsCapacity(widthDp)))
                        }
                    } else for ((event, text) in WidgetLogic.dayRows(items, rows, tz)) {
                        addView(
                            R.id.day_items,
                            if (event == null) {
                                WidgetViews.emptyRow(context, text)
                            } else {
                                WidgetViews.row(context, event, text)
                            },
                        )
                    }
                }
                views.addView(if (index < 3) R.id.week_left else R.id.week_right, dayViews)
            }
            return views
        }
    }
}
