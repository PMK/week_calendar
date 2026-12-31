import 'dart:async';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:week_calendar/calendar_systems.dart';
import 'package:week_calendar/main.dart';

void main() {
  const calendarChannel = MethodChannel('week_calendar/calendar');

  setUp(() {
    // The app is portrait-only, so use a portrait surface. Width stays at the
    // 800 default because the test font renders every glyph as a full square.
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!;
    view.physicalSize = const Size(800, 1200);
    view.devicePixelRatio = 1;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, _defaultCalendarHandler());
  });

  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, null);
  });

  testWidgets('week number in the title follows the locale week rules', (
    WidgetTester tester,
  ) async {
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'getWeekRules') {
            // en-US: weeks start on Sunday, week 1 contains January 1.
            return {'firstWeekday': DateTime.sunday, 'minimalDays': 1};
          }
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    // The displayed Monday-start week is numbered by its Thursday.
    final thursday = _startOfWeek(DateTime.now()).add(const Duration(days: 3));
    final sunday = DateTime(
      thursday.year,
      thursday.month,
      thursday.day - thursday.weekday % 7,
    );
    final saturday = DateTime(sunday.year, sunday.month, sunday.day + 6);
    final String expected;
    if (saturday.year > sunday.year) {
      expected = 'Week 1, ${saturday.year}';
    } else {
      final jan1 = DateTime.utc(sunday.year);
      final firstSunday = jan1.subtract(Duration(days: jan1.weekday % 7));
      final number =
          DateTime.utc(
                sunday.year,
                sunday.month,
                sunday.day,
              ).difference(firstSunday).inDays ~/
              7 +
          1;
      expected = 'Week $number, ${sunday.year}';
    }

    expect(find.text(expected), findsOneWidget);
  });

  testWidgets('week number uses the minimal days in week 1 rule', (
    WidgetTester tester,
  ) async {
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'getWeekRules') {
            // Week 1 is the first full Monday-Sunday week of the year.
            return {'firstWeekday': DateTime.monday, 'minimalDays': 7};
          }
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    DateTime firstMonday(int year) {
      final jan1 = DateTime.utc(year);
      return jan1.add(Duration(days: (8 - jan1.weekday) % 7));
    }

    final today = DateTime.now();
    final monday = _startOfWeek(today);
    final mondayUtc = DateTime.utc(monday.year, monday.month, monday.day);
    var year = mondayUtc.year;
    if (mondayUtc.isBefore(firstMonday(year))) {
      year--;
    }
    final number = mondayUtc.difference(firstMonday(year)).inDays ~/ 7 + 1;

    expect(find.text('Week $number, $year'), findsOneWidget);
  });

  testWidgets('shows the current week calendar grid', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final today = DateTime.now();
    final weekNumber = _isoWeekNumber(today);
    final weekYear = _isoWeekYear(today);

    expect(find.text('Week $weekNumber, $weekYear'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Today'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Today'))
          .onPressed,
      isNull,
    );
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);

    for (final dayName in [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ]) {
      expect(find.text(dayName), findsOneWidget);
    }

    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++) {
      expect(find.byKey(ValueKey('day-cell-$weekday')), findsOneWidget);
    }

    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('Provider planning event'), findsOneWidget);
    expect(find.text('Provider design review'), findsOneWidget);

    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('swipes between weeks and returns to today', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    final nextWeek = DateTime.now().add(const Duration(days: 7));
    final nextWeekNumber = _isoWeekNumber(nextWeek);
    final nextWeekYear = _isoWeekYear(nextWeek);

    await tester.drag(
      find.byKey(const ValueKey('week-page-view')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();

    expect(find.text('Week $nextWeekNumber, $nextWeekYear'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Today'))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.widgetWithText(TextButton, 'Today'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Today'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('opens week picker and jumps to selected week', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    final today = DateTime.now();
    final visibleMonth = DateTime(today.year, today.month);
    final targetWeekStart = _startOfWeek(today.add(const Duration(days: 7)));
    final targetWeekNumber = _isoWeekNumber(targetWeekStart);
    final targetWeekYear = _isoWeekYear(targetWeekStart);

    await tester.tap(find.byKey(const ValueKey('week-title-button')));
    await tester.pumpAndSettle();

    expect(find.text('Select week'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('week-picker-month-title')))
          .data,
      '${_fullMonthName(visibleMonth)} ${visibleMonth.year}',
    );
    expect(
      find.byKey(ValueKey('week-picker-week-${_dateKey(targetWeekStart)}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('week-picker-day-${_dateKey(today)}')),
      findsOneWidget,
    );
    expect(
      find.byKey(
        ValueKey('week-picker-week-number-${_dateKey(targetWeekStart)}'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('week-picker-select-button')),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(
        find.byKey(const ValueKey('week-picker-select-button')),
      ),
      isA<FilledButton>(),
    );

    await tester.tap(
      find.byKey(ValueKey('week-picker-week-${_dateKey(targetWeekStart)}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('week-picker-select-button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Week $targetWeekNumber, $targetWeekYear'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Today'))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('changes week picker month with arrows and vertical swipe', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    final today = DateTime.now();
    final currentMonth = DateTime(today.year, today.month);
    final nextMonth = DateTime(today.year, today.month + 1);
    final monthAfterNext = DateTime(today.year, today.month + 2);

    await tester.tap(find.byKey(const ValueKey('week-title-button')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('week-picker-month-title')))
          .data,
      '${_fullMonthName(currentMonth)} ${currentMonth.year}',
    );

    await tester.tap(find.byKey(const ValueKey('week-picker-next-month')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('week-picker-month-title')))
          .data,
      '${_fullMonthName(nextMonth)} ${nextMonth.year}',
    );

    await tester.drag(
      find.byKey(const ValueKey('week-picker-month-page-view')),
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('week-picker-month-title')))
          .data,
      '${_fullMonthName(monthAfterNext)} ${monthAfterNext.year}',
    );
  });

  testWidgets('opens event search from downward swipe', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    await tester.drag(
      find.byKey(const ValueKey('week-page-view')),
      const Offset(0, 500),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('search-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('event-search-field')), findsOneWidget);
    expect(find.text('Search events...'), findsOneWidget);
    expect(find.byKey(const ValueKey('search-grid-overlay')), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_left),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(
      find.byKey(const ValueKey('event-search-field')),
      'not-present',
    );
    await tester.pumpAndSettle();

    expect(find.text('No results found'), findsOneWidget);
    expect(find.byTooltip('Clear search'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    expect(find.text('No results found'), findsNothing);
    expect(find.byTooltip('Clear search'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('event-search-field')),
      'provider',
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_left),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right),
          )
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.widgetWithIcon(IconButton, Icons.chevron_right));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_left),
          )
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('search-bar')), findsNothing);
    expect(find.byKey(const ValueKey('search-grid-overlay')), findsNothing);

    await tester.drag(
      find.byKey(const ValueKey('week-page-view')),
      const Offset(0, 500),
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('event-search-field')))
          .controller
          ?.text,
      isEmpty,
    );

    await tester.drag(
      find.byKey(const ValueKey('week-page-view')),
      const Offset(0, -500),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('search-bar')), findsNothing);
    expect(find.byKey(const ValueKey('search-grid-overlay')), findsNothing);
  });

  testWidgets('shows search after downward swipe ends', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const ValueKey('week-page-view')),
      const Offset(0, 120),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('search-bar')), findsOneWidget);
  });

  testWidgets('search animates to result week and clear keeps that week', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          return switch (call.method) {
            'getAppSettings' => <String, Object?>{
              'weekStartDay': 'monday',
              'themePreference': 'light',
              'showEndTimeDisplay': false,
              'hasEnabledCalendarIds': false,
              'enabledCalendarIds': <String>[],
            },
            'saveAppSettings' => true,
            'isDavx5Installed' => false,
            'hasCalendarPermission' => true,
            'requestCalendarPermission' => true,
            'getCalendars' => <Map<String, Object?>>[
              {
                'id': 'google-primary',
                'accountName': 'me@gmail.com',
                'accountType': 'com.google',
                'name': 'Personal',
                'color': 0xFF2563EB,
                'enabled': true,
              },
            ],
            'getCalendarEvents' => _searchEventsForRequestedWeek(
              call.arguments as Map<dynamic, dynamic>,
            ),
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final nextWeekStart = _startOfWeek(
      DateTime.now(),
    ).add(const Duration(days: 7));
    final nextWeekNumber = _isoWeekNumber(nextWeekStart);
    final nextWeekYear = _isoWeekYear(nextWeekStart);

    await tester.drag(
      find.byKey(const ValueKey('week-page-view')),
      const Offset(0, 500),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('event-search-field')),
      'next week target',
    );
    await tester.pumpAndSettle();

    expect(find.text('Week $nextWeekNumber, $nextWeekYear'), findsOneWidget);
    expect(find.text('Next week target'), findsOneWidget);

    var eventContainer = tester.widget<Container>(
      find
          .descendant(
            of: find.byKey(const ValueKey('day-cell-event-1-0')),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((eventContainer.decoration as BoxDecoration).border, isNotNull);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    expect(find.text('Week $nextWeekNumber, $nextWeekYear'), findsOneWidget);
    eventContainer = tester.widget<Container>(
      find
          .descendant(
            of: find.byKey(const ValueKey('day-cell-event-1-0')),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((eventContainer.decoration as BoxDecoration).border, isNull);
  });

  testWidgets('places spanning all-day events on actual visible dates', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          return switch (call.method) {
            'getAppSettings' => <String, Object?>{
              'weekStartDay': 'monday',
              'themePreference': 'light',
              'showEndTimeDisplay': false,
              'hasEnabledCalendarIds': false,
              'enabledCalendarIds': <String>[],
            },
            'saveAppSettings' => true,
            'isDavx5Installed' => false,
            'hasCalendarPermission' => true,
            'requestCalendarPermission' => true,
            'getCalendars' => <Map<String, Object?>>[
              {
                'id': 'google-primary',
                'accountName': 'me@gmail.com',
                'accountType': 'com.google',
                'name': 'Personal',
                'color': 0xFF2563EB,
                'enabled': true,
              },
            ],
            'getCalendarEvents' => [_spanningAllDayEventForCurrentWeek()],
            'createCalendarEvent' => 'created-event-id',
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Spanning all day event'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('day-cell-event-1-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('day-cell-event-2-0')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('day-cell-event-1-0')),
        matching: find.byIcon(Icons.keyboard_return),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('day-cell-event-2-0')),
        matching: find.byIcon(Icons.keyboard_return),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('day-cell-event-6-0')), findsNothing);
  });

  testWidgets('renders all-day items first without the all-day label', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          return switch (call.method) {
            'getAppSettings' => <String, Object?>{
              'weekStartDay': 'monday',
              'themePreference': 'light',
              'showEndTimeDisplay': false,
              'hasEnabledCalendarIds': false,
              'enabledCalendarIds': <String>[],
            },
            'saveAppSettings' => true,
            'isDavx5Installed' => false,
            'hasCalendarPermission' => true,
            'requestCalendarPermission' => true,
            'getCalendars' => <Map<String, Object?>>[
              {
                'id': 'google-primary',
                'accountName': 'me@gmail.com',
                'accountType': 'com.google',
                'name': 'Personal',
                'color': 0xFF111827,
                'enabled': true,
              },
            ],
            'getCalendarEvents' => _allDayAndTimedEventsForCurrentWeek(),
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('All-day launch'), findsOneWidget);
    expect(find.text('Timed launch'), findsOneWidget);
    expect(find.text('All day'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('day-cell-event-1-0')),
        matching: find.text('All-day launch'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('day-cell-event-1-1')),
        matching: find.text('Timed launch'),
      ),
      findsOneWidget,
    );

    final allDayContainers = find.descendant(
      of: find.byKey(const ValueKey('day-cell-event-1-0')),
      matching: find.byType(Container),
    );
    final timedContainers = find.descendant(
      of: find.byKey(const ValueKey('day-cell-event-1-1')),
      matching: find.byType(Container),
    );
    final allDayOuterContainer = tester.widget<Container>(
      allDayContainers.first,
    );
    final timedOuterContainer = tester.widget<Container>(timedContainers.first);
    final timedTimeContainer = tester.widget<Container>(timedContainers.at(1));

    expect(
      tester.getSize(allDayContainers.first).height,
      tester.getSize(timedContainers.first).height,
    );
    expect(tester.getSize(timedContainers.at(1)).height, lessThan(28));
    expect(
      (allDayOuterContainer.decoration as BoxDecoration).color,
      const Color(0xFF111827),
    );
    expect(
      (timedOuterContainer.decoration as BoxDecoration).color,
      Colors.transparent,
    );
    expect(
      (timedTimeContainer.decoration as BoxDecoration).color,
      const Color(0xFF2563EB),
    );
  });

  testWidgets('opens a day events sheet and an event details sheet', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final thursday = _startOfWeek(DateTime.now()).add(const Duration(days: 3));

    expect(find.byKey(const ValueKey('day-cell-gradient-4')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('day-cell-gradient-4')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('day-events-bottom-sheet')),
      findsOneWidget,
    );
    expect(find.byTooltip('Close day events'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('day-events-title'))).data,
      _fullDateLabel(thursday),
    );
    expect(find.text('Calendar roadmap review'), findsWidgets);
    expect(find.text('Calendar database check'), findsWidgets);
    expect(find.text('Calendar overflow event'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('day-events-item-0')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('edit-event-bottom-sheet')),
      findsOneWidget,
    );
    expect(find.text('Edit event'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('event-title-field')),
          )
          .controller
          ?.text,
      'Calendar roadmap review',
    );
    expect(
      tester
          .widget<TextFormField>(
            find.descendant(
              of: find.byKey(const ValueKey('event-start-time-field')),
              matching: find.byType(TextFormField),
            ),
          )
          .controller
          ?.text,
      '09:15',
    );

    await tester.tap(find.byKey(const ValueKey('cancel-new-event-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('day-events-bottom-sheet')), findsNothing);
  });

  testWidgets('starts copy and move mode from edit event actions', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('day-cell-event-1-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('copy-event-button')), findsOneWidget);
    expect(find.byIcon(Icons.content_copy), findsOneWidget);
    expect(find.byKey(const ValueKey('move-event-button')), findsOneWidget);
    expect(find.byIcon(Icons.drive_file_move), findsOneWidget);
    expect(find.byKey(const ValueKey('delete-event-button')), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('copy-event-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('copy-mode-banner')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('event-transfer-cancel-button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('day-cell-empty-space-2')));
    await tester.pumpAndSettle();

    expect(find.text('Event copied'), findsOneWidget);
    expect(find.byKey(const ValueKey('copy-mode-banner')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('event-transfer-close-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('copy-mode-banner')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('day-cell-event-1-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('move-event-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('move-mode-banner')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('day-cell-empty-space-2')));
    await tester.pumpAndSettle();

    expect(find.text('Event moved'), findsOneWidget);
    expect(find.byKey(const ValueKey('move-mode-banner')), findsNothing);
  });

  testWidgets('long-pressing an event offers copy, move and delete', (
    WidgetTester tester,
  ) async {
    final calls = _mockWritableAndReadOnlyCalendars(calendarChannel);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    Future<void> longPressFirstEvent() async {
      await tester.longPress(find.byKey(const ValueKey('day-cell-event-1-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('event-actions-sheet')), findsOneWidget);
    }

    await longPressFirstEvent();
    expect(calls.where((c) => c.method == 'vibrate'), isNotEmpty);
    expect(find.byKey(const ValueKey('event-action-copy')), findsOneWidget);
    expect(find.byKey(const ValueKey('event-action-move')), findsOneWidget);
    expect(find.byKey(const ValueKey('event-action-delete')), findsOneWidget);
    expect(find.byKey(const ValueKey('edit-event-bottom-sheet')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('event-action-copy')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('copy-mode-banner')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('day-cell-empty-space-2')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'createCalendarEvent'), hasLength(1));
    await tester.tap(find.byKey(const ValueKey('event-transfer-close-button')));
    await tester.pumpAndSettle();

    await longPressFirstEvent();
    await tester.tap(find.byKey(const ValueKey('event-action-move')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('move-mode-banner')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('day-cell-empty-space-2')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'updateCalendarEvent'), hasLength(1));
    expect(find.byKey(const ValueKey('move-mode-banner')), findsNothing);

    await longPressFirstEvent();
    await tester.tap(find.byKey(const ValueKey('event-action-delete')));
    await tester.pumpAndSettle();
    expect(
      find.text('Are you sure you want to delete this event?'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('cancel-delete-event-button')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'deleteCalendarEvent'), isEmpty);

    await longPressFirstEvent();
    await tester.tap(find.byKey(const ValueKey('event-action-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete-event-button')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'deleteCalendarEvent'), hasLength(1));
    expect(find.text('Event deleted'), findsOneWidget);
  });

  testWidgets('holding an event shakes it and drops it on another day', (
    WidgetTester tester,
  ) async {
    final calls = _mockWritableAndReadOnlyCalendars(calendarChannel);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final monday = _startOfWeek(DateTime.now());
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('day-cell-event-1-0'))),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    // Lifted: only the dragged item shakes, with a 1 ms vibration.
    expect(find.byKey(const ValueKey('event-drag-feedback')), findsOneWidget);
    expect(calls.where((c) => c.method == 'vibrate'), hasLength(1));

    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('day-cell-3'))),
    );
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('event-actions-sheet')), findsNothing);
    final update = calls.singleWhere((c) => c.method == 'updateCalendarEvent');
    final start = DateTime.fromMillisecondsSinceEpoch(
      (update.arguments as Map)['startMillis'] as int,
    );
    expect(
      DateTime(start.year, start.month, start.day),
      DateTime(monday.year, monday.month, monday.day + 2),
    );
    expect(find.text('Event moved'), findsOneWidget);
  });

  testWidgets('dragging an event to the screen edge pages a week at a time', (
    WidgetTester tester,
  ) async {
    final calls = _mockWritableAndReadOnlyCalendars(calendarChannel);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    double page() => tester
        .widget<PageView>(find.byKey(const ValueKey('week-page-view')))
        .controller!
        .page!;
    final firstPage = page();
    final monday = _startOfWeek(DateTime.now());
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('day-cell-event-1-0'))),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));

    // At the right edge: one week now, another after 1.5 s there.
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    await gesture.moveTo(Offset(size.width - 5, size.height / 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(page(), firstPage + 1);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(page(), firstPage + 1);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(page(), firstPage + 2);

    // Away from the edge paging stops; drop on Monday two weeks later.
    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('day-cell-1'))),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(page(), firstPage + 2);
    await gesture.up();
    await tester.pumpAndSettle();

    final update = calls.singleWhere((c) => c.method == 'updateCalendarEvent');
    final start = DateTime.fromMillisecondsSinceEpoch(
      (update.arguments as Map)['startMillis'] as int,
    );
    expect(
      DateTime(start.year, start.month, start.day),
      DateTime(monday.year, monday.month, monday.day + 14),
    );
  });

  testWidgets('long-pressing a read-only event shows no actions', (
    WidgetTester tester,
  ) async {
    _mockWritableAndReadOnlyCalendars(
      calendarChannel,
      eventCalendarId: 'holidays',
    );
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.longPress(find.byKey(const ValueKey('day-cell-event-1-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('event-actions-sheet')), findsNothing);
    expect(find.text('This calendar is read-only.'), findsOneWidget);
  });

  testWidgets('asks for non-repeating event delete confirmation', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('day-cell-event-1-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-event-button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Are you sure you want to delete this event?'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('cancel-delete-event-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('confirm-delete-event-button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('cancel-delete-event-button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('edit-event-bottom-sheet')),
      findsOneWidget,
    );
  });

  testWidgets('asks for repeating event delete scope', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('week_calendar/calendar'),
          (call) async {
            return switch (call.method) {
              'getAppSettings' => <String, Object?>{
                'weekStartDay': 'monday',
                'themePreference': 'light',
                'showEndTimeDisplay': false,
                'hasEnabledCalendarIds': false,
                'enabledCalendarIds': <String>[],
              },
              'saveAppSettings' => true,
              'hasCalendarPermission' => true,
              'requestCalendarPermission' => true,
              'getCalendars' => <Map<String, Object?>>[
                {
                  'id': 'google-primary',
                  'accountName': 'me@gmail.com',
                  'accountType': 'com.google',
                  'name': 'Personal',
                  'color': 0xFF2563EB,
                  'enabled': true,
                },
              ],
              'getCalendarEvents' => [_repeatingCalendarEventForCurrentWeek()],
              'deleteCalendarEvent' => true,
              _ => null,
            };
          },
        );

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('day-cell-event-1-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-event-button')));
    await tester.pumpAndSettle();

    expect(find.text('This event is a repeating event.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('delete-this-event-only-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('delete-future-events-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('cancel-delete-event-button')),
      findsOneWidget,
    );
  });

  testWidgets('opens a new event sheet from empty day-cell space', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final saturday = _startOfWeek(DateTime.now()).add(const Duration(days: 5));

    await tester.tap(find.byKey(const ValueKey('day-cell-empty-space-6')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('new-event-bottom-sheet')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('event-title-field')),
          )
          .controller
          ?.text,
      isEmpty,
    );
    expect(find.text('Title *'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(
            find.descendant(
              of: find.byKey(const ValueKey('event-start-date-field')),
              matching: find.byType(TextFormField),
            ),
          )
          .controller
          ?.text,
      _shortDateLabel(saturday),
    );
    expect(find.text('All day event'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('event-all-day-field')),
      ),
      isA<SwitchListTile>(),
    );
    expect(
      find.byKey(const ValueKey('event-start-time-field')),
      findsOneWidget,
    );
    expect(find.text('Start date *'), findsOneWidget);
    expect(find.byKey(const ValueKey('event-end-date-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('event-end-time-field')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('done-new-event-button')),
          )
          .onPressed,
      isNull,
    );
    for (final key in [
      'event-title-field',
      'event-location-field',
      'event-notes-field',
    ]) {
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(ValueKey(key)),
                matching: find.byType(TextField),
              ),
            )
            .textCapitalization,
        TextCapitalization.sentences,
        reason: key,
      );
    }

    await tester.enterText(
      find.byKey(const ValueKey('event-title-field')),
      'New provider event',
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('done-new-event-button')),
          )
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const ValueKey('done-new-event-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('new-event-bottom-sheet')), findsNothing);
    expect(find.text('Event saved'), findsOneWidget);
  });

  testWidgets('saves new events only to writable synced calendars', (
    WidgetTester tester,
  ) async {
    final calls = _mockWritableAndReadOnlyCalendars(calendarChannel);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('day-cell-empty-space-6')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('event-category-google-primary')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('event-category-holidays')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('event-title-field')),
      'Synced event',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('done-new-event-button')));
    await tester.pumpAndSettle();

    final create = calls.singleWhere(
      (call) => call.method == 'createCalendarEvent',
    );
    final arguments = create.arguments as Map<dynamic, dynamic>;
    expect(arguments['calendarId'], 'google-primary');
    expect(arguments['title'], 'Synced event');
    expect(find.text('Event saved'), findsOneWidget);
  });

  testWidgets('reorders the event calendar circles and remembers the order', (
    WidgetTester tester,
  ) async {
    final calls = <MethodCall>[];
    final defaultHandler = _defaultCalendarHandler();
    var savedOrder = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'getCalendars' => <Map<String, Object?>>[
              for (final (id, color) in [
                ('a', 0xFF2563EB),
                ('b', 0xFF16A34A),
                ('c', 0xFFDC2626),
              ])
                {
                  'id': id,
                  'accountName': 'me@gmail.com',
                  'accountType': 'com.google',
                  'name': 'Calendar $id',
                  'color': color,
                  'enabled': true,
                  'writable': true,
                },
            ],
            'getAppSettings' => <String, Object?>{
              'hasEnabledCalendarIds': false,
              'enabledCalendarIds': <String>[],
              'categoryOrder': savedOrder,
            },
            'saveAppSettings' => () {
              savedOrder = List<String>.from(
                (call.arguments as Map)['categoryOrder'] as List,
              );
              return true;
            }(),
            _ => await defaultHandler(call),
          };
        });

    Future<void> openNewEvent() async {
      await tester.tap(find.byKey(const ValueKey('day-cell-empty-space-6')));
      await tester.pumpAndSettle();
    }

    double x(String id) =>
        tester.getCenter(find.byKey(ValueKey('event-category-$id'))).dx;

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await openNewEvent();

    expect(x('a') < x('b') && x('b') < x('c'), isTrue);
    expect(
      find.byKey(const ValueKey('event-category-reorder-hint')),
      findsNothing,
    );

    // Long-press circle "c", drag it onto "a": the circles shake and c moves
    // to the front.
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('event-category-c'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('event-category-a'))),
    );
    await tester.pump();
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 300));

    expect(x('c') < x('a') && x('a') < x('b'), isTrue);
    expect(
      find.byKey(const ValueKey('event-category-reorder-hint')),
      findsOneWidget,
    );
    expect(savedOrder, ['c', 'a', 'b']);

    // Tapping a circle selects it and ends the shaking.
    await tester.tap(find.byKey(const ValueKey('event-category-b')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('event-category-reorder-hint')),
      findsNothing,
    );

    // A fresh app start loads the saved order; the first circle is the new
    // event default.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await openNewEvent();
    expect(x('c') < x('a') && x('a') < x('b'), isTrue);
    await tester.enterText(
      find.byKey(const ValueKey('event-title-field')),
      'Default calendar',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('done-new-event-button')));
    await tester.pumpAndSettle();
    final create = calls.lastWhere((c) => c.method == 'createCalendarEvent');
    expect((create.arguments as Map)['calendarId'], 'c');
  });

  testWidgets('edits an existing event and updates it in its calendar', (
    WidgetTester tester,
  ) async {
    final calls = _mockWritableAndReadOnlyCalendars(calendarChannel);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('day-cell-event-1-0')));
    await tester.pumpAndSettle();

    expect(find.text('Edit event'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('event-title-field')),
      'Renamed event',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('done-new-event-button')));
    await tester.pumpAndSettle();

    final update = calls.singleWhere(
      (call) => call.method == 'updateCalendarEvent',
    );
    final arguments = update.arguments as Map<dynamic, dynamic>;
    expect(arguments['eventId'], isNotNull);
    expect(arguments['calendarId'], 'google-primary');
    expect(arguments['title'], 'Renamed event');
    expect(calls.where((c) => c.method == 'createCalendarEvent'), isEmpty);
    expect(find.text('Event updated'), findsOneWidget);
  });

  testWidgets('events in read-only calendars open without edit actions', (
    WidgetTester tester,
  ) async {
    _mockWritableAndReadOnlyCalendars(
      calendarChannel,
      eventCalendarId: 'holidays',
    );
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('day-cell-event-1-0')));
    await tester.pumpAndSettle();

    expect(find.text('Event details'), findsOneWidget);
    expect(find.byKey(const ValueKey('done-new-event-button')), findsNothing);
    expect(find.byKey(const ValueKey('copy-event-button')), findsNothing);
    expect(find.byKey(const ValueKey('move-event-button')), findsNothing);
    expect(find.byKey(const ValueKey('delete-event-button')), findsNothing);
  });

  testWidgets('calendar colors show in lists, picker and inherited events', (
    WidgetTester tester,
  ) async {
    const personal = Color(0xFF2563EB);
    const holidays = Color(0xFF16A34A);
    final calls = _mockWritableAndReadOnlyCalendars(calendarChannel);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    Color? circleColor(Finder within) {
      final boxes = tester.widgetList<DecoratedBox>(
        find.descendant(of: within, matching: find.byType(DecoratedBox)),
      );
      for (final box in boxes) {
        final decoration = box.decoration;
        if (decoration is BoxDecoration &&
            decoration.shape == BoxShape.circle) {
          return decoration.color;
        }
      }
      return null;
    }

    // Each calendar keeps its own provider color in the Calendars sheet.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-calendars-item')));
    await tester.pumpAndSettle();
    expect(
      circleColor(find.byKey(const ValueKey('calendar-row-google-primary'))),
      personal,
    );
    expect(
      circleColor(find.byKey(const ValueKey('calendar-row-holidays'))),
      holidays,
    );
    await tester.tap(find.byKey(const ValueKey('calendars-done-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    // Event rows use the provider display color (event or calendar color).
    final eventColors = tester
        .widgetList<Container>(
          find.descendant(
            of: find.byKey(const ValueKey('day-cell-event-1-0')),
            matching: find.byType(Container),
          ),
        )
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .map((decoration) => decoration.color)
        .whereType<Color>()
        .toList();
    expect(eventColors, contains(personal));

    // The event calendar picker shows calendar colors; new events send no
    // color, so the provider gives them the calendar color.
    await tester.tap(find.byKey(const ValueKey('day-cell-empty-space-6')));
    await tester.pumpAndSettle();
    expect(
      circleColor(find.byKey(const ValueKey('event-category-google-primary'))),
      personal,
    );
    await tester.enterText(
      find.byKey(const ValueKey('event-title-field')),
      'Inherits color',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('done-new-event-button')));
    await tester.pumpAndSettle();
    final create = calls.singleWhere(
      (call) => call.method == 'createCalendarEvent',
    );
    expect((create.arguments as Map).containsKey('color'), isFalse);
  });

  testWidgets('opens and closes the settings side sheet', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-side-sheet')), findsOneWidget);
    expect(
      tester
          .widget<Material>(find.byKey(const ValueKey('settings-side-sheet')))
          .shape,
      isA<RoundedRectangleBorder>(),
    );
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('settings-jump-to-week-item')))
          .dy,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('settings-week-start-item')))
            .dy,
      ),
    );
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('settings-default-alert-item')))
          .dy,
      greaterThan(
        tester.getTopLeft(find.byKey(const ValueKey('settings-theme-item'))).dy,
      ),
    );
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byTooltip('Close settings'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-davx5-item')), findsNothing);
    expect(find.text('Calendars'), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-calendars-subtitle')),
          )
          .data,
      '1 selected',
    );
    expect(find.text('Week starts on'), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-week-start-subtitle')),
          )
          .data,
      'Monday',
    );
    expect(find.text('Theme'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('settings-theme-subtitle')))
          .data,
      'Light',
    );
    expect(find.text('End time display'), findsOneWidget);
    expect(find.text('Show week number in icon'), findsOneWidget);
    expect(
      tester
          .getTopLeft(
            find.byKey(const ValueKey('settings-week-number-icon-item')),
          )
          .dy,
      greaterThan(
        tester
            .getTopLeft(
              find.byKey(const ValueKey('settings-end-time-display-item')),
            )
            .dy,
      ),
    );
    expect(find.text('Default alert'), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-default-alert-subtitle')),
          )
          .data,
      '15 minutes before',
    );
    expect(find.text('Jump to week'), findsOneWidget);
    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey('settings-side-sheet')),
        matching: find.byType(ListView),
      ),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(find.text('About'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d+\.\d+\.\d+$')), findsOneWidget);

    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-side-sheet')), findsNothing);
  });

  testWidgets('closes settings side sheet on left-to-right swipe', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const ValueKey('settings-side-sheet')),
      const Offset(260, 0),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-side-sheet')), findsNothing);
  });

  testWidgets('settings pull to refresh syncs calendars after release', (
    WidgetTester tester,
  ) async {
    final calls = <MethodCall>[];
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          calls.add(call);
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('settings-calendars-item'))),
    );
    await gesture.moveBy(const Offset(0, 20));
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump();

    expect(calls.where((call) => call.method == 'vibrate').single.arguments, {
      'milliseconds': 1,
    });
    expect(calls.any((call) => call.method == 'requestCalendarSync'), isFalse);
    final eventLoadsBeforeRefresh = calls
        .where((call) => call.method == 'getCalendarEvents')
        .length;

    await gesture.up();
    await tester.pumpAndSettle();

    expect(calls.any((call) => call.method == 'requestCalendarSync'), isTrue);
    expect(
      calls.where((call) => call.method == 'getCalendarEvents').length,
      greaterThan(eventLoadsBeforeRefresh),
    );
    expect(
      tester
          .getSize(
            find.byKey(const ValueKey('settings-pull-refresh-indicator')),
          )
          .height,
      0,
    );
  });

  testWidgets('settings pull to refresh shows a square spinner while syncing', (
    WidgetTester tester,
  ) async {
    final sync = Completer<void>();
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'requestCalendarSync') {
            await sync.future;
            return null;
          }
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('settings-calendars-item'))),
    );
    await gesture.moveBy(const Offset(0, 20));
    await gesture.moveBy(const Offset(0, 60));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 300));

    final spinner = find.descendant(
      of: find.byKey(const ValueKey('settings-pull-refresh-indicator')),
      matching: find.byType(CircularProgressIndicator),
    );
    expect(tester.getSize(spinner), const Size(22, 22));
    expect(
      tester
          .getSize(
            find.byKey(const ValueKey('settings-pull-refresh-indicator')),
          )
          .height,
      greaterThan(0),
    );

    sync.complete();
    await tester.pumpAndSettle();
    expect(spinner, findsNothing);
  });

  testWidgets('settings pull to refresh cancels when dragged back up', (
    WidgetTester tester,
  ) async {
    final calls = <MethodCall>[];
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          calls.add(call);
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('settings-calendars-item'))),
    );
    await gesture.moveBy(const Offset(0, 20));
    await gesture.moveBy(const Offset(0, 60));
    await gesture.moveBy(const Offset(0, -60));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(calls.any((call) => call.method == 'requestCalendarSync'), isFalse);
    expect(find.byKey(const ValueKey('settings-side-sheet')), findsOneWidget);
  });

  testWidgets('shows birthdays on top of the day cell and day sheet', (
    WidgetTester tester,
  ) async {
    final today = DateTime.now();
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          return switch (call.method) {
            'getAppSettings' => <String, Object?>{'showBirthdays': true},
            'getBirthdays' => <Map<String, Object?>>[
              {
                'name': 'Ann Lee',
                'year': today.year - 21,
                'month': today.month,
                'day': today.day,
              },
              {
                'name': 'Bob Ray',
                'year': null,
                'month': today.month,
                'day': today.day,
              },
            ],
            _ => await defaultHandler(call),
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text("Ann Lee's 21st birthday"), findsOneWidget);
    expect(find.text("Bob Ray's birthday"), findsOneWidget);
    expect(find.byKey(const ValueKey('birthday-cake-icon')), findsNWidgets(2));
    expect(find.text('21'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('day-cell-heading-${today.weekday}')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('day-events-bottom-sheet')),
        matching: find.text("Ann Lee's 21st birthday"),
      ),
      findsOneWidget,
    );
  });

  testWidgets('birthday toggle turns off and alerts when loading fails', (
    WidgetTester tester,
  ) async {
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'getBirthdays') {
            throw PlatformException(
              code: 'NO_CARDDAV',
              message: 'No CardDAV contacts found.',
            );
          }
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const ValueKey('settings-birthdays-item'));
    await tester.scrollUntilVisible(
      toggle,
      100,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('settings-side-sheet')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('birthdays-error-dialog')),
      findsOneWidget,
    );
    expect(find.text('No CardDAV contacts found.'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
  });

  testWidgets('time pill grows with the time text instead of clipping', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    // Test font glyphs are fontSize (11) wide, so a clipped pill shrinks this.
    expect(
      tester.getSize(find.text('12:00')).width,
      greaterThanOrEqualTo(5 * 11),
    );

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('settings-end-time-display-item')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.text('12:00-13:00')).width,
      greaterThanOrEqualTo(11 * 11),
    );
  });

  testWidgets('birthdays show ordinals above events and count to overflow', (
    WidgetTester tester,
  ) async {
    final wednesday = _startOfWeek(DateTime.now()).add(const Duration(days: 2));
    Map<String, Object?> birthday(String name, int? age) => {
      'name': name,
      'year': age == null ? null : wednesday.year - age,
      'month': wednesday.month,
      'day': wednesday.day,
    };
    _mockBirthdays(calendarChannel, [
      birthday('A One', 1),
      birthday('B Two', 2),
      birthday('C Three', 3),
      birthday('D Eleven', 11),
      birthday('E Twelve', 12),
      birthday('F Thirteen', 13),
      birthday('G TwentyTwo', 22),
      birthday('H TwentyThree', 23),
      birthday('I Hundred', 101),
      birthday('J Thousand', 1000),
      birthday('K NoYear', null),
      birthday('L Unborn', 0),
      birthday('M Future', -5),
    ]);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final cell = find.byKey(const ValueKey('day-cell-3'));
    expect(
      find.descendant(
        of: cell,
        matching: find.byKey(const ValueKey('day-cell-gradient-3')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cell, matching: find.text("A One's 1st birthday")),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('day-cell-heading-3')));
    await tester.pumpAndSettle();

    final sheet = find.byKey(const ValueKey('day-events-bottom-sheet'));
    for (final label in [
      "A One's 1st birthday",
      "B Two's 2nd birthday",
      "C Three's 3rd birthday",
      "D Eleven's 11th birthday",
      "E Twelve's 12th birthday",
      "F Thirteen's 13th birthday",
      "G TwentyTwo's 22nd birthday",
      "H TwentyThree's 23rd birthday",
      "I Hundred's 101st birthday",
      "J Thousand's 1000th birthday",
      "K NoYear's birthday",
    ]) {
      expect(
        find.descendant(of: sheet, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(find.textContaining('Unborn'), findsNothing);
    expect(find.textContaining('Future'), findsNothing);
    // Age is drawn inside the cake for up to 3 digits only.
    expect(find.descendant(of: sheet, matching: find.text('101')), findsOne);
    expect(
      find.descendant(of: sheet, matching: find.text('1000')),
      findsNothing,
    );
    expect(
      tester.getTopLeft(find.text("K NoYear's birthday").last).dy,
      lessThan(tester.getTopLeft(find.text('Provider lunch event').last).dy),
    );
  });

  testWidgets('Feb 29 birthdays show on Feb 28 in non-leap years', (
    WidgetTester tester,
  ) async {
    final now = DateTime.now();
    var targetYear = now.month > 2 || (now.month == 2 && now.day > 28)
        ? now.year + 1
        : now.year;
    while (DateTime(targetYear, 2, 29).month == 2) {
      targetYear++;
    }
    final feb28 = DateTime(targetYear, 2, 28);
    _mockBirthdays(calendarChannel, [
      {'name': 'Leap Kid', 'year': 2000, 'month': 2, 'day': 29},
    ]);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-jump-to-week-item')));
    await tester.pumpAndSettle();
    final monthsAhead = (targetYear - now.year) * 12 + 2 - now.month;
    for (var i = 0; i < monthsAhead; i++) {
      await tester.tap(find.byKey(const ValueKey('week-picker-next-month')));
      await tester.pumpAndSettle();
    }
    await tester.tap(
      find.byKey(ValueKey('week-picker-week-${_dateKey(_startOfWeek(feb28))}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('week-picker-select-button')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(ValueKey('day-cell-${feb28.weekday}')),
        matching: find.text("Leap Kid's ${targetYear - 2000}th birthday"),
      ),
      findsOneWidget,
    );
  });

  testWidgets('birthday toggle loads, saves, refreshes and turns off', (
    WidgetTester tester,
  ) async {
    final calls = <MethodCall>[];
    final today = DateTime.now();
    _mockBirthdays(calendarChannel, [
      {
        'name': 'Ann Lee',
        'year': today.year - 30,
        'month': today.month,
        'day': today.day,
      },
    ], calls: calls);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(calls.any((call) => call.method == 'getBirthdays'), isFalse);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('settings-birthdays-item'));
    final settingsList = find.descendant(
      of: find.byKey(const ValueKey('settings-side-sheet')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(toggle, 100, scrollable: settingsList);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    expect(_lastSavedSettings(calls)['showBirthdays'], isTrue);

    // Pull to refresh reloads birthdays too; it only arms at the very top.
    tester.state<ScrollableState>(settingsList).position.jumpTo(0);
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('settings-calendars-item'))),
    );
    await gesture.moveBy(const Offset(0, 20));
    await gesture.moveBy(const Offset(0, 60));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'getBirthdays'), hasLength(2));

    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();
    expect(find.text("Ann Lee's 30th birthday"), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(toggle, 100, scrollable: settingsList);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(_lastSavedSettings(calls)['showBirthdays'], isFalse);
    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();
    expect(find.text("Ann Lee's 30th birthday"), findsNothing);
  });

  testWidgets('show tasks loads due tasks into the week and ticks them off', (
    WidgetTester tester,
  ) async {
    final calls = <MethodCall>[];
    final monday = _startOfWeek(DateTime.now());
    final tuesday = monday.add(const Duration(days: 1));
    final defaultHandler = _defaultCalendarHandler();
    var failUpdate = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'getTasks':
              return [
                {
                  'id': '7',
                  'authority': 'org.tasks.opentasks',
                  'title': 'Call plumber',
                  'dueMillis': monday
                      .add(const Duration(hours: 10))
                      .millisecondsSinceEpoch,
                  'allDay': false,
                  'completed': false,
                  'color': 0xFFE11D48,
                },
                {
                  'id': '8',
                  'authority': 'org.tasks.opentasks',
                  'title': 'Pay rent',
                  // All-day dues are UTC midnight of the due date.
                  'dueMillis': DateTime.utc(
                    tuesday.year,
                    tuesday.month,
                    tuesday.day,
                  ).millisecondsSinceEpoch,
                  'allDay': true,
                  'completed': true,
                  'color': null,
                },
              ];
            case 'setTaskCompleted':
              if (failUpdate) {
                throw PlatformException(code: 'TASK_UPDATE_FAILED');
              }
              return true;
          }
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(calls.any((call) => call.method == 'getTasks'), isFalse);
    expect(find.text('Call plumber'), findsNothing);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('settings-tasks-item'));
    await tester.scrollUntilVisible(
      toggle,
      100,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('settings-side-sheet')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    expect(_lastSavedSettings(calls)['showTasks'], isTrue);
    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    // Tasks sit above events on their due date, with time and state.
    final mondayTask = find.byKey(const ValueKey('day-cell-task-1-0'));
    expect(
      find.descendant(of: mondayTask, matching: find.text('Call plumber')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: mondayTask, matching: find.text('10:00')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: mondayTask,
        matching: find.byKey(const ValueKey('task-open-icon')),
      ),
      findsOneWidget,
    );
    final tuesdayTask = find.byKey(const ValueKey('day-cell-task-2-0'));
    expect(
      find.descendant(of: tuesdayTask, matching: find.text('Pay rent')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: tuesdayTask,
        matching: find.byKey(const ValueKey('task-completed-icon')),
      ),
      findsOneWidget,
    );
    expect(
      tester.getRect(mondayTask).top,
      lessThan(
        tester.getRect(find.byKey(const ValueKey('day-cell-event-1-0'))).top,
      ),
    );

    // Tapping ticks it off in the task app.
    await tester.tap(mondayTask);
    await tester.pumpAndSettle();
    final update = calls.lastWhere((c) => c.method == 'setTaskCompleted');
    expect(update.arguments, {
      'authority': 'org.tasks.opentasks',
      'id': '7',
      'completed': true,
    });
    expect(
      find.descendant(
        of: mondayTask,
        matching: find.byKey(const ValueKey('task-completed-icon')),
      ),
      findsOneWidget,
    );

    // A failed write is rolled back and reported.
    failUpdate = true;
    await tester.tap(mondayTask);
    await tester.pumpAndSettle();
    expect(find.text('Task could not be updated.'), findsOneWidget);
    expect(
      find.descendant(
        of: mondayTask,
        matching: find.byKey(const ValueKey('task-completed-icon')),
      ),
      findsOneWidget,
    );
    failUpdate = false;

    // The day sheet lists tasks too and ticks them off.
    await tester.tap(find.byKey(const ValueKey('day-cell-heading-2')));
    await tester.pumpAndSettle();
    final sheetTask = find.byKey(const ValueKey('day-events-task-0'));
    expect(
      find.descendant(of: sheetTask, matching: find.text('Pay rent')),
      findsOneWidget,
    );
    await tester.tap(sheetTask);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: sheetTask,
        matching: find.byKey(const ValueKey('task-open-icon')),
      ),
      findsOneWidget,
    );
    expect(
      (calls.lastWhere((c) => c.method == 'setTaskCompleted').arguments
          as Map)['completed'],
      isFalse,
    );
  });

  testWidgets('show tasks turns off and alerts when no task app exists', (
    WidgetTester tester,
  ) async {
    final calls = <MethodCall>[];
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          calls.add(call);
          if (call.method == 'getTasks') {
            throw PlatformException(
              code: 'NO_TASK_APP',
              message: 'No task app found.',
            );
          }
          if (call.method == 'getAppSettings') {
            return <String, Object?>{'showTasks': true};
          }
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    // Saved "on" setting that fails at startup is switched off with an alert.
    expect(find.byKey(const ValueKey('tasks-error-dialog')), findsOneWidget);
    expect(find.text('No task app found.'), findsOneWidget);
    expect(_lastSavedSettings(calls)['showTasks'], isFalse);
  });

  testWidgets('saved birthday setting that fails on startup is turned off', (
    WidgetTester tester,
  ) async {
    final calls = <MethodCall>[];
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'getAppSettings' => <String, Object?>{'showBirthdays': true},
            'getBirthdays' => throw PlatformException(
              code: 'PERMISSION_DENIED',
              message: 'Contacts permission is required to show birthdays.',
            ),
            _ => await defaultHandler(call),
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(
      find.text('Contacts permission is required to show birthdays.'),
      findsOneWidget,
    );
    expect(_lastSavedSettings(calls)['showBirthdays'], isFalse);
  });

  testWidgets(
    'calendar selection filters events and syncs newly selected calendars',
    (WidgetTester tester) async {
      // Regression test for GitHub issue #1.
      final calls = <MethodCall>[];
      final defaultHandler = _defaultCalendarHandler();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(calendarChannel, (call) async {
            calls.add(call);
            return switch (call.method) {
              'getCalendars' => <Map<String, Object?>>[
                {
                  'id': 'google-primary',
                  'accountName': 'me@gmail.com',
                  'accountType': 'com.google',
                  'name': 'Personal',
                  'color': 0xFF2563EB,
                  'enabled': true,
                },
                {
                  'id': 'google-work',
                  'accountName': 'me@gmail.com',
                  'accountType': 'com.google',
                  'name': 'Work',
                  'color': 0xFF16A34A,
                  'enabled': false,
                },
              ],
              'getCalendarEvents' => [
                ...(await defaultHandler(call) as List),
                {
                  ..._mockCalendarEventsForCurrentWeek().first,
                  'id': 'work-event',
                  'calendarId': 'google-work',
                  'title': 'Work calendar event',
                },
              ],
              _ => await defaultHandler(call),
            };
          });

      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      expect(find.text('Provider lunch event'), findsOneWidget);
      expect(find.text('Work calendar event'), findsNothing);

      Future<void> toggleCalendar(String id) async {
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('settings-calendars-item')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('calendar-switch-$id')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('calendars-done-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Close settings'));
        await tester.pumpAndSettle();
      }

      await toggleCalendar('google-work');

      expect(find.text('Work calendar event'), findsOneWidget);
      expect(
        calls
            .where((call) => call.method == 'requestCalendarSync')
            .single
            .arguments,
        {
          'calendarIds': ['google-work'],
        },
      );

      await toggleCalendar('google-primary');

      expect(find.text('Provider lunch event'), findsNothing);
      expect(find.text('Work calendar event'), findsOneWidget);
      // Deselecting never asks Android to sync.
      expect(
        calls.where((call) => call.method == 'requestCalendarSync'),
        hasLength(1),
      );
    },
  );

  testWidgets('text size setting scales grid text and is saved', (
    WidgetTester tester,
  ) async {
    final calls = <MethodCall>[];
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          calls.add(call);
          return defaultHandler(call);
        });
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    double gridScale() =>
        MediaQuery.textScalerOf(
          tester.element(find.byKey(const ValueKey('day-cell-1'))),
        ).scale(14) /
        14;

    expect(gridScale(), 1);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-text-size-subtitle')),
          )
          .data,
      'Default',
    );
    await tester.tap(find.byKey(const ValueKey('settings-text-size-item')));
    await tester.pumpAndSettle();
    for (final name in ['small', 'normal', 'large', 'extraLarge']) {
      expect(find.byKey(ValueKey('text-size-$name-option')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('text-size-large-option')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-text-size-subtitle')),
          )
          .data,
      'Large',
    );
    expect(_lastSavedSettings(calls)['textSize'], 'large');

    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();
    expect(gridScale(), closeTo(1.15, 0.001));

    await tester.tap(find.byKey(const ValueKey('day-cell-heading-1')));
    await tester.pumpAndSettle();
    expect(
      MediaQuery.textScalerOf(
            tester.element(find.byKey(const ValueKey('day-events-title'))),
          ).scale(14) /
          14,
      closeTo(1.15, 0.001),
    );
  });

  testWidgets('saved text size loads and stays within limits', (
    WidgetTester tester,
  ) async {
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'getAppSettings') {
            return <String, Object?>{'textSize': 'extraLarge'};
          }
          return defaultHandler(call);
        });
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    // System 2.0 x Extra large 1.3 = 2.6, capped at the 1.6 maximum.
    expect(
      MediaQuery.textScalerOf(
            tester.element(find.byKey(const ValueKey('day-cell-1'))),
          ).scale(14) /
          14,
      closeTo(1.6, 0.001),
    );
  });

  testWidgets('week layout setting switches between columns and rows', (
    WidgetTester tester,
  ) async {
    final calls = <MethodCall>[];
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          calls.add(call);
          return defaultHandler(call);
        });
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    Rect cell(int weekday) =>
        tester.getRect(find.byKey(ValueKey('day-cell-$weekday')));

    // Default: Thursday sits in the right column next to Monday.
    expect(
      cell(DateTime.thursday).left,
      greaterThan(cell(DateTime.monday).left),
    );
    expect(find.text('Monday'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-week-layout-subtitle')),
          )
          .data,
      'Two columns',
    );
    await tester.tap(find.byKey(const ValueKey('settings-week-layout-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('week-layout-rows-option')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-week-layout-subtitle')),
          )
          .data,
      'Rows',
    );
    expect(_lastSavedSettings(calls)['weekLayout'], 'rows');
    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    // Rows: every day is full width, stacked Monday..Sunday top to bottom.
    final order = [
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
      DateTime.saturday,
      DateTime.sunday,
    ];
    for (var i = 0; i < order.length; i++) {
      expect(cell(order[i]).left, cell(DateTime.monday).left);
      expect(cell(order[i]).width, cell(DateTime.monday).width);
      if (i > 0) {
        expect(cell(order[i]).top, greaterThan(cell(order[i - 1]).top));
      }
    }
    expect(find.text('Mon'), findsOneWidget);
    expect(find.text('Monday'), findsNothing);

    // Heading sits left of the items in rows.
    final heading = tester.getRect(
      find.byKey(const ValueKey('day-cell-heading-1')),
    );
    final firstItem = tester.getRect(
      find.byKey(const ValueKey('day-cell-event-1-0')),
    );
    expect(firstItem.left, greaterThan(heading.right));

    // Taps keep working in rows.
    await tester.tap(find.byKey(const ValueKey('day-cell-event-1-0')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('edit-event-bottom-sheet')),
      findsOneWidget,
    );
  });

  testWidgets('saved rows layout follows Sunday start and large text', (
    WidgetTester tester,
  ) async {
    // Short landscape-sized surface: rows are at their smallest here.
    tester.view.physicalSize = const Size(800, 600);
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'getAppSettings') {
            return <String, Object?>{
              'weekLayout': 'rows',
              'weekStartDay': 'sunday',
              'textSize': 'extraLarge',
            };
          }
          return defaultHandler(call);
        });
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    double top(int weekday) =>
        tester.getRect(find.byKey(ValueKey('day-cell-$weekday'))).top;
    expect(top(DateTime.sunday), lessThan(top(DateTime.monday)));
    expect(top(DateTime.friday), lessThan(top(DateTime.saturday)));
    // Extra large text in short rows must not overflow (would throw).
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings jump to week opens picker and closes settings', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final targetWeekStart = _startOfWeek(
      DateTime.now(),
    ).add(const Duration(days: 7));
    final targetWeekNumber = _isoWeekNumber(targetWeekStart);
    final targetWeekYear = _isoWeekYear(targetWeekStart);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-jump-to-week-item')));
    await tester.pumpAndSettle();

    expect(find.text('Select week'), findsOneWidget);

    await tester.tap(
      find.byKey(ValueKey('week-picker-week-${_dateKey(targetWeekStart)}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('week-picker-select-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-side-sheet')), findsNothing);
    expect(
      find.text('Week $targetWeekNumber, $targetWeekYear'),
      findsOneWidget,
    );
  });

  testWidgets('loads saved settings on startup', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          return switch (call.method) {
            'getAppSettings' => <String, Object?>{
              'weekStartDay': 'sunday',
              'themePreference': 'dark',
              'showEndTimeDisplay': true,
              'showWeekNumberInIcon': true,
              'hasEnabledCalendarIds': true,
              'enabledCalendarIds': <String>['google-primary'],
            },
            'saveAppSettings' => true,
            'isDavx5Installed' => false,
            'hasCalendarPermission' => true,
            'requestCalendarPermission' => true,
            'getCalendars' => <Map<String, Object?>>[
              {
                'id': 'google-primary',
                'accountName': 'me@gmail.com',
                'accountType': 'com.google',
                'name': 'Personal',
                'color': 0xFF2563EB,
                'enabled': true,
              },
            ],
            'getCalendarEvents' => _mockCalendarEventsForRequestedWeek(
              call.arguments,
            ),
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final sundayTopLeft = tester.getTopLeft(
      find.byKey(const ValueKey('day-cell-7')),
    );
    final mondayTopLeft = tester.getTopLeft(
      find.byKey(const ValueKey('day-cell-1')),
    );

    expect(sundayTopLeft.dy, lessThan(mondayTopLeft.dy));
    expect(
      Theme.of(tester.element(find.byType(Scaffold))).brightness,
      Brightness.dark,
    );
    expect(find.text('09:00-10:00'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-week-start-subtitle')),
          )
          .data,
      'Sunday',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('settings-theme-subtitle')))
          .data,
      'Dark',
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const ValueKey('settings-end-time-display-item')),
          )
          .value,
      isTrue,
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const ValueKey('settings-week-number-icon-item')),
          )
          .value,
      isTrue,
    );
  });

  testWidgets('saves changed settings', (WidgetTester tester) async {
    final savedPayloads = <Map<dynamic, dynamic>>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'saveAppSettings') {
            savedPayloads.add(Map<dynamic, dynamic>.of(call.arguments as Map));
            return true;
          }

          return switch (call.method) {
            'getAppSettings' => <String, Object?>{
              'weekStartDay': 'monday',
              'themePreference': 'light',
              'showEndTimeDisplay': false,
              'hasEnabledCalendarIds': false,
              'enabledCalendarIds': <String>[],
            },
            'isDavx5Installed' => false,
            'hasCalendarPermission' => true,
            'requestCalendarPermission' => true,
            'getCalendars' => <Map<String, Object?>>[
              {
                'id': 'google-primary',
                'accountName': 'me@gmail.com',
                'accountType': 'com.google',
                'name': 'Personal',
                'color': 0xFF2563EB,
                'enabled': true,
              },
            ],
            'getCalendarEvents' => _mockCalendarEventsForCurrentWeek(),
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-week-start-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('week-start-sunday-option')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('week-start-done-button')));
    await tester.pumpAndSettle();

    expect(
      savedPayloads.any((payload) => payload['weekStartDay'] == 'sunday'),
      isTrue,
    );
  });

  testWidgets('syncs launcher icon when week number setting changes', (
    WidgetTester tester,
  ) async {
    final requestedIconNames = <String?>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'setLauncherIcon') {
            requestedIconNames.add(
              (call.arguments as Map<dynamic, dynamic>)['iconName'] as String?,
            );
            return true;
          }

          return switch (call.method) {
            'getAppSettings' => <String, Object?>{
              'weekStartDay': 'monday',
              'themePreference': 'light',
              'showEndTimeDisplay': false,
              'showWeekNumberInIcon': false,
              'hasEnabledCalendarIds': false,
              'enabledCalendarIds': <String>[],
            },
            'saveAppSettings' => true,
            'isDavx5Installed' => false,
            'hasCalendarPermission' => true,
            'requestCalendarPermission' => true,
            'getCalendars' => <Map<String, Object?>>[
              {
                'id': 'google-primary',
                'accountName': 'me@gmail.com',
                'accountType': 'com.google',
                'name': 'Personal',
                'color': 0xFF2563EB,
                'enabled': true,
              },
            ],
            'getCalendarEvents' => _mockCalendarEventsForCurrentWeek(),
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(requestedIconNames, contains(null));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('settings-week-number-icon-item')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('settings-week-number-icon-item')),
    );
    await tester.pumpAndSettle();

    final weekNumber = _isoWeekNumber(DateTime.now()).clamp(1, 53);
    expect(requestedIconNames, contains('icon_$weekNumber'));

    await tester.tap(
      find.byKey(const ValueKey('settings-week-number-icon-item')),
    );
    await tester.pumpAndSettle();

    expect(requestedIconNames.last, isNull);
  });

  testWidgets('keeps launcher icon on current week when swiping weeks', (
    WidgetTester tester,
  ) async {
    final requestedIconNames = <String?>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'setLauncherIcon') {
            requestedIconNames.add(
              (call.arguments as Map<dynamic, dynamic>)['iconName'] as String?,
            );
            return true;
          }

          return switch (call.method) {
            'getAppSettings' => <String, Object?>{
              'weekStartDay': 'monday',
              'themePreference': 'light',
              'showEndTimeDisplay': false,
              'showWeekNumberInIcon': true,
              'hasEnabledCalendarIds': false,
              'enabledCalendarIds': <String>[],
            },
            'saveAppSettings' => true,
            'isDavx5Installed' => false,
            'hasCalendarPermission' => true,
            'requestCalendarPermission' => true,
            'getCalendars' => <Map<String, Object?>>[
              {
                'id': 'google-primary',
                'accountName': 'me@gmail.com',
                'accountType': 'com.google',
                'name': 'Personal',
                'color': 0xFF2563EB,
                'enabled': true,
              },
            ],
            'getCalendarEvents' => _mockCalendarEventsForCurrentWeek(),
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final currentWeekNumber = _isoWeekNumber(DateTime.now()).clamp(1, 53);
    expect(requestedIconNames, contains('icon_$currentWeekNumber'));
    requestedIconNames.clear();

    final nextWeek = DateTime.now().add(const Duration(days: 7));
    final nextWeekNumber = _isoWeekNumber(nextWeek);
    final nextWeekYear = _isoWeekYear(nextWeek);

    await tester.drag(
      find.byKey(const ValueKey('week-page-view')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();

    expect(find.text('Week $nextWeekNumber, $nextWeekYear'), findsOneWidget);
    expect(requestedIconNames, isEmpty);
  });

  testWidgets('shows calendar selection bottom sheet grouped by account', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-calendars-item')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('calendars-bottom-sheet')),
      findsOneWidget,
    );
    expect(find.text('me@gmail.com · Google'), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget);
    expect(
      tester
          .widget<Switch>(
            find.byKey(const ValueKey('calendar-switch-google-primary')),
          )
          .value,
      isTrue,
    );

    await tester.tap(
      find.byKey(const ValueKey('calendar-switch-google-primary')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('calendars-done-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('calendars-bottom-sheet')), findsNothing);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-calendars-subtitle')),
          )
          .data,
      '0 selected',
    );
  });

  testWidgets('shows CalendarContract calendars in calendar bottom sheet', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          return switch (call.method) {
            'isDavx5Installed' => true,
            'hasCalendarPermission' => true,
            'requestCalendarPermission' => true,
            'getCalendars' => <Map<String, Object?>>[
              {
                'id': '10',
                'accountName': 'me@gmail.com',
                'accountType': 'com.google',
                'name': 'Personal',
                'color': 0xFF2563EB,
                'enabled': true,
              },
              {
                'id': '11',
                'accountName': 'Samsung account',
                'accountType': 'com.samsung.android.calendar',
                'name': 'Phone',
                'color': 0xFFDB2777,
                'enabled': false,
              },
              {
                'id': '20',
                'accountName': 'work@example.com',
                'accountType': 'com.microsoft.office.outlook',
                'name': 'Work',
                'color': 0xFF16A34A,
                'enabled': true,
              },
              {
                'id': '30',
                'accountName': 'caldav@example.com',
                'accountType': 'at.bitfire.davdroid',
                'name': 'DAV',
                'color': 0xFFEA580C,
                'enabled': true,
              },
            ],
            'getCalendarEvents' => _mockCalendarEventsForCurrentWeek(),
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-calendars-subtitle')),
          )
          .data,
      '3 selected',
    );

    await tester.tap(find.byKey(const ValueKey('settings-calendars-item')));
    await tester.pumpAndSettle();

    expect(find.text('me@gmail.com · Google'), findsOneWidget);
    expect(find.text('Samsung account · Samsung'), findsOneWidget);
    expect(find.text('work@example.com · Outlook'), findsOneWidget);
    expect(find.text('caldav@example.com · DAVx5'), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget);
    expect(find.text('Phone'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);
    expect(find.text('DAV'), findsOneWidget);
    expect(find.text('Personal CalDAV'), findsNothing);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-calendars-subtitle')),
          )
          .data,
      '3 selected',
    );
    expect(
      tester
          .widget<Switch>(find.byKey(const ValueKey('calendar-switch-11')))
          .value,
      isFalse,
    );
  });

  testWidgets('blocks the app when no supported calendar provider is detected', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          return switch (call.method) {
            'isDavx5Installed' => false,
            'hasCalendarPermission' => true,
            'requestCalendarPermission' => true,
            'getCalendars' => <Map<String, Object?>>[
              {
                'id': 'local-calendar',
                'accountName': 'Local calendar',
                'accountType': 'LOCAL',
                'name': 'Local',
                'color': 0xFF475569,
                'enabled': true,
              },
            ],
            'getCalendarEvents' => <Map<String, Object?>>[],
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('no-calendar-provider-dialog')),
      findsOneWidget,
    );
    expect(
      find.text(
        'No CalDAV found. Setup an account via Google-, Samsung-, Outlook/Exchange sync apps, or DAVx5 configured to continue.',
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('retry-calendar-provider-button')),
      findsOneWidget,
    );
  });

  testWidgets('blocks the app when calendar permission is denied', (
    WidgetTester tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          return switch (call.method) {
            'getAppSettings' => <String, Object?>{
              'weekStartDay': 'monday',
              'themePreference': 'light',
              'showEndTimeDisplay': false,
              'hasEnabledCalendarIds': false,
              'enabledCalendarIds': <String>[],
            },
            'saveAppSettings' => true,
            'hasCalendarPermission' => false,
            'requestCalendarPermission' => false,
            _ => null,
          };
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('calendar-permission-dialog')),
      findsOneWidget,
    );
    expect(find.text('Calendar permission required'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('retry-calendar-permission-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('no-calendar-provider-dialog')),
      findsNothing,
    );
  });

  testWidgets('Calendar type relabels day cells with the 13-month calendar', (
    WidgetTester tester,
  ) async {
    final savedSettings = <Map<dynamic, dynamic>>[];
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'saveAppSettings') {
            savedSettings.add(call.arguments as Map<dynamic, dynamic>);
          }
          return defaultHandler(call);
        });

    // Independent 13-month fixed labels: 28-day months with Sol after June;
    // Leap Day after June 28 in leap years, Year Day on the last day.
    String fixedLabel(DateTime date) {
      const names = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Sol',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final isLeap = DateTime(date.year, 2, 29).month == 2;
      var dayOfYear =
          DateTime.utc(
            date.year,
            date.month,
            date.day,
          ).difference(DateTime.utc(date.year)).inDays +
          1;
      if (isLeap && dayOfYear == 169) return 'Leap Day';
      if (isLeap && dayOfYear > 169) dayOfYear--;
      if (dayOfYear == 365) return 'Year Day';
      return '${names[(dayOfYear - 1) ~/ 28]} ${(dayOfYear - 1) % 28 + 1}';
    }

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final days = [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];
    Finder dateIn(DateTime day, String label) => find.descendant(
      of: find.byKey(ValueKey('day-cell-heading-${day.weekday}')),
      matching: find.text(label),
    );
    // Gregorian by default.
    for (final day in days) {
      expect(dateIn(day, '${_shortMonth(day)} ${day.day}'), findsOneWidget);
    }

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('settings-calendar-type-dropdown')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('13-month fixed').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    for (final day in days) {
      expect(dateIn(day, fixedLabel(day)), findsOneWidget);
    }
    // Week numbers keep the locale rules.
    expect(find.textContaining('Week '), findsWidgets);
    expect(savedSettings.last['calendarSystem'], 'fixed13');

    // The week picker pages through 13-month fixed months (conversions are
    // unit tested in calendar_systems_test.dart).
    await tester.tap(find.byKey(const ValueKey('week-title-button')));
    await tester.pumpAndSettle();
    final monthStart = monthStartOf(now, CalendarSystem.fixed13);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('week-picker-month-title')))
          .data,
      monthTitle(now, CalendarSystem.fixed13),
    );
    Finder pickerDay(DateTime day, String label) => find.descendant(
      of: find.byKey(ValueKey('week-picker-day-${_dateKey(day)}')),
      matching: find.text(label),
    );
    expect(pickerDay(monthStart, '1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('week-picker-next-month')));
    await tester.pumpAndSettle();
    final nextMonth = addMonths(monthStart, 1, CalendarSystem.fixed13);
    expect(nextMonth.difference(monthStart).inDays, inInclusiveRange(28, 29));
    expect(pickerDay(nextMonth, '1'), findsOneWidget);
  });

  testWidgets('Year Day setting only shows for the 13-month calendar', (
    WidgetTester tester,
  ) async {
    final savedSettings = <Map<dynamic, dynamic>>[];
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'saveAppSettings') {
            savedSettings.add(call.arguments as Map<dynamic, dynamic>);
          }
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final yearDayItem = find.byKey(const ValueKey('settings-year-day-item'));
    expect(yearDayItem, findsNothing);

    Future<void> pickCalendarType(String label) async {
      await tester.tap(
        find.byKey(const ValueKey('settings-calendar-type-dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await pickCalendarType('13-month fixed');
    // The variant is not its own Calendar type.
    expect(find.text('Spring Equinox Calendar'), findsNothing);
    expect(yearDayItem, findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-year-day-subtitle')),
          )
          .data,
      'International Fixed Calendar',
    );

    await tester.tap(yearDayItem);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('year-day-springEquinox-option')),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-year-day-subtitle')),
          )
          .data,
      'Spring Equinox Calendar',
    );
    expect(savedSettings.last['calendarSystem'], 'fixed13');
    expect(savedSettings.last['fixed13Variant'], 'springEquinox');

    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    for (var i = 0; i < 7; i++) {
      final day = DateTime(monday.year, monday.month, monday.day + i);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('day-cell-heading-${day.weekday}')),
          matching: find.text(
            shortDateLabel(day, CalendarSystem.fixed13Equinox),
          ),
        ),
        findsOneWidget,
      );
    }

    // Other calendar types hide the setting but keep the choice.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await pickCalendarType('Gregorian');
    expect(yearDayItem, findsNothing);
    expect(savedSettings.last['fixed13Variant'], 'springEquinox');
  });

  testWidgets('margins, 2-line event names and note icon settings', (
    WidgetTester tester,
  ) async {
    const longTitle =
        'Quarterly planning with the whole team and invited guests';
    final savedSettings = <Map<dynamic, dynamic>>[];
    final defaultHandler = _defaultCalendarHandler();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          if (call.method == 'saveAppSettings') {
            savedSettings.add(call.arguments as Map<dynamic, dynamic>);
          }
          if (call.method == 'getCalendarEvents') {
            final events = _allDayAndTimedEventsForCurrentWeek();
            return [
              {...events[0], 'title': longTitle, 'notes': 'Bring slides'},
              events[1],
            ];
          }
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    Text titleText() => tester.widget<Text>(find.text(longTitle));
    final noteIcon = find.byKey(const ValueKey('event-note-icon'));
    final mondayCell = find.byKey(const ValueKey('day-cell-1'));

    // Defaults: one-line names, no note icon, normal margins.
    expect(titleText().maxLines, 1);
    expect(noteIcon, findsNothing);
    expect(
      tester.widget<Container>(mondayCell).margin,
      const EdgeInsets.all(6),
    );

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-margins-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compact').last);
    await tester.pumpAndSettle();
    for (final key in [
      'settings-two-line-event-names-item',
      'settings-note-icon-item',
    ]) {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    expect(titleText().maxLines, 2);
    // The wrapped title is taller than the time pill: the pill sits at the
    // top, not centered.
    expect(
      tester.getCenter(find.text('08:00')).dy,
      lessThan(tester.getCenter(find.text(longTitle)).dy - 1),
    );
    // Only the event with notes shows the icon.
    expect(noteIcon, findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('day-cell-event-1-1')),
        matching: noteIcon,
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<Container>(mondayCell).margin,
      const EdgeInsets.all(3),
    );
    expect(savedSettings.last['margins'], 'compact');
    expect(savedSettings.last['twoLineEventNames'], isTrue);
    expect(savedSettings.last['showNoteIcon'], isTrue);

    // Large adds space inside days only; margins between days stay normal.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-margins-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Large').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    final largeCell = tester.widget<Container>(mondayCell);
    expect(largeCell.margin, const EdgeInsets.all(6));
    expect(largeCell.padding, const EdgeInsets.all(18));
    expect(savedSettings.last['margins'], 'large');
  });

  testWidgets('ICS subscriptions can be added, recolored and removed', (
    WidgetTester tester,
  ) async {
    final defaultHandler = _defaultCalendarHandler();
    final subscriptions = <Map<String, Object?>>[
      {
        'id': 'ics-1',
        'name': 'Holidays',
        'url': 'https://example.com/holidays.ics',
        'color': 0xFF16A34A,
      },
    ];
    final calls = <MethodCall>[];
    Set<Object?>? savedCalendarIds;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(calendarChannel, (call) async {
          switch (call.method) {
            case 'getIcsSubscriptions':
              return subscriptions;
            case 'subscribeIcs':
              calls.add(call);
              final url = (call.arguments as Map)['url'] as String;
              if (url.contains('bad')) {
                throw PlatformException(
                  code: 'ICS_FAILED',
                  message: 'This URL does not return an iCalendar (ICS) file.',
                );
              }
              subscriptions.add({
                'id': 'ics-2',
                'name': 'Team',
                'url': url,
                'color': (call.arguments as Map)['color'],
              });
              return 'ics-2';
            case 'setIcsColor':
            case 'unsubscribeIcs':
              calls.add(call);
              if (call.method == 'unsubscribeIcs') {
                subscriptions.removeWhere(
                  (row) => row['id'] == (call.arguments as Map)['id'],
                );
              }
              return null;
            case 'saveAppSettings':
              savedCalendarIds = Set.of(
                (call.arguments as Map)['enabledCalendarIds'] as List,
              );
              return true;
          }
          return defaultHandler(call);
        });

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-subscriptions-item')));
    await tester.pumpAndSettle();

    expect(find.text('Holidays'), findsOneWidget);
    expect(find.text('https://example.com/holidays.ics'), findsOneWidget);

    // Format errors are caught before Android is asked.
    await tester.tap(find.byKey(const ValueKey('ics-subscribe-button')));
    await tester.pumpAndSettle();
    final urlField = find.byKey(const ValueKey('ics-url-field'));
    await tester.enterText(urlField, 'http://example.com/team.ics');
    await tester.tap(find.byKey(const ValueKey('ics-subscribe-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Enter an https:// or webcal:// URL'), findsOneWidget);
    expect(calls, isEmpty);

    // Android's download check shows its message in the field.
    await tester.enterText(urlField, 'https://example.com/bad.ics');
    await tester.tap(find.byKey(const ValueKey('ics-subscribe-confirm')));
    await tester.pumpAndSettle();
    expect(
      find.text('This URL does not return an iCalendar (ICS) file.'),
      findsOneWidget,
    );

    await tester.enterText(urlField, 'webcal://example.com/team.ics');
    await tester.tap(find.byKey(const ValueKey('ics-color-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('color-swatch-#FDE047')));
    await tester.pumpAndSettle();
    // Light colors get black text, dark colors white.
    final preview = find.descendant(
      of: find.byKey(const ValueKey('color-preview')),
      matching: find.byType(Text),
    );
    expect(tester.widget<Text>(preview).style?.color, Colors.black);
    await tester.tap(find.byKey(const ValueKey('color-swatch-#2563EB')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(preview).style?.color, Colors.white);
    await tester.tap(find.byKey(const ValueKey('color-swatch-#FDE047')));
    await tester.tap(find.byKey(const ValueKey('color-done-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ics-subscribe-confirm')));
    await tester.pumpAndSettle();

    expect(calls.last.arguments, {
      'url': 'webcal://example.com/team.ics',
      'color': 0xFFFDE047,
    });
    expect(find.text('Team'), findsOneWidget);
    expect(savedCalendarIds, contains('ics-2'));

    await tester.tap(find.byKey(const ValueKey('ics-color-ics-1')));
    await tester.pumpAndSettle();
    final hexField = find.byKey(const ValueKey('color-hex-field'));
    final doneButton = find.byKey(const ValueKey('color-done-button'));
    expect(hexField, findsNothing);

    // The middle of the color map is hue 180 at full strength.
    await tester.tap(find.byKey(const ValueKey('color-map')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('color-advance-switch')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(hexField).controller!.text, '00FFFF');
    await tester.tap(find.byKey(const ValueKey('color-swatch-#16A34A')));
    await tester.pump();
    expect(tester.widget<TextField>(hexField).controller!.text, '16A34A');

    // Presets and sliders rewrite the hex field.
    await tester.tap(find.byKey(const ValueKey('color-swatch-#9333EA')));
    await tester.pump();
    expect(tester.widget<TextField>(hexField).controller!.text, '9333EA');
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('color-slider-Red')))
          .value,
      0x93,
    );

    // Incomplete hex blocks Done; a pasted '#' is dropped.
    await tester.enterText(hexField, '12');
    await tester.pump();
    expect(find.text('Enter 6 hex digits'), findsOneWidget);
    expect(tester.widget<FilledButton>(doneButton).onPressed, isNull);
    await tester.enterText(hexField, '#abcdef');
    await tester.pump();
    expect(tester.widget<TextField>(hexField).controller!.text, 'abcdef');
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('color-slider-Blue')))
          .value,
      0xEF,
    );
    await tester.tap(doneButton);
    await tester.pumpAndSettle();
    expect(calls.last.method, 'setIcsColor');
    expect(calls.last.arguments, {'id': 'ics-1', 'color': 0xFFABCDEF});

    await tester.tap(find.byKey(const ValueKey('ics-unsubscribe-ics-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ics-unsubscribe-confirm')));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'unsubscribeIcs');
    expect(find.text('Team'), findsNothing);
    expect(savedCalendarIds, isNot(contains('ics-2')));
  });

  testWidgets('updates settings dialog and switch values', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-week-start-item')));
    await tester.pumpAndSettle();

    expect(find.text('Week starts on'), findsWidgets);
    expect(
      find.byKey(const ValueKey('week-start-monday-option')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('week-start-sunday-option')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('week-start-sunday-option')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('week-start-done-button')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('settings-week-start-subtitle')),
          )
          .data,
      'Sunday',
    );

    await tester.tap(find.byTooltip('Close settings'));
    await tester.pumpAndSettle();

    final sundayTopLeft = tester.getTopLeft(
      find.byKey(const ValueKey('day-cell-7')),
    );
    final mondayTopLeft = tester.getTopLeft(
      find.byKey(const ValueKey('day-cell-1')),
    );
    final tuesdayTopLeft = tester.getTopLeft(
      find.byKey(const ValueKey('day-cell-2')),
    );
    final wednesdayTopLeft = tester.getTopLeft(
      find.byKey(const ValueKey('day-cell-3')),
    );

    expect(sundayTopLeft.dx, mondayTopLeft.dx);
    expect(sundayTopLeft.dy, lessThan(mondayTopLeft.dy));
    expect(mondayTopLeft.dy, lessThan(tuesdayTopLeft.dy));
    expect(wednesdayTopLeft.dx, greaterThan(sundayTopLeft.dx));
    expect((wednesdayTopLeft.dy - sundayTopLeft.dy).abs(), lessThan(1));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-theme-item')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('theme-select-field')), findsOneWidget);

    await tester.tap(find.text('Light').last);
    await tester.pumpAndSettle();
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Arctic'), findsOneWidget);
    expect(find.text('Forest Night'), findsOneWidget);
    expect(find.text('Ember Light'), findsOneWidget);
    expect(find.text('High contrast'), findsOneWidget);
    expect(find.text('Noderunners'), findsOneWidget);
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('theme-done-button')));
    await tester.pumpAndSettle();

    expect(find.text('Dark'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const ValueKey('settings-end-time-display-item')),
          )
          .value,
      isFalse,
    );

    await tester.tap(
      find.byKey(const ValueKey('settings-end-time-display-item')),
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const ValueKey('settings-end-time-display-item')),
          )
          .value,
      isTrue,
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const ValueKey('settings-week-number-icon-item')),
          )
          .value,
      isFalse,
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('settings-week-number-icon-item')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('settings-week-number-icon-item')),
    );
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const ValueKey('settings-week-number-icon-item')),
          )
          .value,
      isTrue,
    );
  });
}

DateTime _startOfWeek(DateTime date) {
  final currentDate = DateTime(date.year, date.month, date.day);
  return currentDate.subtract(
    Duration(days: currentDate.weekday - DateTime.monday),
  );
}

int _isoWeekNumber(DateTime date) {
  final currentDate = DateTime(date.year, date.month, date.day);
  final thursday = currentDate.add(
    Duration(days: DateTime.thursday - currentDate.weekday),
  );
  final firstThursday = DateTime(thursday.year, DateTime.january, 4);
  final firstWeekStart = _startOfWeek(firstThursday);

  return thursday.difference(firstWeekStart).inDays ~/ 7 + 1;
}

int _isoWeekYear(DateTime date) {
  final currentDate = DateTime(date.year, date.month, date.day);
  final thursday = currentDate.add(
    Duration(days: DateTime.thursday - currentDate.weekday),
  );

  return thursday.year;
}

String _fullDateLabel(DateTime date) {
  return '${_fullDayName(date)}, ${_fullMonthName(date)} ${date.day}, ${date.year}';
}

String _fullDayName(DateTime date) {
  return switch (date.weekday) {
    DateTime.monday => 'Monday',
    DateTime.tuesday => 'Tuesday',
    DateTime.wednesday => 'Wednesday',
    DateTime.thursday => 'Thursday',
    DateTime.friday => 'Friday',
    DateTime.saturday => 'Saturday',
    DateTime.sunday => 'Sunday',
    _ => '',
  };
}

String _fullMonthName(DateTime date) {
  return switch (date.month) {
    DateTime.january => 'January',
    DateTime.february => 'February',
    DateTime.march => 'March',
    DateTime.april => 'April',
    DateTime.may => 'May',
    DateTime.june => 'June',
    DateTime.july => 'July',
    DateTime.august => 'August',
    DateTime.september => 'September',
    DateTime.october => 'October',
    DateTime.november => 'November',
    DateTime.december => 'December',
    _ => '',
  };
}

String _shortDateLabel(DateTime date) {
  return '${_shortMonthName(date)} ${date.day}, ${date.year}';
}

String _shortMonthName(DateTime date) {
  return switch (date.month) {
    DateTime.january => 'Jan',
    DateTime.february => 'Feb',
    DateTime.march => 'Mar',
    DateTime.april => 'Apr',
    DateTime.may => 'May',
    DateTime.june => 'Jun',
    DateTime.july => 'Jul',
    DateTime.august => 'Aug',
    DateTime.september => 'Sep',
    DateTime.october => 'Oct',
    DateTime.november => 'Nov',
    DateTime.december => 'Dec',
    _ => '',
  };
}

String _dateKey(DateTime date) {
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

List<Map<String, Object?>> _searchEventsForRequestedWeek(
  Map<dynamic, dynamic> arguments,
) {
  final requestedStart = DateTime.fromMillisecondsSinceEpoch(
    arguments['startMillis'] as int,
  );
  final nextWeekStart = _startOfWeek(
    DateTime.now(),
  ).add(const Duration(days: 7));

  if (!_isSameDay(requestedStart, nextWeekStart)) {
    return const [];
  }

  final start = nextWeekStart.add(const Duration(hours: 9));
  final end = start.add(const Duration(hours: 1));

  return [
    {
      'id': 'next-week-target',
      'calendarId': 'google-primary',
      'startYear': start.year,
      'startMonth': start.month,
      'startDay': start.day,
      'startHour': start.hour,
      'startMinute': start.minute,
      'endYear': end.year,
      'endMonth': end.month,
      'endDay': end.day,
      'endHour': end.hour,
      'endMinute': end.minute,
      'title': 'Next week target',
      'allDay': false,
      'color': 0xFF2563EB,
      'calendarName': 'Personal',
    },
  ];
}

List<Map<String, Object?>> _allDayAndTimedEventsForCurrentWeek() {
  final weekStart = _startOfWeek(DateTime.now());
  final allDayEnd = weekStart.add(const Duration(days: 1));
  final timedStart = weekStart.add(const Duration(hours: 8));
  final timedEnd = timedStart.add(const Duration(hours: 1));

  return [
    {
      'id': 'timed-launch',
      'calendarId': 'google-primary',
      'startYear': timedStart.year,
      'startMonth': timedStart.month,
      'startDay': timedStart.day,
      'startHour': timedStart.hour,
      'startMinute': timedStart.minute,
      'endYear': timedEnd.year,
      'endMonth': timedEnd.month,
      'endDay': timedEnd.day,
      'endHour': timedEnd.hour,
      'endMinute': timedEnd.minute,
      'title': 'Timed launch',
      'allDay': false,
      'color': 0xFF2563EB,
      'calendarName': 'Personal',
    },
    {
      'id': 'all-day-launch',
      'calendarId': 'google-primary',
      'startYear': weekStart.year,
      'startMonth': weekStart.month,
      'startDay': weekStart.day,
      'startHour': 0,
      'startMinute': 0,
      'endYear': allDayEnd.year,
      'endMonth': allDayEnd.month,
      'endDay': allDayEnd.day,
      'endHour': 0,
      'endMinute': 0,
      'title': 'All-day launch',
      'allDay': true,
      'color': 0xFF111827,
      'calendarName': 'Personal',
    },
  ];
}

bool _isSameDay(DateTime first, DateTime second) {
  return first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}

List<Map<String, Object?>> _mockCalendarEventsForCurrentWeek() {
  final weekStart = _startOfWeek(DateTime.now());
  return _mockCalendarEventsForWeekStart(weekStart);
}

List<Map<String, Object?>> _mockCalendarEventsForRequestedWeek(
  Object? arguments,
) {
  final argumentMap = arguments as Map<dynamic, dynamic>;
  final weekStart = DateTime.fromMillisecondsSinceEpoch(
    argumentMap['startMillis'] as int,
  );

  return _mockCalendarEventsForWeekStart(weekStart);
}

List<Map<String, Object?>> _mockCalendarEventsForWeekStart(DateTime weekStart) {
  Map<String, Object?> eventRow({
    required String id,
    required int dayOffset,
    required int hour,
    required int minute,
    required String title,
    required int color,
  }) {
    final start = weekStart.add(
      Duration(days: dayOffset, hours: hour, minutes: minute),
    );
    final end = start.add(const Duration(hours: 1));

    return {
      'id': id,
      'calendarId': 'google-primary',
      'startYear': start.year,
      'startMonth': start.month,
      'startDay': start.day,
      'startHour': start.hour,
      'startMinute': start.minute,
      'endYear': end.year,
      'endMonth': end.month,
      'endDay': end.day,
      'endHour': end.hour,
      'endMinute': end.minute,
      'title': title,
      'allDay': false,
      'color': color,
      'calendarName': 'Personal',
    };
  }

  return [
    eventRow(
      id: '1',
      dayOffset: 0,
      hour: 9,
      minute: 0,
      title: 'Provider planning event',
      color: 0xFF2563EB,
    ),
    eventRow(
      id: '2',
      dayOffset: 0,
      hour: 11,
      minute: 30,
      title: 'Provider design review',
      color: 0xFF16A34A,
    ),
    eventRow(
      id: '3',
      dayOffset: 2,
      hour: 12,
      minute: 0,
      title: 'Provider lunch event',
      color: 0xFFCA8A04,
    ),
    eventRow(
      id: '4',
      dayOffset: 3,
      hour: 9,
      minute: 15,
      title: 'Calendar roadmap review',
      color: 0xFF0F766E,
    ),
    eventRow(
      id: '5',
      dayOffset: 3,
      hour: 13,
      minute: 0,
      title: 'Calendar database check',
      color: 0xFF9333EA,
    ),
    eventRow(
      id: '6',
      dayOffset: 3,
      hour: 15,
      minute: 30,
      title: 'Calendar release readiness',
      color: 0xFFEA580C,
    ),
    eventRow(
      id: '7',
      dayOffset: 3,
      hour: 17,
      minute: 0,
      title: 'Calendar overflow event',
      color: 0xFF475569,
    ),
  ];
}

Map<String, Object?> _spanningAllDayEventForCurrentWeek() {
  final weekStart = _startOfWeek(DateTime.now());
  final start = weekStart.subtract(const Duration(days: 2));
  final end = weekStart.add(const Duration(days: 2));

  return {
    'id': 'spanning-all-day',
    'calendarId': 'google-primary',
    'startYear': start.year,
    'startMonth': start.month,
    'startDay': start.day,
    'startHour': 0,
    'startMinute': 0,
    'endYear': end.year,
    'endMonth': end.month,
    'endDay': end.day,
    'endHour': 0,
    'endMinute': 0,
    'title': 'Spanning all day event',
    'allDay': true,
    'color': 0xFF2563EB,
    'calendarName': 'Personal',
  };
}

Map<String, Object?> _repeatingCalendarEventForCurrentWeek() {
  final weekStart = _startOfWeek(DateTime.now());
  final start = weekStart.add(const Duration(hours: 8));
  final end = start.add(const Duration(hours: 1));

  return {
    'id': 'repeating-event',
    'calendarId': 'google-primary',
    'startYear': start.year,
    'startMonth': start.month,
    'startDay': start.day,
    'startHour': start.hour,
    'startMinute': start.minute,
    'endYear': end.year,
    'endMonth': end.month,
    'endDay': end.day,
    'endHour': end.hour,
    'endMinute': end.minute,
    'title': 'Repeating provider event',
    'allDay': false,
    'color': 0xFF2563EB,
    'rrule': 'FREQ=WEEKLY',
    'calendarName': 'Personal',
  };
}

Future<Object?> Function(MethodCall) _defaultCalendarHandler() {
  return (call) async {
    return switch (call.method) {
      'isDavx5Installed' => false,
      'getAppSettings' => <String, Object?>{
        'weekStartDay': 'monday',
        'themePreference': 'light',
        'showEndTimeDisplay': false,
        'showWeekNumberInIcon': false,
        'hasEnabledCalendarIds': false,
        'enabledCalendarIds': <String>[],
      },
      'saveAppSettings' => true,
      'hasCalendarPermission' => true,
      'requestCalendarPermission' => true,
      'getCalendars' => <Map<String, Object?>>[
        {
          'id': 'google-primary',
          'accountName': 'me@gmail.com',
          'accountType': 'com.google',
          'name': 'Personal',
          'color': 0xFF2563EB,
          'enabled': true,
        },
      ],
      'getCalendarEvents' => _mockCalendarEventsForCurrentWeek(),
      'createCalendarEvent' => 'created-event-id',
      'updateCalendarEvent' => true,
      'deleteCalendarEvent' => true,
      _ => null,
    };
  };
}

void _mockBirthdays(
  MethodChannel channel,
  List<Map<String, Object?>> birthdays, {
  List<MethodCall>? calls,
}) {
  final defaultHandler = _defaultCalendarHandler();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        calls?.add(call);
        if (call.method == 'getBirthdays') {
          return birthdays;
        }
        if (call.method == 'getAppSettings' && calls == null) {
          return <String, Object?>{'showBirthdays': true};
        }
        return defaultHandler(call);
      });
}

Map<dynamic, dynamic> _lastSavedSettings(List<MethodCall> calls) {
  return calls.lastWhere((call) => call.method == 'saveAppSettings').arguments
      as Map<dynamic, dynamic>;
}

List<MethodCall> _mockWritableAndReadOnlyCalendars(
  MethodChannel channel, {
  String eventCalendarId = 'google-primary',
}) {
  final calls = <MethodCall>[];
  final defaultHandler = _defaultCalendarHandler();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'getCalendars' => <Map<String, Object?>>[
            {
              'id': 'google-primary',
              'accountName': 'me@gmail.com',
              'accountType': 'com.google',
              'name': 'Personal',
              'color': 0xFF2563EB,
              'enabled': true,
              'writable': true,
            },
            {
              'id': 'holidays',
              'accountName': 'me@gmail.com',
              'accountType': 'com.google',
              'name': 'Holidays',
              'color': 0xFF16A34A,
              'enabled': true,
              'writable': false,
            },
          ],
          'getCalendarEvents' => [
            for (final row in _mockCalendarEventsForRequestedWeek(
              call.arguments,
            ))
              {...row, 'calendarId': eventCalendarId},
          ],
          _ => await defaultHandler(call),
        };
      });
  return calls;
}

String _shortMonth(DateTime date) => const [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
][date.month - 1];
