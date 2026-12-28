package com.pmk.week_calendar.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.view.Gravity
import android.view.View
import android.widget.RemoteViews
import com.pmk.week_calendar.R
import java.util.Locale
import java.util.TimeZone

/**
 * "Current date" widget, one row high, 1x1 or 2x1:
 * - 1x1: `SAT · W51`, the day number and today's items.
 * - 2x1: weekday, day, month and today's items on the left, then an accent
 *   bar (like Up next's color bar) and the week number on the right.
 * Items show as calendar color dots (`+N` when they do not fit) or, with the
 * per-widget "Show item count as number" setting, as `3 items`.
 * Weekday and month names follow the system language; the day and month follow
 * the widget's calendar type (its own, or the app's).
 */
class CurrentDateWidgetProvider : CalendarWidgetProvider() {
    override fun render(context: Context, manager: AppWidgetManager, widgetId: Int, now: Long, tz: TimeZone): Long =
        renderWidget(context, manager, widgetId, now, tz)

    companion object {
        fun renderWidget(context: Context, manager: AppWidgetManager, widgetId: Int, now: Long, tz: TimeZone): Long {
            val (widthDp, _) = WidgetViews.sizeDp(manager, widgetId)
            val views = if (WidgetData.hasCalendarPermission(context)) {
                val events = WidgetData.events(
                    context,
                    WidgetLogic.startOfDay(now, tz),
                    WidgetLogic.startOfDay(now, tz, 1),
                    WidgetPrefs.calendarIds(context, widgetId),
                )
                currentDate(
                    context,
                    WidgetLogic.itemsOn(events, WidgetLogic.dayKey(now, tz), tz),
                    WidgetPrefs.countAsNumber(context, widgetId),
                    WidgetPrefs.calendarSystem(context, widgetId),
                    now,
                    tz,
                    widthDp,
                )
            } else {
                WidgetViews.permissionMessage(context)
            }
            views.setOnClickPendingIntent(R.id.widget_root, WidgetViews.openApp(context))
            manager.updateAppWidget(widgetId, views)
            // Today's items only change at midnight or when the app writes (WidgetRefresh.updateAll).
            return WidgetLogic.startOfDay(now, tz, 1)
        }

        private fun currentDate(
            context: Context,
            items: List<WidgetEvent>,
            countAsNumber: Boolean,
            system: CalendarSystem,
            now: Long,
            tz: TimeZone,
            widthDp: Int,
        ): RemoteViews {
            val locale = Locale.getDefault()
            val compact = widthDp < WidgetLogic.SMALL_MIN_WIDTH_DP
            val weekNumber = WidgetLogic.displayedWeekNumber(now, tz, WidgetViews.startsOnSunday(context), WidgetViews.weekRulesLocale(tz))
            val views = RemoteViews(context.packageName, R.layout.widget_current_date)
            val center = if (compact) Gravity.CENTER_HORIZONTAL else Gravity.START

            // Launchers merge partial updates into the old views, so always set every state.
            val today = WidgetLogic.dayKey(now, tz)
            views.setTextViewText(R.id.date_day, WidgetLogic.dayNumberLabel(today, system))
            views.setTextViewText(
                R.id.date_weekday,
                if (compact) {
                    "${WidgetLogic.weekdayName(now, tz, locale, short = true)} · W$weekNumber"
                } else {
                    WidgetLogic.weekdayName(now, tz, locale, short = false)
                },
            )
            views.setTextViewText(R.id.date_month, WidgetLogic.shortMonthLabel(now, tz, locale, system))
            views.setViewVisibility(R.id.date_month, if (compact) View.GONE else View.VISIBLE)
            views.setTextViewText(R.id.date_week_number, "$weekNumber")
            val weekVisibility = if (compact) View.GONE else View.VISIBLE
            views.setViewVisibility(R.id.date_week_divider, weekVisibility)
            views.setViewVisibility(R.id.date_week_block, weekVisibility)
            views.setInt(R.id.date_column, "setGravity", center)
            views.setInt(R.id.date_items, "setGravity", center or Gravity.CENTER_VERTICAL)

            views.removeAllViews(R.id.date_dots)
            if (countAsNumber || items.isEmpty()) {
                views.setTextViewText(R.id.date_count, WidgetLogic.itemCountLabel(items.size))
                views.setViewVisibility(R.id.date_count, View.VISIBLE)
                return views
            }
            val (colors, extra) = WidgetLogic.dots(items, WidgetLogic.dateDotsCapacity(widthDp))
            for (color in colors) {
                views.addView(
                    R.id.date_dots,
                    RemoteViews(context.packageName, R.layout.widget_dot_item).apply {
                        setInt(R.id.dot, "setColorFilter", color)
                    },
                )
            }
            views.setTextViewText(R.id.date_count, if (extra > 0) "+$extra" else "")
            views.setViewVisibility(R.id.date_count, if (extra > 0) View.VISIBLE else View.GONE)
            return views
        }
    }
}
