package com.pmk.week_calendar

import android.Manifest
import android.accounts.Account
import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import com.pmk.week_calendar.widget.WidgetRefresh
import com.pmk.week_calendar.widget.WidgetViews
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.CalendarContract
import android.provider.ContactsContract
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.concurrent.thread

// Matches YYYY-MM-DD, YYYYMMDD, --MM-DD and dates with a time suffix.
private val birthdayDateRegex = Regex("""^(?:(\d{4})|--)-?(\d{2})-?(\d{2})""")
private val syncedContactsAccountKeywords = listOf(
    "google",
    "samsung",
    "outlook",
    "microsoft",
    "office",
    "exchange",
    "davdroid",
    "davx5",
    "bitfire",
)

class MainActivity : FlutterActivity() {
    private val channelName = "week_calendar/calendar"
    private val calendarPermissionRequestCode = 4021
    private var pendingPermissionResult: MethodChannel.Result? = null
    private val contactsPermissionRequestCode = 4022
    private var pendingBirthdaysResult: MethodChannel.Result? = null
    private val tasksPermissionRequestCode = 4023
    private var pendingTasksResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        LauncherIconManager.configureSchedule(this)
    }

    override fun onResume() {
        super.onResume()
        LauncherIconManager.onActivityResumed()
    }

    override fun onStop() {
        LauncherIconManager.onActivityStopped(this)
        super.onStop()
    }

    override fun onPause() {
        super.onPause()
        // Settings like week start or calendar changes should reach widgets too.
        WidgetRefresh.updateAll(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isDavx5Installed" -> result.success(isDavx5Installed())
                "hasCalendarPermission" -> result.success(hasCalendarPermission())
                "requestCalendarPermission" -> requestCalendarPermission(result)
                "getCalendars" -> getCalendars(result)
                "getBirthdays" -> getBirthdays(result)
                "getTasks" -> getTasks(result)
                "setTaskCompleted" -> setTaskCompleted(call.arguments as? Map<*, *>, result)
                "requestCalendarSync" -> requestCalendarSync(
                    (call.argument<List<*>>("calendarIds"))?.mapNotNull { it?.toString() },
                    result,
                )
                "vibrate" -> {
                    vibrate((call.argument<Int>("milliseconds") ?: 1).toLong())
                    result.success(null)
                }
                "getAppSettings" -> result.success(getAppSettings())
                "getWeekRules" -> {
                    // Week rules of the device region; Dart weekday: Monday = 1 ... Sunday = 7.
                    val calendar = java.util.Calendar.getInstance(WidgetViews.weekRulesLocale())
                    result.success(
                        mapOf(
                            "firstWeekday" to (calendar.firstDayOfWeek + 5) % 7 + 1,
                            "minimalDays" to calendar.minimalDaysInFirstWeek,
                        ),
                    )
                }
                "saveAppSettings" -> {
                    saveAppSettings(call.arguments as? Map<*, *>, result)
                }
                "setLauncherIcon" -> {
                    setLauncherIcon(call.arguments as? Map<*, *>, result)
                }
                "getCalendarEvents" -> {
                    val startMillis = call.argument<Long>("startMillis")
                    val endMillis = call.argument<Long>("endMillis")

                    if (startMillis == null || endMillis == null) {
                        result.error(
                            "INVALID_ARGUMENT",
                            "startMillis and endMillis are required.",
                            null,
                        )
                        return@setMethodCallHandler
                    }

                    getCalendarEvents(startMillis, endMillis, result)
                }
                "createCalendarEvent" -> {
                    createCalendarEvent(call.arguments as? Map<*, *>, result)
                }
                "updateCalendarEvent" -> {
                    updateCalendarEvent(call.arguments as? Map<*, *>, result)
                }
                "deleteCalendarEvent" -> {
                    deleteCalendarEvent(call.arguments as? Map<*, *>, result)
                }
                "getIcsSubscriptions" -> runIcs(result) { IcsSubscriptions.list(this) }
                "subscribeIcs" -> runIcs(result) {
                    IcsSubscriptions.subscribe(
                        this,
                        call.argument<String>("url").orEmpty(),
                        (call.argument<Number>("color") ?: 0xFF2563EB).toInt(),
                    )
                }
                "unsubscribeIcs" -> runIcs(result) {
                    IcsSubscriptions.unsubscribe(this, call.argument<String>("id")!!.toLong())
                }
                "setIcsColor" -> runIcs(result) {
                    IcsSubscriptions.setColor(
                        this,
                        call.argument<String>("id")!!.toLong(),
                        call.argument<Number>("color")!!.toInt(),
                    )
                }
                "refreshIcsSubscriptions" -> runIcs(result) {
                    IcsSubscriptions.refreshAll(this, call.argument<Boolean>("force") == true)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun getAppSettings(): Map<String, Any?> {
        val preferences = getSharedPreferences(
            LauncherIconManager.settingsName,
            MODE_PRIVATE,
        )
        val hasEnabledCalendarIds = preferences.contains("enabledCalendarIds")

        return mapOf(
            "weekStartDay" to preferences.getString("weekStartDay", null),
            "themePreference" to preferences.getString("themePreference", null),
            "showEndTimeDisplay" to preferences.getBoolean("showEndTimeDisplay", false),
            "textSize" to preferences.getString("textSize", null),
            "weekLayout" to preferences.getString("weekLayout", null),
            "margins" to preferences.getString("margins", null),
            "calendarSystem" to preferences.getString("calendarSystem", null),
            "fixed13Variant" to preferences.getString("fixed13Variant", null),
            "twoLineEventNames" to preferences.getBoolean("twoLineEventNames", false),
            "showNoteIcon" to preferences.getBoolean("showNoteIcon", false),
            "showWeekNumberInIcon" to preferences.getBoolean("showWeekNumberInIcon", false),
            "showBirthdays" to preferences.getBoolean("showBirthdays", false),
            "showTasks" to preferences.getBoolean("showTasks", false),
            "defaultAlertOption" to preferences.getString("defaultAlertOption", null),
            "hasEnabledCalendarIds" to hasEnabledCalendarIds,
            "enabledCalendarIds" to preferences.getStringSet("enabledCalendarIds", emptySet())!!.toList(),
            "categoryOrder" to readCategoryOrder(preferences),
        )
    }

    /** The calendar picker order is stored as a JSON array: string sets are unordered. */
    private fun readCategoryOrder(preferences: android.content.SharedPreferences): List<String> {
        val json = preferences.getString("categoryOrder", null) ?: return emptyList()
        return try {
            val array = org.json.JSONArray(json)
            (0 until array.length()).map { array.getString(it) }
        } catch (_: org.json.JSONException) {
            emptyList()
        }
    }

    private fun saveAppSettings(arguments: Map<*, *>?, result: MethodChannel.Result) {
        if (arguments == null) {
            result.error("INVALID_ARGUMENT", "Settings payload is required.", null)
            return
        }

        val enabledCalendarIds = (arguments["enabledCalendarIds"] as? List<*>)
            ?.mapNotNull { it?.toString() }
            ?.toSet()
            ?: emptySet()

        val categoryOrder = (arguments["categoryOrder"] as? List<*>)
            ?.mapNotNull { it?.toString() }
            ?: emptyList()

        getSharedPreferences(LauncherIconManager.settingsName, MODE_PRIVATE)
            .edit()
            .putString("weekStartDay", arguments["weekStartDay"]?.toString())
            .putString("themePreference", arguments["themePreference"]?.toString())
            .putBoolean("showEndTimeDisplay", arguments["showEndTimeDisplay"] == true)
            .putString("textSize", arguments["textSize"]?.toString())
            .putString("weekLayout", arguments["weekLayout"]?.toString())
            .putString("margins", arguments["margins"]?.toString())
            .putString("calendarSystem", arguments["calendarSystem"]?.toString())
            .putString("fixed13Variant", arguments["fixed13Variant"]?.toString())
            .putBoolean("twoLineEventNames", arguments["twoLineEventNames"] == true)
            .putBoolean("showNoteIcon", arguments["showNoteIcon"] == true)
            .putBoolean("showWeekNumberInIcon", arguments["showWeekNumberInIcon"] == true)
            .putBoolean("showBirthdays", arguments["showBirthdays"] == true)
            .putBoolean("showTasks", arguments["showTasks"] == true)
            .putString("defaultAlertOption", arguments["defaultAlertOption"]?.toString())
            .putStringSet("enabledCalendarIds", enabledCalendarIds)
            .putString("categoryOrder", org.json.JSONArray(categoryOrder).toString())
            .apply()

        LauncherIconManager.configureSchedule(this)
        // Widgets that follow the app's calendar type or week start relabel now.
        WidgetRefresh.updateAll(this)
        result.success(true)
    }

    private fun setLauncherIcon(arguments: Map<*, *>?, result: MethodChannel.Result) {
        val iconName = arguments?.get("iconName")?.toString()?.takeIf { it.isNotBlank() }
        if (iconName != null && !Regex("""icon_([1-9]|[1-4][0-9]|5[0-3])""").matches(iconName)) {
            result.error("INVALID_ARGUMENT", "Unsupported launcher icon: $iconName.", null)
            return
        }

        return try {
            // Kotlin is the source of truth so the alarm receiver and the app pick the same icon.
            LauncherIconManager.requestLauncherIcon(
                this,
                iconName?.let { LauncherIconManager.currentWeekIconName(this) },
            )
            result.success(true)
        } catch (error: IllegalArgumentException) {
            result.error("ICON_CHANGE_FAILED", error.message, null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        if (requestCode == contactsPermissionRequestCode) {
            val result = pendingBirthdaysResult ?: return
            pendingBirthdaysResult = null
            if (grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            ) {
                queryBirthdays(result)
            } else {
                result.error(
                    "PERMISSION_DENIED",
                    "Contacts permission is required to show birthdays.",
                    null,
                )
            }
            return
        }

        if (requestCode == tasksPermissionRequestCode) {
            val result = pendingTasksResult ?: return
            pendingTasksResult = null
            if (grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            ) {
                queryTasks(result)
            } else {
                result.error(
                    "PERMISSION_DENIED",
                    "Task permission is required to show tasks.",
                    null,
                )
            }
            return
        }

        if (requestCode != calendarPermissionRequestCode) {
            return
        }

        pendingPermissionResult?.success(
            grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED },
        )
        pendingPermissionResult = null
    }

    private fun isDavx5Installed(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    "at.bitfire.davdroid",
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo("at.bitfire.davdroid", 0)
            }
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    private fun hasCalendarPermission(): Boolean {
        return if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            true
        } else {
            checkSelfPermission(Manifest.permission.READ_CALENDAR) ==
                PackageManager.PERMISSION_GRANTED &&
                checkSelfPermission(Manifest.permission.WRITE_CALENDAR) ==
                PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestCalendarPermission(result: MethodChannel.Result) {
        if (hasCalendarPermission()) {
            result.success(true)
            return
        }

        if (pendingPermissionResult != null) {
            result.error("PERMISSION_PENDING", "A calendar permission request is already pending.", null)
            return
        }

        pendingPermissionResult = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            requestPermissions(
                arrayOf(
                    Manifest.permission.READ_CALENDAR,
                    Manifest.permission.WRITE_CALENDAR,
                ),
                calendarPermissionRequestCode,
            )
        } else {
            pendingPermissionResult = null
            result.success(true)
        }
    }

    /** Runs ICS subscription work off the UI thread; IcsException messages are shown to the user. */
    private fun runIcs(result: MethodChannel.Result, work: () -> Any?) {
        if (!hasCalendarPermission()) {
            result.error("PERMISSION_DENIED", "Calendar permission is required.", null)
            return
        }
        thread(name = "ics-subscriptions") {
            try {
                val value = work()
                runOnUiThread { result.success(if (value is Unit) null else value) }
            } catch (error: IcsException) {
                runOnUiThread { result.error("ICS_FAILED", error.message, null) }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("ICS_FAILED", error.message ?: "Subscription failed.", null)
                }
            }
        }
    }

    private fun getCalendars(result: MethodChannel.Result) {
        if (!hasCalendarPermission()) {
            result.error("PERMISSION_DENIED", "Calendar permission is required.", null)
            return
        }

        thread(name = "calendar-list-query") {
            val calendars = mutableListOf<Map<String, Any?>>()
            val projection = arrayOf(
                CalendarContract.Calendars._ID,
                CalendarContract.Calendars.ACCOUNT_NAME,
                CalendarContract.Calendars.ACCOUNT_TYPE,
                CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                CalendarContract.Calendars.CALENDAR_COLOR,
                CalendarContract.Calendars.VISIBLE,
                CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
            )

            try {
                contentResolver.query(
                    CalendarContract.Calendars.CONTENT_URI,
                    projection,
                    null,
                    null,
                    "${CalendarContract.Calendars.ACCOUNT_NAME} ASC, ${CalendarContract.Calendars.ACCOUNT_TYPE} ASC, ${CalendarContract.Calendars.CALENDAR_DISPLAY_NAME} ASC",
                )?.use { cursor ->
                    val idIndex = cursor.getColumnIndexOrThrow(CalendarContract.Calendars._ID)
                    val accountNameIndex = cursor.getColumnIndexOrThrow(
                        CalendarContract.Calendars.ACCOUNT_NAME,
                    )
                    val accountTypeIndex = cursor.getColumnIndexOrThrow(
                        CalendarContract.Calendars.ACCOUNT_TYPE,
                    )
                    val nameIndex = cursor.getColumnIndexOrThrow(
                        CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                    )
                    val colorIndex = cursor.getColumnIndexOrThrow(
                        CalendarContract.Calendars.CALENDAR_COLOR,
                    )
                    val visibleIndex = cursor.getColumnIndexOrThrow(CalendarContract.Calendars.VISIBLE)
                    val accessIndex = cursor.getColumnIndexOrThrow(
                        CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
                    )

                    while (cursor.moveToNext()) {
                        val accountType = cursor.getString(accountTypeIndex).orEmpty()
                        val accountName = cursor.getString(accountNameIndex).orEmpty()
                        val color = cursor.getInt(colorIndex).toLong() and 0xffffffffL

                        calendars.add(
                            mapOf(
                                "id" to cursor.getLong(idIndex).toString(),
                                "accountName" to accountName,
                                "accountType" to accountType,
                                "subscription" to IcsSubscriptions.isSubscription(
                                    accountName,
                                    accountType,
                                ),
                                "name" to cursor.getString(nameIndex).orEmpty(),
                                "color" to color,
                                "enabled" to (cursor.getInt(visibleIndex) != 0),
                                "writable" to (
                                    cursor.getInt(accessIndex) >=
                                        CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR
                                ),
                            ),
                        )
                    }
                }

                runOnUiThread { result.success(calendars) }
            } catch (error: SecurityException) {
                runOnUiThread {
                    result.error("PERMISSION_DENIED", "Calendar permission is required.", null)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("CALENDAR_QUERY_FAILED", error.message, null)
                }
            }
        }
    }

    private fun getTasks(result: MethodChannel.Result) {
        val providers = TaskProviders.installed(this)
        if (providers.isEmpty()) {
            result.error(
                "NO_TASK_APP",
                "No task app found. Install Tasks.org (or OpenTasks) and sync your CalDAV tasks with DAVx5 to show tasks.",
                null,
            )
            return
        }

        val missing = providers
            .flatMap { listOf(it.readPermission, it.writePermission) }
            .filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || missing.isEmpty()) {
            queryTasks(result)
            return
        }

        if (pendingTasksResult != null) {
            result.error("PERMISSION_PENDING", "A task permission request is already pending.", null)
            return
        }

        pendingTasksResult = result
        requestPermissions(missing.toTypedArray(), tasksPermissionRequestCode)
    }

    private fun queryTasks(result: MethodChannel.Result) {
        thread(name = "task-query") {
            try {
                val tasks = TaskProviders.queryTasks(this, TaskProviders.installed(this))
                runOnUiThread { result.success(tasks) }
            } catch (error: SecurityException) {
                runOnUiThread {
                    result.error("PERMISSION_DENIED", "Task permission is required to show tasks.", null)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("TASKS_FAILED", "Tasks could not be loaded: ${error.message}", null)
                }
            }
        }
    }

    private fun setTaskCompleted(arguments: Map<*, *>?, result: MethodChannel.Result) {
        val authority = arguments?.get("authority")?.toString()
        val taskId = arguments?.get("id")?.toString()?.toLongOrNull()
        val completed = arguments?.get("completed") == true
        if (authority == null || taskId == null) {
            result.error("INVALID_ARGUMENT", "authority and id are required.", null)
            return
        }

        thread(name = "task-update") {
            try {
                TaskProviders.setCompleted(this, authority, taskId, completed)
                runOnUiThread { result.success(true) }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("TASK_UPDATE_FAILED", error.message, null)
                }
            }
        }
    }

    private fun getBirthdays(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
            checkSelfPermission(Manifest.permission.READ_CONTACTS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            queryBirthdays(result)
            return
        }

        if (pendingBirthdaysResult != null) {
            result.error("PERMISSION_PENDING", "A contacts permission request is already pending.", null)
            return
        }

        pendingBirthdaysResult = result
        requestPermissions(
            arrayOf(Manifest.permission.READ_CONTACTS),
            contactsPermissionRequestCode,
        )
    }

    private fun queryBirthdays(result: MethodChannel.Result) {
        thread(name = "birthday-query") {
            try {
                if (!hasSyncedContactsAccount()) {
                    runOnUiThread {
                        result.error(
                            "NO_CARDDAV",
                            "No CardDAV contacts found. Set up contact sync via DAVx5, Google, Samsung or Outlook/Exchange to show birthdays.",
                            null,
                        )
                    }
                    return@thread
                }

                val birthdays = linkedMapOf<Long, Map<String, Any?>>()
                contentResolver.query(
                    ContactsContract.Data.CONTENT_URI,
                    arrayOf(
                        ContactsContract.Data.CONTACT_ID,
                        ContactsContract.Data.DISPLAY_NAME_PRIMARY,
                        ContactsContract.CommonDataKinds.Event.START_DATE,
                    ),
                    "${ContactsContract.Data.MIMETYPE} = ? AND ${ContactsContract.CommonDataKinds.Event.TYPE} = ?",
                    arrayOf(
                        ContactsContract.CommonDataKinds.Event.CONTENT_ITEM_TYPE,
                        ContactsContract.CommonDataKinds.Event.TYPE_BIRTHDAY.toString(),
                    ),
                    null,
                )?.use { cursor ->
                    while (cursor.moveToNext()) {
                        val contactId = cursor.getLong(0)
                        val name = cursor.getString(1)?.trim().orEmpty()
                        val date = birthdayDateRegex.find(cursor.getString(2).orEmpty())
                            ?: continue
                        if (name.isEmpty() || contactId in birthdays) {
                            continue
                        }
                        // Apple clients store 1604 for birthdays without a year.
                        val year = date.groupValues[1].toIntOrNull()?.takeIf { it >= 1800 }
                        birthdays[contactId] = mapOf(
                            "name" to name,
                            "year" to year,
                            "month" to date.groupValues[2].toInt(),
                            "day" to date.groupValues[3].toInt(),
                        )
                    }
                }

                runOnUiThread { result.success(birthdays.values.toList()) }
            } catch (error: SecurityException) {
                runOnUiThread {
                    result.error("PERMISSION_DENIED", "Contacts permission is required to show birthdays.", null)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("BIRTHDAY_QUERY_FAILED", error.message, null)
                }
            }
        }
    }

    private fun hasSyncedContactsAccount(): Boolean {
        contentResolver.query(
            ContactsContract.RawContacts.CONTENT_URI,
            arrayOf(ContactsContract.RawContacts.ACCOUNT_TYPE),
            "${ContactsContract.RawContacts.DELETED} = 0",
            null,
            null,
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val accountType = cursor.getString(0)?.lowercase() ?: continue
                if (syncedContactsAccountKeywords.any { it in accountType }) {
                    return true
                }
            }
        }
        return false
    }

    /**
     * Requests a sync and waits for it to settle. Without [calendarIds] every
     * non-local calendar account syncs. With [calendarIds] (calendars the user
     * just selected), each one is made VISIBLE = 1, because Instances queries
     * from apps skip hidden calendars, and SYNC_EVENTS = 1, because unsynced
     * calendars have no events on the device. Only accounts of calendars that
     * were not syncing get a sync request.
     */
    private fun requestCalendarSync(calendarIds: List<String>?, result: MethodChannel.Result) {
        if (!hasCalendarPermission()) {
            result.error("PERMISSION_DENIED", "Calendar permission is required.", null)
            return
        }

        thread(name = "calendar-sync-request") {
            try {
                val accounts = mutableSetOf<Account>()
                val updates = mutableMapOf<Long, ContentValues>()
                val ids = calendarIds?.mapNotNull { it.toLongOrNull() }
                contentResolver.query(
                    CalendarContract.Calendars.CONTENT_URI,
                    arrayOf(
                        CalendarContract.Calendars._ID,
                        CalendarContract.Calendars.ACCOUNT_NAME,
                        CalendarContract.Calendars.ACCOUNT_TYPE,
                        CalendarContract.Calendars.SYNC_EVENTS,
                        CalendarContract.Calendars.VISIBLE,
                    ),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    while (cursor.moveToNext()) {
                        val id = cursor.getLong(0)
                        val name = cursor.getString(1)
                        val type = cursor.getString(2)
                        val isSynced = cursor.getInt(3) != 0
                        val isVisible = cursor.getInt(4) != 0
                        if (ids != null) {
                            if (id !in ids) {
                                continue
                            }
                            val values = ContentValues()
                            if (!isVisible) {
                                values.put(CalendarContract.Calendars.VISIBLE, 1)
                            }
                            if (!isSynced) {
                                values.put(CalendarContract.Calendars.SYNC_EVENTS, 1)
                            }
                            if (values.size() > 0) {
                                updates[id] = values
                            }
                            if (isSynced) {
                                continue
                            }
                        }
                        if (!name.isNullOrEmpty() &&
                            !type.isNullOrEmpty() &&
                            type != CalendarContract.ACCOUNT_TYPE_LOCAL
                        ) {
                            accounts.add(Account(name, type))
                        }
                    }
                }

                updates.forEach { (id, values) ->
                    contentResolver.update(
                        ContentUris.withAppendedId(CalendarContract.Calendars.CONTENT_URI, id),
                        values,
                        null,
                        null,
                    )
                }
                if (accounts.isEmpty()) {
                    runOnUiThread { result.success(null) }
                    return@thread
                }

                val extras = Bundle().apply {
                    putBoolean(ContentResolver.SYNC_EXTRAS_MANUAL, true)
                    putBoolean(ContentResolver.SYNC_EXTRAS_EXPEDITED, true)
                }
                accounts.forEach {
                    ContentResolver.requestSync(it, CalendarContract.AUTHORITY, extras)
                }

                // Wait for sync adapters to settle so the reload sees fresh data.
                // ponytail: polls sync state; a SyncStatusObserver could replace it.
                Thread.sleep(500)
                val deadline = System.currentTimeMillis() + 10_000
                while (System.currentTimeMillis() < deadline &&
                    accounts.any {
                        ContentResolver.isSyncActive(it, CalendarContract.AUTHORITY) ||
                            ContentResolver.isSyncPending(it, CalendarContract.AUTHORITY)
                    }
                ) {
                    Thread.sleep(250)
                }

                runOnUiThread { result.success(null) }
            } catch (error: SecurityException) {
                runOnUiThread {
                    result.error("PERMISSION_DENIED", error.message, null)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("CALENDAR_SYNC_FAILED", error.message, null)
                }
            }
        }
    }

    private fun vibrate(milliseconds: Long) {
        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Vibrator::class.java)
        }
        if (vibrator == null || !vibrator.hasVibrator()) {
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(
                VibrationEffect.createOneShot(milliseconds, VibrationEffect.DEFAULT_AMPLITUDE),
            )
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(milliseconds)
        }
    }

    private fun getCalendarEvents(
        startMillis: Long,
        endMillis: Long,
        result: MethodChannel.Result,
    ) {
        if (!hasCalendarPermission()) {
            result.error("PERMISSION_DENIED", "Calendar permission is required.", null)
            return
        }

        thread(name = "calendar-provider-query") {
            val events = mutableListOf<Map<String, Any?>>()
            val projection = arrayOf(
                CalendarContract.Instances.EVENT_ID,
                CalendarContract.Instances.CALENDAR_ID,
                CalendarContract.Instances.BEGIN,
                CalendarContract.Instances.END,
                CalendarContract.Events.TITLE,
                CalendarContract.Events.ALL_DAY,
                CalendarContract.Events.DISPLAY_COLOR,
                CalendarContract.Events.EVENT_LOCATION,
                CalendarContract.Events.DESCRIPTION,
                CalendarContract.Events.RRULE,
                CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            )

            try {
                CalendarContract.Instances.query(
                    contentResolver,
                    projection,
                    startMillis,
                    endMillis,
                )?.use { cursor ->
                    val eventIdIndex = cursor.getColumnIndexOrThrow(CalendarContract.Instances.EVENT_ID)
                    val calendarIdIndex = cursor.getColumnIndexOrThrow(CalendarContract.Instances.CALENDAR_ID)
                    val beginIndex = cursor.getColumnIndexOrThrow(CalendarContract.Instances.BEGIN)
                    val endIndex = cursor.getColumnIndexOrThrow(CalendarContract.Instances.END)
                    val titleIndex = cursor.getColumnIndexOrThrow(CalendarContract.Events.TITLE)
                    val allDayIndex = cursor.getColumnIndexOrThrow(CalendarContract.Events.ALL_DAY)
                    val colorIndex = cursor.getColumnIndexOrThrow(CalendarContract.Events.DISPLAY_COLOR)
                    val locationIndex = cursor.getColumnIndexOrThrow(CalendarContract.Events.EVENT_LOCATION)
                    val notesIndex = cursor.getColumnIndexOrThrow(CalendarContract.Events.DESCRIPTION)
                    val rruleIndex = cursor.getColumnIndexOrThrow(CalendarContract.Events.RRULE)
                    val calendarNameIndex = cursor.getColumnIndexOrThrow(
                        CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                    )

                    while (cursor.moveToNext()) {
                        val eventId = cursor.getLong(eventIdIndex)
                        val begin = cursor.getLong(beginIndex)
                        val end = cursor.getLong(endIndex)
                        val allDay = cursor.getInt(allDayIndex) == 1
                        val color = cursor.getInt(colorIndex).toLong() and 0xffffffffL
                        val reminders = getReminderMinutes(eventId)
                        val startCalendar = Calendar.getInstance(
                            if (allDay) TimeZone.getTimeZone("UTC") else TimeZone.getDefault(),
                        )
                        startCalendar.timeInMillis = begin
                        val endCalendar = Calendar.getInstance(
                            if (allDay) TimeZone.getTimeZone("UTC") else TimeZone.getDefault(),
                        )
                        endCalendar.timeInMillis = end

                        events.add(
                            mapOf(
                                "id" to eventId.toString(),
                                "calendarId" to cursor.getLong(calendarIdIndex).toString(),
                                "startMillis" to begin,
                                "endMillis" to end,
                                "startYear" to startCalendar.get(Calendar.YEAR),
                                "startMonth" to startCalendar.get(Calendar.MONTH) + 1,
                                "startDay" to startCalendar.get(Calendar.DAY_OF_MONTH),
                                "startHour" to startCalendar.get(Calendar.HOUR_OF_DAY),
                                "startMinute" to startCalendar.get(Calendar.MINUTE),
                                "endYear" to endCalendar.get(Calendar.YEAR),
                                "endMonth" to endCalendar.get(Calendar.MONTH) + 1,
                                "endDay" to endCalendar.get(Calendar.DAY_OF_MONTH),
                                "endHour" to endCalendar.get(Calendar.HOUR_OF_DAY),
                                "endMinute" to endCalendar.get(Calendar.MINUTE),
                                "title" to cursor.getString(titleIndex).orEmpty(),
                                "allDay" to allDay,
                                "color" to color,
                                "location" to cursor.getString(locationIndex).orEmpty(),
                                "notes" to cursor.getString(notesIndex).orEmpty(),
                                "rrule" to cursor.getString(rruleIndex).orEmpty(),
                                "alertMinutes" to reminders.getOrNull(0),
                                "secondAlertMinutes" to reminders.getOrNull(1),
                                "calendarName" to cursor.getString(calendarNameIndex).orEmpty(),
                            ),
                        )
                    }
                }

                runOnUiThread { result.success(events) }
            } catch (error: SecurityException) {
                runOnUiThread {
                    result.error("PERMISSION_DENIED", "Calendar permission is required.", null)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("CALENDAR_QUERY_FAILED", error.message, null)
                }
            }
        }
    }

    private fun createCalendarEvent(arguments: Map<*, *>?, result: MethodChannel.Result) {
        if (!hasCalendarPermission()) {
            result.error("PERMISSION_DENIED", "Calendar write permission is required.", null)
            return
        }

        if (arguments == null) {
            result.error("INVALID_ARGUMENT", "Event payload is required.", null)
            return
        }

        val calendarId = arguments["calendarId"]?.toString()?.toLongOrNull()
        val title = arguments["title"]?.toString()?.trim()
        val startMillis = longArgument(arguments["startMillis"])
        val endMillis = longArgument(arguments["endMillis"])

        if (calendarId == null || title.isNullOrEmpty() || startMillis == null || endMillis == null) {
            result.error(
                "INVALID_ARGUMENT",
                "calendarId, title, startMillis and endMillis are required.",
                null,
            )
            return
        }

        val allDay = arguments["allDay"] == true
        val location = arguments["location"]?.toString()?.trim().orEmpty()
        val notes = arguments["notes"]?.toString()?.trim().orEmpty()
        val rrule = arguments["rrule"]?.toString()?.trim()?.takeIf { it.isNotEmpty() }
        val alertMinutes = intArgument(arguments["alertMinutes"])
        val secondAlertMinutes = intArgument(arguments["secondAlertMinutes"])

        thread(name = "calendar-event-insert") {
            try {
                val startEnd = if (allDay) {
                    allDayUtcBounds(startMillis, endMillis)
                } else {
                    Pair(startMillis, endMillis)
                }
                val timezoneId = if (allDay) {
                    TimeZone.getTimeZone("UTC").id
                } else {
                    TimeZone.getDefault().id
                }
                val durationMillis = (startEnd.second - startEnd.first).coerceAtLeast(60_000L)
                val eventValues = ContentValues().apply {
                    put(CalendarContract.Events.CALENDAR_ID, calendarId)
                    put(CalendarContract.Events.TITLE, title)
                    put(CalendarContract.Events.DTSTART, startEnd.first)
                    put(CalendarContract.Events.EVENT_TIMEZONE, timezoneId)
                    put(CalendarContract.Events.EVENT_END_TIMEZONE, timezoneId)
                    put(CalendarContract.Events.ALL_DAY, if (allDay) 1 else 0)

                    if (location.isNotEmpty()) {
                        put(CalendarContract.Events.EVENT_LOCATION, location)
                    }
                    if (notes.isNotEmpty()) {
                        put(CalendarContract.Events.DESCRIPTION, notes)
                    }

                    if (rrule == null) {
                        put(CalendarContract.Events.DTEND, startEnd.second)
                    } else {
                        put(CalendarContract.Events.RRULE, rrule)
                        put(CalendarContract.Events.DURATION, durationForMillis(durationMillis, allDay))
                    }
                }

                val eventUri = contentResolver.insert(
                    CalendarContract.Events.CONTENT_URI,
                    eventValues,
                ) ?: throw IllegalStateException("Calendar provider did not return an event URI.")

                val eventId = ContentUris.parseId(eventUri)
                val reminders = listOfNotNull(alertMinutes, secondAlertMinutes).distinct()
                for (minutes in reminders) {
                    contentResolver.insert(
                        CalendarContract.Reminders.CONTENT_URI,
                        ContentValues().apply {
                            put(CalendarContract.Reminders.EVENT_ID, eventId)
                            put(CalendarContract.Reminders.MINUTES, minutes)
                            put(
                                CalendarContract.Reminders.METHOD,
                                CalendarContract.Reminders.METHOD_ALERT,
                            )
                        },
                    )
                }

                requestUploadSync(calendarId)
                runOnUiThread { result.success(eventId.toString()) }
            } catch (error: SecurityException) {
                runOnUiThread {
                    result.error("PERMISSION_DENIED", "Calendar write permission is required.", null)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("CALENDAR_INSERT_FAILED", error.message, null)
                }
            }
        }
    }

    private fun updateCalendarEvent(arguments: Map<*, *>?, result: MethodChannel.Result) {
        if (!hasCalendarPermission()) {
            result.error("PERMISSION_DENIED", "Calendar write permission is required.", null)
            return
        }

        if (arguments == null) {
            result.error("INVALID_ARGUMENT", "Event payload is required.", null)
            return
        }

        val eventId = arguments["eventId"]?.toString()?.toLongOrNull()
        val calendarId = arguments["calendarId"]?.toString()?.toLongOrNull()
        val title = arguments["title"]?.toString()?.trim()
        val startMillis = longArgument(arguments["startMillis"])
        val endMillis = longArgument(arguments["endMillis"])

        if (eventId == null || calendarId == null || title.isNullOrEmpty() || startMillis == null || endMillis == null) {
            result.error(
                "INVALID_ARGUMENT",
                "eventId, calendarId, title, startMillis and endMillis are required.",
                null,
            )
            return
        }

        val allDay = arguments["allDay"] == true
        val location = arguments["location"]?.toString()?.trim().orEmpty()
        val notes = arguments["notes"]?.toString()?.trim().orEmpty()
        val rrule = arguments["rrule"]?.toString()?.trim()?.takeIf { it.isNotEmpty() }
        val alertMinutes = intArgument(arguments["alertMinutes"])
        val secondAlertMinutes = intArgument(arguments["secondAlertMinutes"])

        thread(name = "calendar-event-update") {
            try {
                val eventUri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId)
                val startEnd = if (allDay) {
                    allDayUtcBounds(startMillis, endMillis)
                } else {
                    Pair(startMillis, endMillis)
                }
                val timezoneId = if (allDay) {
                    TimeZone.getTimeZone("UTC").id
                } else {
                    TimeZone.getDefault().id
                }
                val durationMillis = (startEnd.second - startEnd.first).coerceAtLeast(60_000L)
                val eventValues = ContentValues().apply {
                    put(CalendarContract.Events.CALENDAR_ID, calendarId)
                    put(CalendarContract.Events.TITLE, title)
                    put(CalendarContract.Events.DTSTART, startEnd.first)
                    put(CalendarContract.Events.EVENT_TIMEZONE, timezoneId)
                    put(CalendarContract.Events.EVENT_END_TIMEZONE, timezoneId)
                    put(CalendarContract.Events.ALL_DAY, if (allDay) 1 else 0)
                    put(CalendarContract.Events.EVENT_LOCATION, location)
                    put(CalendarContract.Events.DESCRIPTION, notes)

                    if (rrule == null) {
                        put(CalendarContract.Events.DTEND, startEnd.second)
                        putNull(CalendarContract.Events.RRULE)
                        putNull(CalendarContract.Events.DURATION)
                    } else {
                        putNull(CalendarContract.Events.DTEND)
                        put(CalendarContract.Events.RRULE, rrule)
                        put(CalendarContract.Events.DURATION, durationForMillis(durationMillis, allDay))
                    }
                }

                val updated = contentResolver.update(eventUri, eventValues, null, null)
                if (updated <= 0) {
                    throw IllegalStateException("Calendar provider did not update the event.")
                }

                contentResolver.delete(
                    CalendarContract.Reminders.CONTENT_URI,
                    "${CalendarContract.Reminders.EVENT_ID} = ?",
                    arrayOf(eventId.toString()),
                )

                val reminders = listOfNotNull(alertMinutes, secondAlertMinutes).distinct()
                for (minutes in reminders) {
                    contentResolver.insert(
                        CalendarContract.Reminders.CONTENT_URI,
                        ContentValues().apply {
                            put(CalendarContract.Reminders.EVENT_ID, eventId)
                            put(CalendarContract.Reminders.MINUTES, minutes)
                            put(
                                CalendarContract.Reminders.METHOD,
                                CalendarContract.Reminders.METHOD_ALERT,
                            )
                        },
                    )
                }

                requestUploadSync(calendarId)
                runOnUiThread { result.success(true) }
            } catch (error: SecurityException) {
                runOnUiThread {
                    result.error("PERMISSION_DENIED", "Calendar write permission is required.", null)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("CALENDAR_UPDATE_FAILED", error.message, null)
                }
            }
        }
    }

    private fun deleteCalendarEvent(arguments: Map<*, *>?, result: MethodChannel.Result) {
        if (!hasCalendarPermission()) {
            result.error("PERMISSION_DENIED", "Calendar write permission is required.", null)
            return
        }

        if (arguments == null) {
            result.error("INVALID_ARGUMENT", "Event payload is required.", null)
            return
        }

        val eventId = arguments["eventId"]?.toString()?.toLongOrNull()
        val calendarId = arguments["calendarId"]?.toString()?.toLongOrNull()
        val startMillis = longArgument(arguments["startMillis"])
        val endMillis = longArgument(arguments["endMillis"])
        val allDay = arguments["allDay"] == true
        val deleteScope = arguments["deleteScope"]?.toString().orEmpty()

        if (eventId == null) {
            result.error("INVALID_ARGUMENT", "eventId is required.", null)
            return
        }

        thread(name = "calendar-event-delete") {
            try {
                val eventUri = ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId)
                val eventInfo = getEventDeleteInfo(eventId)

                when (deleteScope) {
                    "thisOnly" -> {
                        if (calendarId == null || startMillis == null || endMillis == null || eventInfo?.rrule.isNullOrEmpty()) {
                            deleteEventUri(eventUri)
                        } else {
                            insertCanceledException(
                                calendarId = calendarId,
                                eventId = eventId,
                                startMillis = startMillis,
                                endMillis = endMillis,
                                allDay = allDay,
                                timezoneId = eventInfo?.timezoneId ?: TimeZone.getDefault().id,
                            )
                        }
                    }
                    "future" -> {
                        if (eventInfo?.rrule.isNullOrEmpty() || startMillis == null) {
                            deleteEventUri(eventUri)
                        } else if (startMillis <= eventInfo!!.startMillis) {
                            deleteEventUri(eventUri)
                        } else {
                            val updatedRrule = rruleEndingBefore(eventInfo.rrule, startMillis, allDay)
                            val updated = contentResolver.update(
                                eventUri,
                                ContentValues().apply {
                                    put(CalendarContract.Events.RRULE, updatedRrule)
                                },
                                null,
                                null,
                            )
                            if (updated <= 0) {
                                throw IllegalStateException("Calendar provider did not update the event.")
                            }
                        }
                    }
                    else -> deleteEventUri(eventUri)
                }

                if (calendarId != null) {
                    requestUploadSync(calendarId)
                }
                runOnUiThread { result.success(true) }
            } catch (error: SecurityException) {
                runOnUiThread {
                    result.error("PERMISSION_DENIED", "Calendar write permission is required.", null)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("CALENDAR_DELETE_FAILED", error.message, null)
                }
            }
        }
    }

    // Writes without CALLER_IS_SYNCADAPTER mark the event dirty; this asks the
    // account's sync adapter (DAVx5, Google, ...) to upload it to the server now.
    private fun requestUploadSync(calendarId: Long) {
        WidgetRefresh.updateAll(this)
        try {
            contentResolver.query(
                ContentUris.withAppendedId(CalendarContract.Calendars.CONTENT_URI, calendarId),
                arrayOf(
                    CalendarContract.Calendars.ACCOUNT_NAME,
                    CalendarContract.Calendars.ACCOUNT_TYPE,
                ),
                null,
                null,
                null,
            )?.use { cursor ->
                if (!cursor.moveToFirst()) return
                val name = cursor.getString(0)
                val type = cursor.getString(1)
                if (name.isNullOrEmpty() || type.isNullOrEmpty() ||
                    type == CalendarContract.ACCOUNT_TYPE_LOCAL
                ) {
                    return
                }
                ContentResolver.requestSync(
                    Account(name, type),
                    CalendarContract.AUTHORITY,
                    Bundle().apply {
                        putBoolean(ContentResolver.SYNC_EXTRAS_UPLOAD, true)
                        putBoolean(ContentResolver.SYNC_EXTRAS_EXPEDITED, true)
                    },
                )
            }
        } catch (_: Exception) {
            // ponytail: best effort; the sync adapter still uploads dirty rows on its next run.
        }
    }

    private data class EventDeleteInfo(
        val startMillis: Long,
        val timezoneId: String,
        val rrule: String?,
    )

    private fun getEventDeleteInfo(eventId: Long): EventDeleteInfo? {
        contentResolver.query(
            ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId),
            arrayOf(
                CalendarContract.Events.DTSTART,
                CalendarContract.Events.EVENT_TIMEZONE,
                CalendarContract.Events.RRULE,
            ),
            null,
            null,
            null,
        )?.use { cursor ->
            if (!cursor.moveToFirst()) {
                return null
            }

            val startIndex = cursor.getColumnIndexOrThrow(CalendarContract.Events.DTSTART)
            val timezoneIndex = cursor.getColumnIndexOrThrow(CalendarContract.Events.EVENT_TIMEZONE)
            val rruleIndex = cursor.getColumnIndexOrThrow(CalendarContract.Events.RRULE)

            return EventDeleteInfo(
                startMillis = cursor.getLong(startIndex),
                timezoneId = cursor.getString(timezoneIndex) ?: TimeZone.getDefault().id,
                rrule = cursor.getString(rruleIndex)?.trim()?.takeIf { it.isNotEmpty() },
            )
        }

        return null
    }

    private fun deleteEventUri(eventUri: android.net.Uri) {
        val deleted = contentResolver.delete(eventUri, null, null)
        if (deleted <= 0) {
            throw IllegalStateException("Calendar provider did not delete the event.")
        }
    }

    private fun insertCanceledException(
        calendarId: Long,
        eventId: Long,
        startMillis: Long,
        endMillis: Long,
        allDay: Boolean,
        timezoneId: String,
    ) {
        val timezone = if (allDay) TimeZone.getTimeZone("UTC").id else timezoneId
        val exceptionValues = ContentValues().apply {
            put(CalendarContract.Events.CALENDAR_ID, calendarId)
            put(CalendarContract.Events.ORIGINAL_ID, eventId)
            put(CalendarContract.Events.ORIGINAL_INSTANCE_TIME, startMillis)
            put(CalendarContract.Events.DTSTART, startMillis)
            put(CalendarContract.Events.DTEND, endMillis)
            put(CalendarContract.Events.EVENT_TIMEZONE, timezone)
            put(CalendarContract.Events.EVENT_END_TIMEZONE, timezone)
            put(CalendarContract.Events.ALL_DAY, if (allDay) 1 else 0)
            put(CalendarContract.Events.STATUS, CalendarContract.Events.STATUS_CANCELED)
            put(CalendarContract.Events.TITLE, "")
        }

        contentResolver.insert(
            CalendarContract.Events.CONTENT_EXCEPTION_URI,
            exceptionValues,
        ) ?: throw IllegalStateException("Calendar provider did not create the recurring-event exception.")
    }

    private fun rruleEndingBefore(rrule: String, startMillis: Long, allDay: Boolean): String {
        val boundaryMillis = if (allDay) {
            startMillis - 86_400_000L
        } else {
            startMillis - 1_000L
        }
        val until = if (allDay) {
            SimpleDateFormat("yyyyMMdd", Locale.US).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }.format(Date(boundaryMillis))
        } else {
            SimpleDateFormat("yyyyMMdd'T'HHmmss'Z'", Locale.US).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }.format(Date(boundaryMillis))
        }
        val filteredParts = rrule
            .split(";")
            .filterNot {
                val key = it.substringBefore("=").uppercase(Locale.US)
                key == "UNTIL" || key == "COUNT"
            }

        return (filteredParts + "UNTIL=$until").joinToString(";")
    }

    private fun getReminderMinutes(eventId: Long): List<Int> {
        val reminders = mutableListOf<Int>()
        contentResolver.query(
            CalendarContract.Reminders.CONTENT_URI,
            arrayOf(CalendarContract.Reminders.MINUTES),
            "${CalendarContract.Reminders.EVENT_ID} = ?",
            arrayOf(eventId.toString()),
            "${CalendarContract.Reminders.MINUTES} ASC",
        )?.use { cursor ->
            val minutesIndex = cursor.getColumnIndexOrThrow(CalendarContract.Reminders.MINUTES)
            while (cursor.moveToNext()) {
                reminders.add(cursor.getInt(minutesIndex))
            }
        }
        return reminders
    }

    private fun longArgument(value: Any?): Long? {
        return when (value) {
            is Long -> value
            is Int -> value.toLong()
            is Number -> value.toLong()
            else -> value?.toString()?.toLongOrNull()
        }
    }

    private fun intArgument(value: Any?): Int? {
        return when (value) {
            is Int -> value
            is Long -> value.toInt()
            is Number -> value.toInt()
            else -> value?.toString()?.toIntOrNull()
        }
    }

    private fun allDayUtcBounds(startMillis: Long, endMillis: Long): Pair<Long, Long> {
        val localStart = Calendar.getInstance()
        localStart.timeInMillis = startMillis
        val localEnd = Calendar.getInstance()
        localEnd.timeInMillis = endMillis

        val utcStart = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            clear()
            set(
                localStart.get(Calendar.YEAR),
                localStart.get(Calendar.MONTH),
                localStart.get(Calendar.DAY_OF_MONTH),
            )
        }
        val utcEnd = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            clear()
            set(
                localEnd.get(Calendar.YEAR),
                localEnd.get(Calendar.MONTH),
                localEnd.get(Calendar.DAY_OF_MONTH),
            )
            add(Calendar.DAY_OF_MONTH, 1)
        }

        if (!utcEnd.after(utcStart)) {
            utcEnd.timeInMillis = utcStart.timeInMillis
            utcEnd.add(Calendar.DAY_OF_MONTH, 1)
        }

        return Pair(utcStart.timeInMillis, utcEnd.timeInMillis)
    }

    private fun durationForMillis(durationMillis: Long, allDay: Boolean): String {
        return if (allDay) {
            val days = (durationMillis / 86_400_000L).coerceAtLeast(1)
            "P${days}D"
        } else {
            val seconds = (durationMillis / 1_000L).coerceAtLeast(60)
            "PT${seconds}S"
        }
    }
}
