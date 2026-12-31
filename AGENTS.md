# Agent Guide

## Project Context

- Project: `week_calendar`
- Stack: Flutter, Dart, Material 3, Android Kotlin platform channel.
- Main app entry: `lib/main.dart`
- Android bridge: `android/app/src/main/kotlin/com/pmk/week_calendar/MainActivity.kt`
- Android manifest: `android/app/src/main/AndroidManifest.xml`
- Android launcher label is `Week Calendar`.
- Main test file: `test/widget_test.dart`
- The app is locked to portrait only:
  - Flutter: `SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])`
  - Android: `android:screenOrientation="portrait"` on `MainActivity`

## Current Screen Contract

- The main screen is a one-week calendar view.
- `AppBar`:
  - Left action: `Today`, disabled when current week is visible.
  - Center title: `Week <number>, <year>`, numbered by the device region's week rules (see Week Numbers).
  - Right action: hamburger menu icon that opens Settings.
- Body:
  - Two-column week grid.
  - Each day cell stays fixed by parent layout and must not grow for event overflow.
  - Default week start is Monday:
    - Left column: Monday, Tuesday, Wednesday.
    - Right column: Thursday, Friday, Saturday, Sunday.
  - If Settings > `Week starts on` is Sunday:
    - Left column: Sunday, Monday, Tuesday.
    - Right column: Wednesday, Thursday, Friday, Saturday.
  - If Settings > `Week layout` is Rows: seven full-width rows stacked in week-start order. Each row has a fixed 52 px heading on the left (short day name over `MMM d`, shrunk with `FittedBox` when rows are short) and items on the right; margins/padding are tighter (`compact`).
  - Day cell headers show day name on left and `MMM d` on right (columns layout).
  - Timed calendar item rows show a colored time pill (`HH:mm`) and a one-line title with ellipsis (two lines with Settings > `2-line event name`) on the cell background. Keep the time/title gap tight.
  - All-day calendar item rows have background color across the whole row and show only the title, not an `All day` label.
  - Calendar item text on colored backgrounds is white or black based on background luminance for contrast.
  - Multi-day events repeat in each visible day cell. On continued days, including the first visible day if the event started before this week, prepend the `keyboard_return`/enter icon.
  - Birthdays render above events in day cells and the day sheet: no background, a full-row-height custom square cake icon (3 candles, age inside, max 3 digits) and `<name>'s <age><st|nd|rd|th> birthday` on one line. Birthdays count toward the overflow threshold. Feb 29 birthdays show on Feb 28 in non-leap years.
  - Tasks (when `Show tasks` is on) render after birthdays and before events: circle icon in the task list color (`check_circle` when done, `radio_button_unchecked` when open), `HH:mm` for timed tasks, title with strikethrough when done. Tapping a task row toggles completion. Tasks count toward the overflow threshold.
  - If a day has more than 3 items, show a bottom gradient overlay over the last 20% of the cell. The gradient must intercept taps and open the full day sheet so hidden items cannot be pressed through it.

## Calendar Provider Behavior

- Android calendar data comes through `CalendarContract` via `MethodChannel('week_calendar/calendar')`.
- Supported calendar providers are detected by `CalendarContract.Calendars.ACCOUNT_TYPE`:
  - Google
  - Samsung
  - Outlook / Microsoft / Office / Exchange
  - DAVx5 / davdroid / bitfire
- Unsupported/local-only CalendarProvider accounts are ignored for provider detection.
- On first app launch, request calendar permission immediately. If permission is denied, show a non-dismissible fullscreen blocking dialog explaining calendar permission is required, with a `Grant permission` retry button.
- If no supported provider is detected after permission is granted, the app shows a non-dismissible fullscreen dialog:
  - `No CalDAV found. Setup an account via Google-, Samsung-, Outlook/Exchange sync apps, or DAVx5 configured to continue.`
  - Dialog has a `Retry` button that re-runs calendar provider loading.
- `getCalendars` returns supported calendars grouped by Android account name and provider label, e.g. `me@gmail.com · Google`.
- `getCalendarEvents` queries `CalendarContract.Instances` for the visible week and groups events client-side by local weekday.
- Keep `READ_CALENDAR` permission in the Android manifest.

## Settings

- Settings opens as a right-side sheet using `showGeneralDialog`.
- Settings sheet has rounded left top and left bottom corners matching Material bottom-sheet top corner roundness.
- Settings currently contains:
  - `Calendars`: opens a bottom sheet listing provider calendars grouped by account.
  - `ICS subscriptions`: bottom sheet (`_SubscriptionsBottomSheet`) listing read-only ICS subscriptions with a color dot (tap: `_ColorPickerDialog`: a tap/drag color map `_ColorMap` (hue left to right, white top, pure hue middle, black bottom), presets, and behind the `Advanced` switch a 6-digit hex field and red/green/blue sliders; all stay in sync, Done disabled while the hex is incomplete, preview text in `_contrastTextColor` black or white; Android has no system color picker), name, URL and an unsubscribe button (confirm). `Subscribe` opens a dialog with a required URL (`https://`, `webcal://` or `webcals://`, checked by `_icsUrlError`) and a color. Kotlin `IcsSubscriptions` validates the URL again (`IcsParser.normalizeUrl`, https only), downloads it (max 20 MB) and requires an iCalendar body before it creates anything; its error message shows under the URL field. Each subscription is a local CalendarProvider calendar (`ACCOUNT_TYPE_LOCAL`, account `Week Calendar`, `CAL_ACCESS_READ`, URL in `CAL_SYNC1`, last refresh in `CAL_SYNC2`), so the grid, widgets and other calendar apps read it through `Instances`; its events are replaced on every refresh (pure parser `IcsParser.kt`, tested in `IcsParserTest.kt`: TZID, all-day, DURATION, RRULE, EXDATE, RECURRENCE-ID overrides, cancelled occurrences; non-IANA TZIDs fall back to the device zone). New subscriptions are added to the enabled calendar ids; `getCalendars` marks them `subscription` and they group as `Week Calendar · ICS subscriptions`. Refresh: on app start for feeds older than an hour and on Settings pull to refresh for all. Needs the `INTERNET` permission. Local calendars stay on the device if the app is uninstalled.
  - `Week starts on`: dialog with Monday and Sunday radio options.
  - `Calendar type`: `DropdownButton` with Gregorian (default), 13-month fixed (International Fixed Calendar), Chinese lunisolar, Hebrew, Islamic (Hijri), Solar Hijri, Sáka, Buddhist, Japanese era, Bangla, Geʽez and Panchanga. Labeling only: every type labels the same Gregorian dates from the Android CalendarProvider (events, date pickers and the event form stay Gregorian) and week numbers keep the locale rules, so the title, icon and widgets keep agreeing. Changes the day cell date (`Sol 12`, `Leap Day`, `Kis 9`, `M11 10`, `Raj 9`, `Mrg S10`) and the day sheet title (`Kislev 9, 5787`, `Month 11 Day 11, Bing-wu (Horse)`; wraps to 2 lines). The week picker (app bar title and Settings > `Jump to week`) pages through that calendar's months: title `monthTitle` (`December 2026`, `Tevet 5787`), grid from `monthStartOf`, paging with `addMonths` (cached per page), day labels `dayNumberLabel` (`YD`, `LD`, `S10`), dimming by `monthKeyOf`; week numbers and the selected week stay Gregorian/locale. Conversions and labels live in the pure library `lib/calendar_systems.dart` (`CalendarSystem`, `systemDateOf`, `shortDateLabel`, `longDateLabel`, unit tested in `test/calendar_systems_test.dart`); `_shortDateLabel`/`_fullDateLabel` read the app-wide global `_calendarSystem` like `_weekRules`. Persisted as `calendarSystem` (the enum name, e.g. `gregorian`, `fixed13`, `solarHijri`, `panchanga`; never `fixed13Equinox`). Algorithms: Chinese = Ho Ngoc Duc's astronomical method at UTC+8; Hebrew, Islamic (tabular civil, can differ a day from sighting/Umm al-Qura), Geʽez = Calendrical Calculations arithmetic; Solar Hijri = ICU's 33-year arithmetic; Sáka = Indian national calendar; Bangla = Bangladesh's 2019 revised calendar (1 Boishakh = Apr 14); Japanese eras Meiji to Reiwa; Buddhist = year + 543; Panchanga = amanta months by the sun's Lahiri sidereal sign at the new moon, tithi at 06:00 IST (not local sunrise), year in Vikram Samvat. All but Bangla and Panchanga matched ICU for every day 1900-2100. New types: add to Dart `CalendarSystem` and Kotlin `CalendarSystem`/`CalendarSystems` with the same key and results.
  - `Year Day`: only shown while `Calendar type` is 13-month fixed, right under it. Dialog with International Fixed Calendar (default: Year Day after December 28 = Gregorian Dec 31, Leap Day after June 28) and Spring Equinox Calendar (Year Day moves to the UTC day of the March equinox, Mar 19-21 by Meeus ch. 27 with Delta T, between winter and spring; the year still starts Jan 1, so from the equinox on dates read one day earlier, Dec 31 = December 28, and Leap Day moves to Gregorian Jun 18). No published standard exists for the equinox variant; this is the app's own definition. Equinox Year Day is day 29 of the month it falls in (March), so that month has 29 days in the picker. Persisted as `fixed13Variant` (`internationalFixed`, `springEquinox`); the choice is kept when another type is picked. Implemented as the hidden `CalendarSystem.fixed13Equinox` (Kotlin `FIXED_13_EQUINOX`), left out of `CalendarSystem.choices` (app dropdown and widget config); Dart `_labelSystem` and Kotlin `CalendarSystem.withFixed13Variant` (in `WidgetPrefs.calendarSystem`, also for a widget's own 13-month override) apply the setting.
  - `Week layout`: dialog with Two columns (default 3-left/4-right) and Rows (one full-width row per day). Persisted as `weekLayout`.
  - `Theme`: dialog with Light, Dark, Arctic, Forest Night, Ember Light, High contrast and Noderunners. High contrast is a monochrome white-on-black scheme (`DynamicSchemeVariant.monochrome`, `contrastLevel: 1.0`, pure black surface, dark gray `#333333` today cell so white item titles stay readable). Noderunners is a dark orange/black theme using a bright orange primary and stays at the bottom of the list.
  - `Text size`: dialog with Small (0.85), Default (1.0), Large (1.15), Extra large (1.3). Multiplies the system font scale for the week grid and day sheet only; the combined scale is clamped to 0.8–1.6 (`_TextSize.applyTo`) so fixed day cells stay usable. Persisted as `textSize`.
  - `Margins`: `DropdownButton` with Compact (0.5), Normal (1.0, default), Large (1.5). Compact scales the week grid's outer padding, day cell margin and padding, heading gap and item spacing (`_Margins.scale`); Large only scales the space inside day cells (padding, heading gap, item spacing) and keeps the outer padding and cell margins normal (`_Margins.outerScale`). Persisted as `margins`.
  - `End time display`: switch for grid item time ranges.
  - `2-line event name`: switch (default off). Event titles in the week grid wrap to at most 2 lines (then ellipsis); rows grow only when a title wraps. Persisted as `twoLineEventNames`.
  - `Show note icon`: switch (default off). Events with notes (`DESCRIPTION`) show a small `sticky_note_2_outlined` icon at the right end of their grid row. Persisted as `showNoteIcon`.
  - Margins, 2-line event name and Show note icon reach the grid through the `_GridDisplay` InheritedWidget around the week `PageView`; rows in the day sheet and search have no ancestor and keep the defaults.
  - `Show week number in icon`: switch under `End time display`; when enabled, the app's `LauncherIconManager` (via the `setLauncherIcon` MethodChannel call) sets the launcher icon to `icon_<current week number>`, the same number as the app title (Kotlin `LauncherIconManager.currentWeekIconName` picks it, overriding the name Flutter sends, so the alarm receiver and the app agree; weekly refresh alarm at the app's week start).
  - `Default alert`: dialog with alert defaults.
  - `Show birthdays`: switch under `Show week number in icon`. Enabling calls `getBirthdays` (requests `READ_CONTACTS`, requires a synced Google/Samsung/Outlook/Exchange/DAVx5 contacts account, reads `ContactsContract` birthday events). On any error the switch turns off and an `AlertDialog` shows the message. Reloads on startup and on settings pull to refresh.
  - `Show tasks`: switch under `Show birthdays`. Enabling calls `getTasks`: detects Tasks.org (`org.tasks.opentasks`) or OpenTasks (`org.dmfs.tasks`), requests their READ/WRITE_TASKS permissions and reads all non-deleted, non-cancelled tasks with a due date via the OpenTasks contract (`TaskProviders.kt`). All-day dues are UTC midnight and are mapped to that calendar date. No task app or any error turns the switch off with an `AlertDialog`. Reloads on startup and on settings pull to refresh. `setTaskCompleted` writes `status`/`completed` as a normal app (row becomes dirty) and requests an expedited upload sync so DAVx5 pushes it to CalDAV. jtx Board (different schema) is not supported. Recurring tasks only show their current due date.
  - `Jump to week`: opens the same week picker as the app bar title. Selecting a week closes Settings while the grid animates to that week.
  - Divider.
  - About section with app version.
- The former `DAVx5` settings item was removed. Do not re-add a provider-specific settings row unless explicitly requested.
- Settings order is `Calendars`, `ICS subscriptions`, `Jump to week`, `Week starts on`, `Calendar type`, `Year Day` (13-month fixed only), `Week layout`, `Theme`, `Text size`, `Margins`, `Default alert`, `End time display`, `2-line event name`, `Show note icon`, `Show week number in icon`, `Show birthdays`, `Show tasks`, divider, About.
- Android launcher entries are all activity aliases: `.DEFAULT` is the normal icon and `.icon_1` through `.icon_53` are week-number icons. `MainActivity` is not itself a launcher entry.
- Launcher aliases point at `*_adaptive` mipmap XML resources. On Android 8+ these set the Android adaptive-icon background layer to `#333333` and use the transparent PNGs as foregrounds; do not flatten the PNG transparency to change this background.
- The week-number icon setting calls the app MethodChannel method `setLauncherIcon` so Android enables exactly one launcher alias immediately. Keep alias names aligned with `icon_<week number>` and reset to `.DEFAULT` when disabled.
- Settings side sheet closes on a left-to-right swipe. Guard the gesture so it only pops the settings route once.
- Settings list supports pull to refresh: pulling down 5% of screen height reveals a refresh icon and vibrates 1 ms (`vibrate` MethodChannel call). Release while armed calls `requestCalendarSync` (Android `ContentResolver.requestSync` per non-local calendar account, waits up to 10s for sync to settle), then force-reloads visible events. Dragging back above the threshold cancels; the icon animates away.
- The Calendars bottom sheet refreshes CalendarProvider calendars before opening.
- Calendar row layout: color dot, calendar name, switch.
- `Done` saves enabled calendar IDs and closes the sheet.
- Events are filtered by enabled calendar IDs; changing the selection reloads weeks in place.
- Newly selected calendars are passed to `requestCalendarSync(calendarIds)`, which sets `VISIBLE = 1` (Android `Instances` queries from apps skip hidden calendars) and `SYNC_EVENTS = 1` (unsynced calendars have no local events), then syncs only accounts that were not syncing. Deselecting never changes Android calendar flags. See GitHub issue #1.

## Week Numbers

- All week numbers follow the week rules (first day of week and minimal days in week 1) of the device region: the system language with the region of the time zone (Settings > Date & time > Region, `android.icu.util.TimeZone.getRegion`), so English (US) set to Europe/Amsterdam still counts ISO weeks. UTC (`001`) or no region keeps the language's region. NL gives ISO-8601 (week 53 on Dec 28-31, 2026), US gives Sunday-based weeks where week 1 contains Jan 1 (week 1 of 2027 on Dec 31, 2026). Weeks are always Gregorian (`-u-ca-gregory`); neither the app's calendar type nor a locale calendar changes them.
- A displayed week (app title, week picker, widgets, icon, month widget rows) is numbered by its middle day (week start + 3 days), so the number is right even when the app's `Week starts on` differs from the locale's first day of week, and title, widgets and icon always agree.
- Kotlin: `WidgetLogic.weekRulesLocale` (pure, tested) builds the locale; `WidgetViews.weekRulesLocale()` feeds it `Locale.getDefault()` and the time zone region. `WidgetLogic.weekNumber` / `displayedWeekNumber` take that locale; `getWeekRules` reads its `java.util.Calendar`.
- Dart: pure library `lib/week_numbers.dart` (`WeekRules`, `isoWeekRules`, `weekOf`, `weekOfWeekStarting`, tested in `test/week_numbers_test.dart`). `_weekRules` (default `isoWeekRules`) is loaded from the `getWeekRules` MethodChannel call (`firstWeekday` as Dart weekday, `minimalDays`) on startup and on every resume; `_weekOfWeekStarting` numbers a displayed week with it (number and week-based year). No answer from Android resets to ISO.

## Home Screen Widgets

- Widgets are native Android (Kotlin `RemoteViews`) in `android/app/src/main/kotlin/com/pmk/week_calendar/widget/`; they read `CalendarContract.Instances` directly and do not start Flutter.
- `WidgetLogic.kt` holds all pure logic (layout choice, dots, short labels, up-next selection, day items, labels, row fitting, week start, week number, next refresh). Keep it free of Android APIs; it is unit tested with JUnit 6 in `android/app/src/test/.../WidgetLogicTest.kt` (`cd android && ./gradlew :app:testDebugUnitTest`).
- Sizes come from `OPTION_APPWIDGET_MIN_WIDTH` x `OPTION_APPWIDGET_MAX_HEIGHT` (portrait). Shared provider plumbing is `CalendarWidgetProvider`; shared views are in `WidgetViews`.
- `Up next` widget (`UpNextWidgetProvider`), one row high, horizontal resize only (1x1, 2x1 and wider):
  - Width < 110dp (1x1): always only the centered `WEEK <n>`.
  - 2x1 and wider: `WEEK <n>` on the left (unless "Show week number" is off), then the first item: when label (`Today 14:00` / `Now · until 15:00`; prefixed `UP NEXT ·` when the week number is hidden), title and calendar color bar. Next = first timed item not yet ended, else first all-day item. At 2x1 with the week number the number and title shrink (28sp/14sp).
  - Width >= 220dp (>= 290dp, i.e. 4 cells, when the week number is shown): plus a `Tomorrow` column with tomorrow's items, one line each, only as many as fit. At 3 cells with the week number there is no Tomorrow column.
  - Always set every view's visibility on render: launchers merge partial updates into the previous views.
- `Week view` widget (`WeekWidgetProvider`), 2x1 minimum, resizable both ways, follows the app's week start setting:
  - Height < 136dp (one row): 7-day strip with weekday (one letter below 250dp width), date, item color dots sized to the column width (`stripDotsCapacity`, 1–3) and `+N`; today highlighted.
  - Taller: compact grid (`Week <n>`, 3-left/4-right days, today highlighted, 1dp grid lines between days and columns). From 250dp wide each day shows its title left of one-line items with `+N more`; narrower (2 cells, e.g. 5-column launchers) each day shows its title with color dots below (`widget_week_day_dots`, `gridDotsCapacity`) and `+N`.
- `Calendar` widget (`CalendarModesWidgetProvider`), 2x1 minimum, resizable both ways, one mode per widget (`CalendarMode`, default Month):
  - Month: `Month YYYY`, weekday letters, 6 weeks from the week start with week numbers (of each row's 4th day; hidden below 180dp width), other months dimmed, today highlighted, a dot in the first item's color on days with items. When fewer rows fit, a window of weeks starting at the current week (`visibleMonthRows`).
  - Agenda: day headers (`Today · Sun 6`, `Tomorrow · Mon 7`, `Tue 8`) for days with items over the next 14 days, one-line items under each; today hides ended items; cut to the rows that fit without a trailing lone header (`agendaLines`).
  - Today and tomorrow: two columns with day headers and one-line items (`+N more` on overflow).
  - The former "Week number and next item" mode moved to Up next's "Show week number"; saved widgets with it fall back to Month.
- `Current date` widget (`CurrentDateWidgetProvider`), one row high, horizontal resize 1x1 to 2x1 (`maxResizeWidth` 240dp):
  - Width < 110dp (1x1): `SAT · W51` (weekday and week number), the day number, and today's items.
  - 2x1: weekday, day number, short month and today's items on the left, a 3dp accent bar (like Up next's color bar), then `WEEK <n>` centered on the right.
  - Today's items are calendar color dots (`dateDotsCapacity`, then `+N`) or, with the per-widget "Show item count as number", `3 items`; no items shows `No items`.
  - Weekday and month names follow the system language (`WidgetLogic.weekdayName`, `shortMonthName`); refreshes at midnight and on app writes.
- Calendar type: widgets label dates with `WidgetPrefs.calendarSystem` = the widget's own override (`calendar_system_<id>`) or else the app's `calendarSystem`. Other types change Week view day numbers, Calendar month mode (title `Tevet 5787`/`Sol 2026`, a 6-week grid around that calendar's month found by walking back while `monthKey` (year, month, leap flag) stays the same, dimming by that month), Agenda / Today and tomorrow day headers and Current date (day, month); Leap Day and Year Day show as `LD` / `YD` (Current date month: `Leap Day` / `Year Day`), Panchanga days as tithi `S10`/`K3`. Gregorian, Buddhist and Japanese era keep the locale's month names. Conversions in the pure `CalendarSystems.kt` (mirrors `lib/calendar_systems.dart`; both test files check the same table); `WidgetLogic.systemDate`, `dayNumberLabel`, `monthKey`, `monthGrid`, `monthTitle`, `shortMonthLabel` use it. Up next shows no dates and has no calendar type setting. Saving app settings calls `WidgetRefresh.updateAll`.
- Per-widget settings via `UpNextConfigActivity` (on placement and reconfigure, shared by all widgets): calendars (all checked = all calendars, including new ones; ICS subscriptions are listed although they are local calendars), "Show week number" for Up next (default on; hides it at 2x1 and wider only), the mode for Calendar, "Show item count as number" for Current date (default off), and "Calendar type" (Same as app (default) or any app calendar type) for every widget except Up next. Stored in `week_calendar_widgets` prefs.
- Week numbers (Up next, Week view title) use `WidgetLogic.displayedWeekNumber` and month rows `WidgetLogic.weekNumber`; see Week Numbers.
- Colors follow the OS: `values`/`values-night` `widget_*` colors switch with system dark mode; on Android 12+ `values-v31`/`values-night-v31` map them to the system Material You palette (`@android:color/system_*`), so widgets match the wallpaper-based theme.
- Refresh: `updatePeriodMillis` 30 min, an inexact alarm per provider at the next start/end/midnight (`WidgetRefresh.scheduleAt`), and `WidgetRefresh.updateAll` after app writes and in `MainActivity.onPause`. Tapping a widget opens the app.

## Day And Event Sheets

- Tapping a day heading opens a near-fullscreen day bottom sheet even when the day has zero or one event.
- Tapping an event row opens the edit event sheet. `Done` calls `updateCalendarEvent`; Copy/Move/Delete sit at the bottom.
- Long-pressing a writable event in the grid lifts it into a drag (`LongPressDraggable` in `_DraggableEventRow`): only the lifted copy shakes (`_ShakingEventFeedback`, key `event-drag-feedback`), the original fades, and the phone vibrates 1 ms. Every day cell is a `DragTarget` (`_EventDropTarget`) that highlights while hovered; dropping on another day moves the event by the days between the two cells (`_handleEventDropped`, `updateCalendarEvent`, `Event moved`). Releasing without moving opens the actions sheet: Copy, Move, Delete; releasing elsewhere (its own day, outside the grid) does nothing. Copy/Move enter copy/move mode (tap a target day; copy mode stays until closed, move mode ends after one move). Delete uses the shared `_showDeleteEventConfirmation` (confirm, or this-only/future scope for repeating events). Read-only calendar events show `This calendar is read-only.` instead and cannot be dragged. Long-press is disabled while in copy/move mode.
- Edge paging while dragging: a `Listener` around the week grid follows the finger (the dragged row's own updates stop once its week page is disposed). Within `_edgePagingZone` (40 px) of the left or right screen edge the grid pages one week at once, then again every `_edgePagingDelay` (1.5 s) while the finger stays there; leaving the edge stops it, coming back pages at once.
- Tapping empty space in a non-overflow day cell opens the new-event sheet. `Done` calls `createCalendarEvent`.
- Events are written to the Android CalendarProvider as a normal app (never `CALLER_IS_SYNCADAPTER`), so rows are marked dirty and the account's sync adapter (DAVx5/Google/...) uploads them to CalDAV. After every create/update/delete, Kotlin `requestUploadSync` requests an expedited upload sync for that calendar's account. Nothing is stored only in the app.
- `getCalendars` returns `writable` (`CALENDAR_ACCESS_LEVEL >= CAL_ACCESS_CONTRIBUTOR`). Only writable calendars appear in the event calendar picker. Events from read-only calendars open as `Event details` with no Done/Copy/Move/Delete.
- The event form's calendar picker (colored circles) is reorderable: long-press a circle and all circles shake; drag one onto another to move it there; tap a circle to select it and stop shaking. The order is saved as `categoryOrder` (calendar ids, JSON array in the Android settings prefs, so it survives restarts and reboots) and applied by `_calendarCategories()`; calendars not in the saved order follow after the ordered ones. The first circle is the default calendar for new events.
- Event form required labels use `*` for required fields.
- `All day event` uses a switch, not a checkbox.
- The day bottom sheet:
  - Title is full date: weekday, month name, date, year.
  - Close button is an X on the right.
  - Body is a scrollable list of one-row calendar item rows matching the grid style.
  - Scrollbar appears when event count is large enough.

## Search

- Pulling down on the week grid opens event search after the swipe ends.
- Search result ordering follows the selected week start.
- Search highlighting uses concrete event dates, not an assumption that week start is always Monday.
- Search scans cached previous/current/next weeks, animates to result weeks, highlights the selected item, and clears highlight when the search field is emptied while staying on the current visible week.

## Key Implementation Notes

- `WeekCalendarPage` keeps `_today` and `_currentWeekStart` fresh: a timer fires just after local midnight and `didChangeAppLifecycleState(resumed)` also calls `_refreshToday`, so a long-open app moves the today highlight on. When the week changes, the current week anchor moves and the view stays on the current week (or on the same shown week if the user had paged away).
- `WeekCalendarPage` owns current week state, selected week-start setting, calendar provider state, search state, and bottom-sheet launchers.
- `_startOfWeekFor` supports both Monday and Sunday week starts.
- `_orderedWeekdays` is the source of truth for visible day order and search order.
- `_WeekGrid` receives a week start date and generates seven consecutive day dates.
- `_DayColumn` preserves the 3-left/4-right split using `Expanded`; in Rows layout one `_DayColumn` holds all seven days with `compact: true`.
- `_DayCell` owns fixed day cell layout, header tap, empty-space tap, item tap, and overflow gradient.
- `_CalendarItemRow` owns event row layout, timed/all-day background differences, continuation icon, and contrast text color.
- `_CalendarSyncGateway` owns Dart-side MethodChannel parsing.
- `_CalendarAccount`, `_AvailableCalendar`, and `_CalendarItem` are local immutable value objects.

## Development Rules

- Prefer existing Flutter, Dart, Material, Android SDK, and `CalendarContract` APIs before adding dependencies.
- Do not install any dependency before checking that the package is actively maintained, with latest commit/release not older than 4 years, and getting permission.
- Keep edits scoped to requested calendar behavior.
- Preserve the two-column, 3-left/4-right grid as the default layout; Rows is the only alternative layout.
- Keep each day cell fixed by parent layout; do not let event content expand the cell.
- Use `TextOverflow.ellipsis` for event titles.
- Keep time visible and fixed-width enough for `HH:mm`; left and right padding inside the time pill should stay symmetric.
- Use semantic widget structure and avoid decorative complexity.
- Prefer small stateless widgets for UI sections.
- If a refactor changes public behavior or the screen contract, ask first.
- Do not reintroduce always-visible calendar sync/status bars in the main grid unless explicitly requested.

## Testing And Verification

- Widget tests run on an 800x1200 portrait surface (set in `setUp`). Width stays 800 because the test font renders every glyph as a full square; narrower widths cause false overflows.

Preferred local commands:

```sh
dart format lib/main.dart test/widget_test.dart
flutter analyze
flutter test
flutter build apk --debug
```

Latest local verification from 2026-05-09:

- `flutter analyze` passes with no issues.
- `flutter test` passes: 22 tests.
- `flutter build apk --debug` passes.
- Dart SDK observed: `3.11.5` on `macos_arm64`.
- Flutter observed: `3.41.9` stable, with Dart `3.11.5`.

## Test Coverage Expectations

- Keep widget tests aligned with visible UI behavior.
- Test that the week grid renders all seven weekdays.
- Test day-cell keys for all weekdays.
- Test representative calendar item time/title rendering.
- Test Monday and Sunday week-start layout ordering.
- Test settings side sheet and nested dialogs/bottom sheets.
- Test CalendarContract provider grouping and no-provider blocking dialog.
- Test day bottom sheet, event details placeholder, new-event placeholder, and overflow gradient behavior.
- Test timed versus all-day event row background behavior, continuation icons, settings theme list, and Settings > Jump to week.
- For future date-sensitive behavior, inject a clock/date provider instead of relying directly on `DateTime.now()` in tests.

## Future Implementation Direction

- Persist settings instead of storing them only in widget state.
- Use a stable event model with at least:
  - `id`
  - `calendarId`
  - `startDateTime`
  - `endDateTime`
  - `title`
  - `color`
- For backend/cloud integration, use ISO-8601 datetimes and group events client-side by local calendar date.
- For overflow UX, consider a calculated `+N more` indicator only if visible count can be measured safely.
- For accessibility, keep semantic labels on event rows with time and full title.

## Code Review Focus

- Check layout constraints first. Calendar cells must stay fixed.
- Check text overflow on narrow devices.
- Check contrast for event item colors.
- Check date logic around Sunday-start weeks, month boundaries, year boundaries, and locale week numbers (ISO nl-NL vs Sunday-based en-US).
- Check that provider filtering still includes Google, Samsung, Outlook/Exchange, and DAVx5 account types.
- Check that tests do not depend on the real current date unless intentional.
