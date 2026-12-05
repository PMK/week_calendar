package com.pmk.week_calendar.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.ListView
import android.widget.Switch
import android.widget.TextView
import com.pmk.week_calendar.R
import java.util.TimeZone

/** Per-widget settings: calendars to show and, for Up next, "Show tomorrow in widget". */
class UpNextConfigActivity : Activity() {
    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Backing out of first-time setup must not leave a half-configured widget.
        setResult(RESULT_CANCELED)
        widgetId = intent?.extras?.getInt(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        val manager = AppWidgetManager.getInstance(this)
        val isWeekWidget = manager.getAppWidgetInfo(widgetId)?.provider?.className ==
            WeekWidgetProvider::class.java.name
        title = if (isWeekWidget) "Week view widget" else "Up next widget"

        setContentView(R.layout.widget_config)
        val tomorrowSwitch = findViewById<Switch>(R.id.config_show_tomorrow)
        if (isWeekWidget) {
            tomorrowSwitch.visibility = View.GONE
        }
        val list = findViewById<ListView>(R.id.config_calendars)
        val empty = findViewById<TextView>(R.id.config_calendars_empty)

        val calendars = WidgetData.calendars(this)
        val saved = WidgetPrefs.calendarIds(this, widgetId)
        tomorrowSwitch.isChecked = WidgetPrefs.showTomorrow(this, widgetId)
        list.adapter = ArrayAdapter(
            this,
            android.R.layout.simple_list_item_multiple_choice,
            calendars.map { it.second },
        )
        calendars.forEachIndexed { index, (id, _) ->
            // Nothing saved yet means "all calendars".
            list.setItemChecked(index, saved.isEmpty() || id in saved)
        }
        if (calendars.isEmpty()) {
            empty.visibility = View.VISIBLE
            list.visibility = View.GONE
        }

        findViewById<Button>(R.id.config_save).setOnClickListener {
            val checked = calendars.filterIndexed { index, _ -> list.isItemChecked(index) }
                .map { it.first }
                .toSet()
            // All checked is stored as "all" so new calendars show up too.
            val ids = if (checked.size == calendars.size) emptySet() else checked
            WidgetPrefs.save(this, widgetId, ids, tomorrowSwitch.isChecked)

            val now = System.currentTimeMillis()
            if (isWeekWidget) {
                WeekWidgetProvider.renderWidget(this, manager, widgetId, now, TimeZone.getDefault())
            } else {
                UpNextWidgetProvider.renderWidget(this, manager, widgetId, now, TimeZone.getDefault())
            }
            setResult(
                RESULT_OK,
                Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId),
            )
            finish()
        }
    }
}
