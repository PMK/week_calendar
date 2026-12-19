package com.pmk.week_calendar.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.ListView
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.Spinner
import android.widget.Switch
import android.widget.TextView
import com.pmk.week_calendar.R
import java.util.TimeZone

/**
 * Per-widget settings: calendars, plus "Show week number" (Up next), the mode (Calendar)
 * or "Show item count as number" (Current date), and the calendar type for every
 * widget that shows dates.
 */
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
        val providerName = manager.getAppWidgetInfo(widgetId)?.provider?.className
        val isWeekWidget = providerName == WeekWidgetProvider::class.java.name
        val isCalendarWidget = providerName == CalendarModesWidgetProvider::class.java.name
        val isDateWidget = providerName == CurrentDateWidgetProvider::class.java.name
        val isUpNext = !isWeekWidget && !isCalendarWidget && !isDateWidget
        title = when {
            isDateWidget -> "Current date widget"
            isWeekWidget -> "Week view widget"
            isCalendarWidget -> "Calendar widget"
            else -> "Up next widget"
        }

        setContentView(R.layout.widget_config)
        val weekNumberSwitch = findViewById<Switch>(R.id.config_show_week_number)
        if (isWeekWidget || isCalendarWidget || isDateWidget) {
            weekNumberSwitch.visibility = View.GONE
        }
        val countSwitch = findViewById<Switch>(R.id.config_count_as_number)
        if (isDateWidget) {
            countSwitch.visibility = View.VISIBLE
        }
        countSwitch.isChecked = WidgetPrefs.countAsNumber(this, widgetId)
        // Calendar type: "Same as app" (null) or a fixed type. Up next shows no dates.
        val systemChoices = listOf<CalendarSystem?>(null) + CalendarSystem.entries
        val systemSpinner = findViewById<Spinner>(R.id.config_calendar_system)
        if (!isUpNext) {
            findViewById<View>(R.id.config_calendar_system_row).visibility = View.VISIBLE
            systemSpinner.adapter = ArrayAdapter(
                this,
                android.R.layout.simple_spinner_dropdown_item,
                systemChoices.map { it?.label ?: "Same as app" },
            )
            systemSpinner.setSelection(systemChoices.indexOf(WidgetPrefs.calendarSystemOverride(this, widgetId)))
        }
        weekNumberSwitch.isChecked = WidgetPrefs.showWeekNumber(this, widgetId)
        val modes = findViewById<RadioGroup>(R.id.config_modes)
        if (isCalendarWidget) {
            modes.visibility = View.VISIBLE
            val current = WidgetPrefs.mode(this, widgetId)
            CalendarMode.entries.forEachIndexed { index, mode ->
                modes.addView(
                    RadioButton(this).apply {
                        id = View.generateViewId()
                        tag = mode
                        text = mode.label
                        minHeight = (48 * resources.displayMetrics.density).toInt()
                    },
                )
                if (mode == current) {
                    modes.check(modes.getChildAt(index).id)
                }
            }
        }
        val list = findViewById<ListView>(R.id.config_calendars)
        val empty = findViewById<TextView>(R.id.config_calendars_empty)

        val calendars = WidgetData.calendars(this)
        val saved = WidgetPrefs.calendarIds(this, widgetId)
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
            val mode = modes.findViewById<RadioButton>(modes.checkedRadioButtonId)?.tag as? CalendarMode
                ?: CalendarMode.MONTH
            val systemOverride = if (isUpNext) null else systemChoices[systemSpinner.selectedItemPosition.coerceAtLeast(0)]
            WidgetPrefs.save(this, widgetId, ids, weekNumberSwitch.isChecked, mode, countSwitch.isChecked, systemOverride)

            val now = System.currentTimeMillis()
            val tz = TimeZone.getDefault()
            when {
                isWeekWidget -> WeekWidgetProvider.renderWidget(this, manager, widgetId, now, tz)
                isDateWidget -> CurrentDateWidgetProvider.renderWidget(this, manager, widgetId, now, tz)
                isCalendarWidget -> CalendarModesWidgetProvider.renderWidget(this, manager, widgetId, now, tz)
                else -> UpNextWidgetProvider.renderWidget(this, manager, widgetId, now, tz)
            }
            setResult(
                RESULT_OK,
                Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId),
            )
            finish()
        }
    }
}
