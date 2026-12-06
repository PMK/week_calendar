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
 * - 1x1: short time label and the title.
 * - 2x1: "UP NEXT · <when>" and the title.
 * - Wider: next item left; right either Tomorrow's items or later items
 *   (per-widget "Show tomorrow in widget" setting), as many one-line rows as fit.
 * - "Show week number": a big ISO week number left of the next item; at 1x1
 *   only the week number fits.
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
                upNext(context, widgetId, WidgetLogic.upNextLayoutFor(widthDp), events, now, tz, heightDp)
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
            heightDp: Int,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_up_next)
            val next = WidgetLogic.upNext(events, now)
            val tiny = layout == UpNextLayout.TINY
            val showWeekNumber = WidgetPrefs.showWeekNumber(context, widgetId)
            if (showWeekNumber) {
                views.setViewVisibility(R.id.week_block, View.VISIBLE)
                views.setTextViewText(R.id.week_number, "${WidgetLogic.isoWeek(now, tz)}")
                if (tiny) {
                    // One cell: the week number alone, centered.
                    views.setViewVisibility(R.id.next_panel, View.GONE)
                    views.setViewVisibility(R.id.side_panel, View.GONE)
                    views.setInt(R.id.widget_root, "setGravity", Gravity.CENTER)
                    return views
                }
                views.setViewVisibility(R.id.week_spacer, View.VISIBLE)
                if (layout == UpNextLayout.SMALL) {
                    // 2 cells (narrower on 5-column launchers): shrink so titles keep whole words.
                    views.setTextViewTextSize(R.id.week_number, TypedValue.COMPLEX_UNIT_SP, 28f)
                    views.setTextViewTextSize(R.id.next_title, TypedValue.COMPLEX_UNIT_SP, 14f)
                }
            }
            if (tiny) {
                // One cell: no color bar and tighter padding so short words fit.
                val padding = (8 * context.resources.displayMetrics.density).toInt()
                views.setViewPadding(R.id.widget_root, padding, padding, padding, padding)
                views.setTextViewTextSize(R.id.next_title, TypedValue.COMPLEX_UNIT_SP, 13f)
                views.setInt(R.id.next_title, "setMaxLines", 3)
            }
            if (next == null) {
                views.setTextViewText(R.id.next_label, if (tiny) "NEXT" else "UP NEXT")
                views.setTextViewText(R.id.next_title, "Nothing planned")
                views.setViewVisibility(R.id.next_color, View.GONE)
            } else {
                views.setTextViewText(
                    R.id.next_label,
                    when {
                        tiny -> WidgetLogic.shortWhenLabel(next, now, tz)
                        // The week number already heads the widget.
                        showWeekNumber -> WidgetLogic.whenLabel(next, now, tz)
                        else -> "UP NEXT · ${WidgetLogic.whenLabel(next, now, tz)}"
                    },
                )
                views.setTextViewText(R.id.next_title, next.title)
                views.setViewVisibility(R.id.next_color, if (tiny) View.GONE else View.VISIBLE)
                views.setInt(R.id.next_color, "setColorFilter", next.color)
            }

            if (layout != UpNextLayout.WIDE) {
                views.setViewVisibility(R.id.side_panel, View.GONE)
                return views
            }

            views.setViewVisibility(R.id.side_panel, View.VISIBLE)
            views.removeAllViews(R.id.side_items)
            // Header row (~18dp) plus widget padding (24dp).
            val rows = WidgetLogic.rowsThatFit(heightDp, reservedDp = 42)
            if (WidgetPrefs.showTomorrow(context, widgetId)) {
                views.setTextViewText(R.id.side_header, "Tomorrow")
                val tomorrow = WidgetLogic.dayKey(WidgetLogic.startOfDay(now, tz, 1), tz)
                val items = WidgetLogic.itemsOn(events, tomorrow, tz)
                if (items.isEmpty()) {
                    views.addView(R.id.side_items, WidgetViews.emptyRow(context, "Nothing planned"))
                }
                for (event in items.take(rows)) {
                    views.addView(R.id.side_items, WidgetViews.row(context, event, WidgetLogic.rowText(event, tz)))
                }
            } else {
                views.setTextViewText(R.id.side_header, "Later")
                val items = WidgetLogic.upcomingAfter(events, next, now, rows)
                if (items.isEmpty()) {
                    views.addView(R.id.side_items, WidgetViews.emptyRow(context, "Nothing else planned"))
                }
                for (event in items) {
                    views.addView(
                        R.id.side_items,
                        WidgetViews.row(context, event, WidgetLogic.rowText(event, tz, withDay = true, now = now)),
                    )
                }
            }
            return views
        }
    }
}
