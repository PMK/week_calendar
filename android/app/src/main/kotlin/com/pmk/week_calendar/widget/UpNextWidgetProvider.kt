package com.pmk.week_calendar.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.RemoteViews
import com.pmk.week_calendar.R
import java.util.TimeZone

/**
 * "Up next" widget, always one row high (1x1, 2x1 and wider).
 * - 1x1: the ISO week number.
 * - 2x1: week number (hideable via "Show week number") left of the first
 *   item with its calendar color bar.
 * - Wider: the same plus a Tomorrow column, as many one-line rows as fit. With
 *   the week number shown, Tomorrow starts at 4 cells (3 cells stay week + item).
 */
class UpNextWidgetProvider : CalendarWidgetProvider() {
    override fun render(context: Context, manager: AppWidgetManager, widgetId: Int, now: Long, tz: TimeZone): Long =
        renderWidget(context, manager, widgetId, now, tz)

    companion object {
        fun renderWidget(context: Context, manager: AppWidgetManager, widgetId: Int, now: Long, tz: TimeZone): Long {
            val (widthDp, heightDp) = WidgetViews.sizeDp(manager, widgetId)
            val events = WidgetData.events(
                context,
                WidgetLogic.startOfDay(now, tz),
                WidgetLogic.startOfDay(now, tz, 8),
                WidgetPrefs.calendarIds(context, widgetId),
            )
            val views = if (WidgetData.hasCalendarPermission(context)) {
                upNext(
                    context,
                    widgetId,
                    WidgetLogic.upNextLayoutFor(widthDp, WidgetPrefs.showWeekNumber(context, widgetId)),
                    events,
                    now,
                    tz,
                    widthDp,
                    heightDp,
                )
            } else {
                WidgetViews.permissionMessage(context)
            }
            views.setOnClickPendingIntent(R.id.widget_root, WidgetViews.openApp(context))
            manager.updateAppWidget(widgetId, views)
            return WidgetLogic.nextRefresh(events, now, tz)
        }

        private fun upNext(
            context: Context,
            widgetId: Int,
            layout: UpNextLayout,
            events: List<WidgetEvent>,
            now: Long,
            tz: TimeZone,
            widthDp: Int,
            heightDp: Int,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_up_next)
            views.setTextViewText(R.id.week_number, "${WidgetLogic.displayedWeekNumber(now, tz, WidgetViews.startsOnSunday(context), WidgetViews.weekRulesLocale(tz))}")

            if (layout == UpNextLayout.TINY) {
                // One cell: always the week number alone, centered.
                views.setViewVisibility(R.id.week_block, View.VISIBLE)
                views.setViewVisibility(R.id.next_panel, View.GONE)
                views.setViewVisibility(R.id.side_panel, View.GONE)
                views.setInt(R.id.widget_root, "setGravity", Gravity.CENTER)
                return views
            }

            // 2x1 and wider: week number (unless hidden) left of the first item.
            val showWeekNumber = WidgetPrefs.showWeekNumber(context, widgetId)
            // Launchers merge partial updates into the old views, so always set both states.
            val weekVisibility = if (showWeekNumber) View.VISIBLE else View.GONE
            views.setViewVisibility(R.id.week_block, weekVisibility)
            views.setViewVisibility(R.id.week_spacer, weekVisibility)
            views.setViewVisibility(R.id.next_panel, View.VISIBLE)
            views.setInt(R.id.widget_root, "setGravity", Gravity.START or Gravity.TOP)
            if (showWeekNumber) {
                if (widthDp < WidgetLogic.WIDE_MIN_WIDTH_DP) {
                    // 2 cells (narrower on 5-column launchers): shrink so titles keep whole words.
                    views.setTextViewTextSize(R.id.week_number, TypedValue.COMPLEX_UNIT_SP, 28f)
                    views.setTextViewTextSize(R.id.next_title, TypedValue.COMPLEX_UNIT_SP, 14f)
                }
            }

            val next = WidgetLogic.upNext(events, now)
            if (next == null) {
                views.setTextViewText(R.id.next_label, if (showWeekNumber) "" else "UP NEXT")
                views.setTextViewText(R.id.next_title, "Nothing planned")
                views.setViewVisibility(R.id.next_color, View.GONE)
            } else {
                // With the week number heading the widget, the label is just the time.
                val whenLabel = WidgetLogic.whenLabel(next, now, tz)
                views.setTextViewText(R.id.next_label, if (showWeekNumber) whenLabel else "UP NEXT · $whenLabel")
                views.setTextViewText(R.id.next_title, next.title)
                views.setViewVisibility(R.id.next_color, View.VISIBLE)
                views.setInt(R.id.next_color, "setColorFilter", next.color)
            }

            if (layout != UpNextLayout.WIDE) {
                views.setViewVisibility(R.id.side_panel, View.GONE)
                return views
            }

            views.setViewVisibility(R.id.side_panel, View.VISIBLE)
            views.removeAllViews(R.id.side_items)
            views.setTextViewText(R.id.side_header, "Tomorrow")
            // Header row (~18dp) plus widget padding (24dp).
            val rows = WidgetLogic.rowsThatFit(heightDp, reservedDp = 42)
            val tomorrow = WidgetLogic.dayKey(WidgetLogic.startOfDay(now, tz, 1), tz)
            val items = WidgetLogic.itemsOn(events, tomorrow, tz)
            if (items.isEmpty()) {
                views.addView(R.id.side_items, WidgetViews.emptyRow(context, "Nothing planned"))
            }
            for (event in items.take(rows)) {
                views.addView(R.id.side_items, WidgetViews.row(context, event, WidgetLogic.rowText(event, tz)))
            }
            return views
        }
    }
}
