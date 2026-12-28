package com.pmk.week_calendar.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.view.View
import android.widget.RemoteViews
import com.pmk.week_calendar.R
import java.util.TimeZone

/**
 * "Calendar" widget with a per-widget mode: month grid, agenda list per day,
 * or today and tomorrow side by side.
 */
class CalendarModesWidgetProvider : CalendarWidgetProvider() {
    override fun render(context: Context, manager: AppWidgetManager, widgetId: Int, now: Long, tz: TimeZone): Long =
        renderWidget(context, manager, widgetId, now, tz)

    companion object {
        private const val MONTH_ROW_DP = 16

        fun renderWidget(context: Context, manager: AppWidgetManager, widgetId: Int, now: Long, tz: TimeZone): Long {
            val (widthDp, heightDp) = WidgetViews.sizeDp(manager, widgetId)
            val mode = WidgetPrefs.mode(context, widgetId)
            val calendarIds = WidgetPrefs.calendarIds(context, widgetId)
            val startsOnSunday = WidgetViews.startsOnSunday(context)
            val system = WidgetPrefs.calendarSystem(context, widgetId)
            val grid = WidgetLogic.monthGrid(now, tz, startsOnSunday, system)

            val from = if (mode == CalendarMode.MONTH) {
                startOfKey(grid.first().first(), tz)
            } else {
                WidgetLogic.startOfDay(now, tz)
            }
            val to = if (mode == CalendarMode.MONTH) {
                WidgetLogic.startOfDay(startOfKey(grid.last().last(), tz), tz, 1)
            } else {
                WidgetLogic.startOfDay(now, tz, 15)
            }
            val events = WidgetData.events(context, from, to, calendarIds)

            val views = when {
                !WidgetData.hasCalendarPermission(context) -> WidgetViews.permissionMessage(context)
                mode == CalendarMode.MONTH -> month(context, grid, events, now, tz, widthDp, heightDp, system)
                mode == CalendarMode.AGENDA -> agenda(context, events, now, tz, heightDp, system)
                else -> twoDays(context, events, now, tz, heightDp, system)
            }
            views.setOnClickPendingIntent(R.id.widget_root, WidgetViews.openApp(context))
            manager.updateAppWidget(widgetId, views)
            return WidgetLogic.nextRefresh(events, now, tz)
        }

        /** Local midnight of a `yyyymmdd` key. */
        private fun startOfKey(key: Int, tz: TimeZone): Long =
            java.util.Calendar.getInstance(tz).apply {
                clear()
                set(key / 10000, key / 100 % 100 - 1, key % 100)
            }.timeInMillis

        private fun month(
            context: Context,
            grid: List<List<Int>>,
            events: List<WidgetEvent>,
            now: Long,
            tz: TimeZone,
            widthDp: Int,
            heightDp: Int,
            system: CalendarSystem,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_month)
            views.setTextViewText(R.id.month_title, WidgetLogic.monthTitle(now, tz, system))
            views.removeAllViews(R.id.month_rows)
            val today = WidgetLogic.dayKey(now, tz)
            val currentMonth = WidgetLogic.monthKey(today, system)
            val secondary = context.getColor(R.color.widget_text_secondary)
            val showWeekNumbers = widthDp >= 180

            // Title (~22dp), weekday row and widget padding (~20dp).
            val fit = (heightDp - 22 - MONTH_ROW_DP - 20) / MONTH_ROW_DP
            val header = RemoteViews(context.packageName, R.layout.widget_month_row).apply {
                setViewVisibility(R.id.week_no, if (showWeekNumbers) View.INVISIBLE else View.GONE)
                removeAllViews(R.id.row_cells)
                for (key in grid.first()) {
                    addView(
                        R.id.row_cells,
                        RemoteViews(context.packageName, R.layout.widget_month_cell).apply {
                            setTextViewText(R.id.cell_day, WidgetLogic.shortWeekday(startOfKey(key, tz), tz).take(1))
                            setTextColor(R.id.cell_day, secondary)
                            setViewVisibility(R.id.cell_dot, View.GONE)
                        },
                    )
                }
            }
            views.addView(R.id.month_rows, header)

            for (week in WidgetLogic.visibleMonthRows(grid, today, fit)) {
                val rowViews = RemoteViews(context.packageName, R.layout.widget_month_row).apply {
                    if (showWeekNumbers) {
                        // Number by the mid-row day: correct even when rows start on another day than the locale week.
                        setTextViewText(R.id.week_no, "${WidgetLogic.weekNumber(startOfKey(week[3], tz), tz, WidgetViews.weekRulesLocale(tz))}")
                    } else {
                        setViewVisibility(R.id.week_no, View.GONE)
                    }
                    removeAllViews(R.id.row_cells)
                    for (key in week) {
                        val items = WidgetLogic.itemsOn(events, key, tz)
                        addView(
                            R.id.row_cells,
                            RemoteViews(context.packageName, R.layout.widget_month_cell).apply {
                                setTextViewText(R.id.cell_day, WidgetLogic.dayNumberLabel(key, system))
                                if (WidgetLogic.monthKey(key, system) != currentMonth) {
                                    setTextColor(R.id.cell_day, secondary)
                                }
                                if (key == today) {
                                    setInt(R.id.cell_root, "setBackgroundResource", R.drawable.widget_today_background)
                                }
                                if (items.isEmpty()) {
                                    setViewVisibility(R.id.cell_dot, View.INVISIBLE)
                                } else {
                                    setInt(R.id.cell_dot, "setColorFilter", items.first().color)
                                }
                            },
                        )
                    }
                }
                views.addView(R.id.month_rows, rowViews)
            }
            return views
        }

        private fun agenda(
            context: Context,
            events: List<WidgetEvent>,
            now: Long,
            tz: TimeZone,
            heightDp: Int,
            system: CalendarSystem,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_agenda)
            views.removeAllViews(R.id.agenda_items)
            val lines = WidgetLogic.agendaLines(
                events,
                now,
                tz,
                WidgetLogic.rowsThatFit(heightDp, reservedDp = 20),
                system = system,
            )
            if (lines.isEmpty()) {
                views.addView(R.id.agenda_items, WidgetViews.emptyRow(context, "Nothing planned"))
            }
            for (line in lines) {
                val event = line.event
                views.addView(
                    R.id.agenda_items,
                    if (event == null) {
                        RemoteViews(context.packageName, R.layout.widget_agenda_header).apply {
                            setTextViewText(R.id.agenda_header, line.text)
                        }
                    } else {
                        WidgetViews.row(context, event, line.text)
                    },
                )
            }
            return views
        }

        private fun twoDays(
            context: Context,
            events: List<WidgetEvent>,
            now: Long,
            tz: TimeZone,
            heightDp: Int,
            system: CalendarSystem,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_two_days)
            // Header (~18dp) and widget padding (~20dp).
            val rows = WidgetLogic.rowsThatFit(heightDp, reservedDp = 38)
            val panels = listOf(
                Triple(R.id.today_header, R.id.today_items, 0),
                Triple(R.id.tomorrow_header, R.id.tomorrow_items, 1),
            )
            for ((headerId, itemsId, offset) in panels) {
                val dayStart = WidgetLogic.startOfDay(now, tz, offset)
                views.setTextViewText(headerId, WidgetLogic.dayHeaderLabel(dayStart, now, tz, system))
                views.removeAllViews(itemsId)
                val items = WidgetLogic.itemsOn(events, WidgetLogic.dayKey(dayStart, tz), tz)
                    .filter { offset > 0 || it.end > now }
                if (items.isEmpty()) {
                    views.addView(itemsId, WidgetViews.emptyRow(context, "Nothing planned"))
                }
                for ((event, text) in WidgetLogic.dayRows(items, rows, tz)) {
                    views.addView(
                        itemsId,
                        if (event == null) WidgetViews.emptyRow(context, text) else WidgetViews.row(context, event, text),
                    )
                }
            }
            return views
        }
    }
}
