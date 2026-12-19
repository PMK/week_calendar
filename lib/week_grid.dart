part of 'main.dart';

/// Main grid display settings: Margins, 2-line event name and Show note icon.
/// Rows reused elsewhere (day sheet, search) have no ancestor and use defaults.
class _GridDisplay extends InheritedWidget {
  const _GridDisplay({
    required this.margins,
    required this.twoLineEventNames,
    required this.showNoteIcon,
    required super.child,
  });

  final _Margins margins;
  final bool twoLineEventNames;
  final bool showNoteIcon;

  static _GridDisplay? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_GridDisplay>();
  }

  @override
  bool updateShouldNotify(_GridDisplay oldWidget) {
    return margins != oldWidget.margins ||
        twoLineEventNames != oldWidget.twoLineEventNames ||
        showNoteIcon != oldWidget.showNoteIcon;
  }
}

class _WeekGrid extends StatelessWidget {
  const _WeekGrid({
    required this.weekStart,
    required this.eventsByDate,
    required this.birthdays,
    required this.tasks,
    required this.toggleTask,
    required this.showEndTimeDisplay,
    required this.selectedSearchResult,
    required this.openDay,
    required this.addEvent,
    required this.openEvent,
    required this.eventActions,
    required this.selectTransferDate,
    this.layout = _WeekLayout.columns,
  });

  final _WeekLayout layout;
  final DateTime weekStart;
  final Map<String, List<_CalendarItem>> eventsByDate;
  final List<_Birthday> birthdays;
  final List<_Task> tasks;
  final ValueChanged<_Task> toggleTask;
  final bool showEndTimeDisplay;
  final _SearchResult? selectedSearchResult;
  final void Function(DateTime day, List<_CalendarItem> events) openDay;
  final ValueChanged<DateTime> addEvent;
  final void Function(DateTime day, _CalendarItem item) openEvent;
  final void Function(DateTime day, _CalendarItem item) eventActions;
  final ValueChanged<DateTime>? selectTransferDate;

  @override
  Widget build(BuildContext context) {
    final days = List.generate(
      7,
      (index) => weekStart.add(Duration(days: index)),
    );
    final padding = EdgeInsets.all(
      8 * (_GridDisplay.maybeOf(context)?.margins.outerScale ?? 1),
    );

    if (layout == _WeekLayout.rows) {
      return Padding(
        padding: padding,
        child: _DayColumn(
          days: days,
          compact: true,
          eventsByDate: eventsByDate,
          birthdays: birthdays,
          tasks: tasks,
          toggleTask: toggleTask,
          showEndTimeDisplay: showEndTimeDisplay,
          selectedSearchResult: selectedSearchResult,
          openDay: openDay,
          addEvent: addEvent,
          openEvent: openEvent,
          eventActions: eventActions,
          selectTransferDate: selectTransferDate,
        ),
      );
    }

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _DayColumn(
              days: days.take(3).toList(),
              eventsByDate: eventsByDate,
              birthdays: birthdays,
              tasks: tasks,
              toggleTask: toggleTask,
              showEndTimeDisplay: showEndTimeDisplay,
              selectedSearchResult: selectedSearchResult,
              openDay: openDay,
              addEvent: addEvent,
              openEvent: openEvent,
              eventActions: eventActions,
              selectTransferDate: selectTransferDate,
            ),
          ),
          Expanded(
            child: _DayColumn(
              days: days.skip(3).toList(),
              eventsByDate: eventsByDate,
              birthdays: birthdays,
              tasks: tasks,
              toggleTask: toggleTask,
              showEndTimeDisplay: showEndTimeDisplay,
              selectedSearchResult: selectedSearchResult,
              openDay: openDay,
              addEvent: addEvent,
              openEvent: openEvent,
              eventActions: eventActions,
              selectTransferDate: selectTransferDate,
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchResult {
  const _SearchResult({
    required this.weekStart,
    required this.date,
    required this.weekday,
    required this.itemIndex,
  });

  final DateTime weekStart;
  final DateTime date;
  final int weekday;
  final int itemIndex;

  bool matches(DateTime day, int eventIndex) {
    return _isSameDay(day, date) && itemIndex == eventIndex;
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.days,
    this.compact = false,
    required this.eventsByDate,
    required this.birthdays,
    required this.tasks,
    required this.toggleTask,
    required this.showEndTimeDisplay,
    required this.selectedSearchResult,
    required this.openDay,
    required this.addEvent,
    required this.openEvent,
    required this.eventActions,
    required this.selectTransferDate,
  });

  final List<DateTime> days;
  final bool compact;
  final Map<String, List<_CalendarItem>> eventsByDate;
  final List<_Birthday> birthdays;
  final List<_Task> tasks;
  final ValueChanged<_Task> toggleTask;
  final bool showEndTimeDisplay;
  final _SearchResult? selectedSearchResult;
  final void Function(DateTime day, List<_CalendarItem> events) openDay;
  final ValueChanged<DateTime> addEvent;
  final void Function(DateTime day, _CalendarItem item) openEvent;
  final void Function(DateTime day, _CalendarItem item) eventActions;
  final ValueChanged<DateTime>? selectTransferDate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in days)
          Expanded(
            child: _DayCell(
              day: day,
              compact: compact,
              events: eventsByDate[_dateKey(day)] ?? const [],
              birthdays: _birthdaysOn(birthdays, day),
              tasks: _tasksOn(tasks, day),
              toggleTask: toggleTask,
              showEndTimeDisplay: showEndTimeDisplay,
              selectedSearchResult: selectedSearchResult,
              openDay: openDay,
              addEvent: addEvent,
              openEvent: openEvent,
              eventActions: eventActions,
              selectTransferDate: selectTransferDate,
            ),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.events,
    required this.birthdays,
    required this.tasks,
    required this.toggleTask,
    required this.showEndTimeDisplay,
    required this.selectedSearchResult,
    required this.openDay,
    required this.addEvent,
    required this.openEvent,
    required this.eventActions,
    required this.selectTransferDate,
    this.compact = false,
  });

  /// Rows layout: heading on the left, items on the right, tighter spacing.
  final bool compact;
  final DateTime day;
  final List<_CalendarItem> events;
  final List<_Birthday> birthdays;
  final List<_Task> tasks;
  final ValueChanged<_Task> toggleTask;
  final bool showEndTimeDisplay;
  final _SearchResult? selectedSearchResult;
  final void Function(DateTime day, List<_CalendarItem> events) openDay;
  final ValueChanged<DateTime> addEvent;
  final void Function(DateTime day, _CalendarItem item) openEvent;
  final void Function(DateTime day, _CalendarItem item) eventActions;
  final ValueChanged<DateTime>? selectTransferDate;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isToday = _isSameDay(day, DateTime.now());
    final backgroundColor = isToday
        ? colorScheme.primaryContainer
        : colorScheme.surface;
    final hasOverflowEvents =
        birthdays.length + tasks.length + events.length > 3;
    final margins = _GridDisplay.maybeOf(context)?.margins ?? _Margins.normal;
    final spacing = margins.scale;
    final transferDateSelected = selectTransferDate;
    final headingColor = isToday
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurface;
    final dayName = Text(
      compact ? _shortDayName(day) : _fullDayName(day),
      overflow: TextOverflow.ellipsis,
      style: textTheme.titleMedium?.copyWith(
        color: headingColor,
        fontWeight: FontWeight.w700,
      ),
    );
    final dateLabel = Text(
      _shortDateLabel(day),
      style: textTheme.labelLarge?.copyWith(
        color: isToday
            ? colorScheme.onPrimaryContainer
            : colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: transferDateSelected != null
          ? () {
              transferDateSelected(day);
            }
          : hasOverflowEvents
          ? () {
              openDay(day, events);
            }
          : null,
      child: Container(
        key: ValueKey('day-cell-${day.weekday}'),
        margin: EdgeInsets.all((compact ? 3 : 6) * margins.outerScale),
        padding: EdgeInsets.all((compact ? 8 : 12) * spacing),
        decoration: BoxDecoration(
          color: backgroundColor,
          border: Border.all(
            color: isToday ? colorScheme.primary : colorScheme.outlineVariant,
            width: isToday ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Flex(
          direction: compact ? Axis.horizontal : Axis.vertical,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              // ponytail: fixed heading width keeps rows' items aligned.
              width: compact ? 52 : null,
              child: GestureDetector(
                key: ValueKey('day-cell-heading-${day.weekday}'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (transferDateSelected != null) {
                    transferDateSelected(day);
                  } else {
                    openDay(day, events);
                  }
                },
                child: compact
                    // Rows can be short: shrink the stacked heading rather
                    // than overflow the fixed cell.
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.topLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [dayName, dateLabel],
                        ),
                      )
                    : Row(
                        children: [
                          Expanded(child: dayName),
                          dateLabel,
                        ],
                      ),
              ),
            ),
            SizedBox(
              height: compact ? 0 : 10 * spacing,
              width: compact ? 10 * spacing : 0,
            ),
            Expanded(
              child: ClipRect(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        key: ValueKey('day-cell-empty-space-${day.weekday}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (transferDateSelected != null) {
                            transferDateSelected(day);
                          } else if (hasOverflowEvents) {
                            openDay(day, events);
                          } else {
                            addEvent(day);
                          }
                        },
                        child: ListView.separated(
                          padding: EdgeInsets.zero,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount:
                              birthdays.length + tasks.length + events.length,
                          separatorBuilder: (context, index) {
                            return SizedBox(height: 6 * spacing);
                          },
                          itemBuilder: (context, itemIndex) {
                            if (itemIndex < birthdays.length) {
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (transferDateSelected != null) {
                                    transferDateSelected(day);
                                  } else {
                                    openDay(day, events);
                                  }
                                },
                                child: _BirthdayRow(
                                  birthday: birthdays[itemIndex],
                                  day: day,
                                ),
                              );
                            }
                            final taskIndex = itemIndex - birthdays.length;
                            if (taskIndex < tasks.length) {
                              final task = tasks[taskIndex];
                              return GestureDetector(
                                key: ValueKey(
                                  'day-cell-task-${day.weekday}-$taskIndex',
                                ),
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (transferDateSelected != null) {
                                    transferDateSelected(day);
                                  } else {
                                    toggleTask(task);
                                  }
                                },
                                child: _TaskRow(task: task),
                              );
                            }
                            final index = taskIndex - tasks.length;
                            return GestureDetector(
                              key: ValueKey(
                                'day-cell-event-${day.weekday}-$index',
                              ),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                if (transferDateSelected != null) {
                                  transferDateSelected(day);
                                } else {
                                  openEvent(day, events[index]);
                                }
                              },
                              onLongPress: transferDateSelected != null
                                  ? null
                                  : () => eventActions(day, events[index]),
                              child: _CalendarItemRow(
                                item: events[index],
                                showEndTimeDisplay: showEndTimeDisplay,
                                isHighlighted:
                                    selectedSearchResult?.matches(day, index) ??
                                    false,
                                isContinuation: _isContinuationOnDay(
                                  events[index],
                                  day,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    if (hasOverflowEvents)
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: 0.33,
                            widthFactor: 1,
                            child: GestureDetector(
                              key: ValueKey('day-cell-gradient-${day.weekday}'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                if (transferDateSelected != null) {
                                  transferDateSelected(day);
                                } else {
                                  openDay(day, events);
                                }
                              },
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      backgroundColor.withValues(alpha: 0),
                                      backgroundColor,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarItemRow extends StatelessWidget {
  static const height = 24.0;

  const _CalendarItemRow({
    required this.item,
    required this.showEndTimeDisplay,
    required this.isHighlighted,
    this.isContinuation = false,
  });

  final _CalendarItem item;
  final bool showEndTimeDisplay;
  final bool isHighlighted;
  final bool isContinuation;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final coloredTextColor = item.color.computeLuminance() > 0.45
        ? Colors.black
        : Colors.white;
    final timeLabel = _timeLabel();
    final titleTextColor = item.allDay
        ? coloredTextColor
        : colorScheme.onSurface;
    final display = _GridDisplay.maybeOf(context);
    final twoLines = display?.twoLineEventNames ?? false;
    final hasNote =
        (display?.showNoteIcon ?? false) &&
        (item.notes?.trim().isNotEmpty ?? false);

    return Semantics(
      label: '$timeLabel ${item.title}${hasNote ? ', has note' : ''}',
      child: Container(
        // 2-line names grow the row only when the title wraps.
        height: twoLines ? null : height,
        constraints: const BoxConstraints(minHeight: height),
        padding: EdgeInsets.symmetric(horizontal: item.allDay ? 6 : 0),
        decoration: BoxDecoration(
          color: item.allDay ? item.color : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          border: isHighlighted
              ? Border.all(color: Colors.white, width: 2)
              : null,
        ),
        child: Row(
          // 2-line names: the time pill sits at the top, level with the
          // title's first line (baselines align), instead of centered.
          crossAxisAlignment: twoLines
              ? CrossAxisAlignment.baseline
              : CrossAxisAlignment.center,
          textBaseline: TextBaseline.alphabetic,
          children: [
            if (isContinuation) ...[
              Icon(
                Icons.keyboard_return,
                size: 13,
                color: item.allDay ? coloredTextColor : colorScheme.onSurface,
              ),
              const SizedBox(width: 2),
            ],
            if (!item.allDay) ...[
              // Width follows the text so wide glyphs and font scaling never clip.
              Container(
                height: height,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: item.color,
                  borderRadius: BorderRadius.circular(7),
                ),
                alignment: Alignment.center,
                child: Text(
                  timeLabel,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: coloredTextColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                item.title,
                maxLines: twoLines ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: titleTextColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (hasNote) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.sticky_note_2_outlined,
                key: const ValueKey('event-note-icon'),
                size: 13,
                color: item.allDay
                    ? coloredTextColor
                    : colorScheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _timeLabel() {
    if (item.allDay) {
      return 'All day';
    }

    final endDateTime = item.endDateTime;
    if (!showEndTimeDisplay || endDateTime == null) {
      return _formatTime(item.startTime);
    }

    return '${_formatTime(item.startTime)}-${_formatTime(TimeOfDay.fromDateTime(endDateTime))}';
  }
}

bool _isContinuationOnDay(_CalendarItem item, DateTime day) {
  final startDateTime = item.startDateTime;
  if (startDateTime == null) {
    return false;
  }

  final startDate = DateTime(
    startDateTime.year,
    startDateTime.month,
    startDateTime.day,
  );
  final visibleDate = DateTime(day.year, day.month, day.day);

  return visibleDate.isAfter(startDate);
}

class _CalendarItem {
  const _CalendarItem({
    required this.startTime,
    required this.title,
    required this.color,
    this.id,
    this.calendarId,
    this.startDateTime,
    this.endDateTime,
    this.allDay = false,
    this.calendarName,
    this.location,
    this.notes,
    this.rrule,
    this.alertMinutes,
    this.secondAlertMinutes,
  });

  final String? id;
  final String? calendarId;
  final DateTime? startDateTime;
  final DateTime? endDateTime;
  final TimeOfDay startTime;
  final String title;
  final Color color;
  final bool allDay;
  final String? calendarName;
  final String? location;
  final String? notes;
  final String? rrule;
  final int? alertMinutes;
  final int? secondAlertMinutes;
}

DateTime _startOfWeekFor(DateTime date, _WeekStartDay weekStartDay) {
  final currentDate = DateTime(date.year, date.month, date.day);
  return currentDate.subtract(
    Duration(days: _daysSinceWeekStart(date, weekStartDay)),
  );
}

List<int> _orderedWeekdaysFor(_WeekStartDay weekStartDay) {
  return switch (weekStartDay) {
    _WeekStartDay.monday => const [
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
      DateTime.saturday,
      DateTime.sunday,
    ],
    _WeekStartDay.sunday => const [
      DateTime.sunday,
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
      DateTime.saturday,
    ],
  };
}

int _daysSinceWeekStart(DateTime date, _WeekStartDay weekStartDay) {
  return switch (weekStartDay) {
    _WeekStartDay.monday => date.weekday - DateTime.monday,
    _WeekStartDay.sunday => date.weekday % DateTime.sunday,
  };
}

/// Week numbering rules of the system locale: first day of the week
/// (`DateTime.monday`..`DateTime.sunday`) and minimal days in week 1.
/// ISO-8601 until Android reports the locale's rules (`getWeekRules`).
const _isoWeekRules = (firstWeekday: DateTime.monday, minimalDays: 4);
var _weekRules = _isoWeekRules;

/// First day of week 1 of [year] under [_weekRules].
DateTime _week1Start(int year) {
  final jan1 = DateTime.utc(year);
  final start = jan1.subtract(
    Duration(days: (jan1.weekday - _weekRules.firstWeekday + 7) % 7),
  );
  // Week 1 is the first week with at least `minimalDays` days in the year.
  return 7 - jan1.difference(start).inDays >= _weekRules.minimalDays
      ? start
      : start.add(const Duration(days: 7));
}

/// Week number and week-based year of [date] under [_weekRules].
({int number, int year}) _weekOf(DateTime date) {
  final day = DateTime.utc(date.year, date.month, date.day);
  var year = day.year;
  if (!day.isBefore(_week1Start(year + 1))) {
    year++;
  } else if (day.isBefore(_week1Start(year))) {
    year--;
  }
  return (
    number: day.difference(_week1Start(year)).inDays ~/ 7 + 1,
    year: year,
  );
}

/// Week of a displayed week, by its middle day: right even when the
/// app's week start differs from the locale's.
({int number, int year}) _weekOfWeekStarting(DateTime weekStart) {
  return _weekOf(DateTime(weekStart.year, weekStart.month, weekStart.day + 3));
}

String _weekdayShortName(int weekday) {
  return switch (weekday) {
    DateTime.monday => 'Mon',
    DateTime.tuesday => 'Tue',
    DateTime.wednesday => 'Wed',
    DateTime.thursday => 'Thu',
    DateTime.friday => 'Fri',
    DateTime.saturday => 'Sat',
    DateTime.sunday => 'Sun',
    _ => '',
  };
}

bool _isSameDay(DateTime first, DateTime second) {
  return first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}

String _dateKey(DateTime date) {
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

String _formatTime(TimeOfDay time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');

  return '$hour:$minute';
}

String _fullDateLabel(DateTime date) {
  return switch (_calendarSystem) {
    _CalendarSystem.gregorian =>
      '${_fullDayName(date)}, ${_fullMonthName(date)} ${date.day}, ${date.year}',
    _CalendarSystem.fixed13 =>
      '${_fullDayName(date)}, ${_fixedDateLabel(_fixedDateOf(date), short: false)}, ${date.year}',
  };
}

/// "Dec 19", or "Sol 12", "Leap Day" or "Year Day" in the 13-month calendar.
String _shortDateLabel(DateTime date) {
  return switch (_calendarSystem) {
    _CalendarSystem.gregorian => '${_shortMonthName(date)} ${date.day}',
    _CalendarSystem.fixed13 => _fixedDateLabel(_fixedDateOf(date), short: true),
  };
}

/// Settings > Calendar type: how dates are labeled. Every type labels the same
/// Gregorian dates (events and pickers stay Gregorian) and week numbers keep
/// the locale rules, so the title, launcher icon and widgets keep agreeing.
/// Add new types here and in Kotlin `CalendarSystem` with the same name.
enum _CalendarSystem {
  gregorian('Gregorian'),
  fixed13('13-month fixed');

  const _CalendarSystem(this.label);

  final String label;
}

/// App-wide like [_weekRules]: set from the saved settings, read by date labels.
var _calendarSystem = _CalendarSystem.gregorian;

const _fixedMonthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'Sol',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// International Fixed Calendar date of [date]: 13 months of 28 days. Leap Day
/// (after June 28 in leap years) and Year Day (the last day of the year) belong
/// to no month; they come back as day 29 of June and of December (month 13).
({int month, int day}) _fixedDateOf(DateTime date) {
  final dayOfYear =
      DateTime.utc(
        date.year,
        date.month,
        date.day,
      ).difference(DateTime.utc(date.year)).inDays +
      1;
  final isLeapYear = DateTime(date.year, 2, 29).month == 2;
  if (isLeapYear && dayOfYear == 169) {
    return (month: 6, day: 29);
  }
  final day = isLeapYear && dayOfYear > 169 ? dayOfYear - 1 : dayOfYear;
  if (day == 365) {
    return (month: 13, day: 29);
  }
  return (month: (day - 1) ~/ 28 + 1, day: (day - 1) % 28 + 1);
}

String _fixedDateLabel(({int month, int day}) date, {required bool short}) {
  if (date.day == 29) {
    return date.month == 6 ? 'Leap Day' : 'Year Day';
  }
  final name = _fixedMonthNames[date.month - 1];
  return '${short ? name.substring(0, 3) : name} ${date.day}';
}

String _shortDayName(DateTime date) => _fullDayName(date).substring(0, 3);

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

class _Birthday {
  const _Birthday({
    required this.name,
    required this.month,
    required this.day,
    this.year,
  });

  final String name;
  final int month;
  final int day;
  final int? year;

  bool occursOn(DateTime date) {
    // Feb 29 birthdays show on Feb 28 in non-leap years.
    final isLeapYear = DateTime(date.year, 2, 29).month == 2;
    final effectiveDay = month == 2 && day == 29 && !isLeapYear ? 28 : day;
    return date.month == month &&
        date.day == effectiveDay &&
        (ageOn(date) ?? 1) > 0;
  }

  int? ageOn(DateTime date) {
    final birthYear = year;
    return birthYear == null ? null : date.year - birthYear;
  }

  String labelOn(DateTime date) {
    final age = ageOn(date);
    return age == null
        ? "$name's birthday"
        : "$name's $age${_ordinalSuffix(age)} birthday";
  }
}

String _ordinalSuffix(int number) {
  if (number % 100 >= 11 && number % 100 <= 13) {
    return 'th';
  }
  return switch (number % 10) {
    1 => 'st',
    2 => 'nd',
    3 => 'rd',
    _ => 'th',
  };
}

List<_Birthday> _birthdaysOn(List<_Birthday> birthdays, DateTime day) {
  return [
    for (final birthday in birthdays)
      if (birthday.occursOn(day)) birthday,
  ];
}

/// A task with a due date, read from Tasks.org/OpenTasks (synced by DAVx5).
class _Task {
  const _Task({
    required this.id,
    required this.authority,
    required this.title,
    required this.due,
    required this.allDay,
    required this.completed,
    this.color,
  });

  final String id;
  final String authority;
  final String title;
  final DateTime due;
  final bool allDay;
  final bool completed;
  final Color? color;

  _Task withCompleted(bool value) => _Task(
    id: id,
    authority: authority,
    title: title,
    due: due,
    allDay: allDay,
    completed: value,
    color: color,
  );

  bool isSameTask(_Task other) =>
      id == other.id && authority == other.authority;
}

/// Tasks due on [day]: all-day tasks first, then by due time.
List<_Task> _tasksOn(List<_Task> tasks, DateTime day) {
  return [
    for (final task in tasks)
      if (_isSameDay(task.due, day)) task,
  ]..sort((a, b) {
    if (a.allDay != b.allDay) {
      return a.allDay ? -1 : 1;
    }
    return a.due.compareTo(b.due);
  });
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task});

  final _Task task;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textColor = task.completed
        ? colorScheme.onSurfaceVariant
        : colorScheme.onSurface;
    final time = task.allDay
        ? null
        : '${task.due.hour.toString().padLeft(2, '0')}:'
              '${task.due.minute.toString().padLeft(2, '0')}';

    return Semantics(
      label:
          '${task.completed ? 'Completed task' : 'Task'}'
          '${time == null ? '' : ' $time'}: ${task.title}',
      button: true,
      excludeSemantics: true,
      child: SizedBox(
        height: _CalendarItemRow.height,
        child: Row(
          children: [
            Icon(
              task.completed
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              key: ValueKey(
                task.completed ? 'task-completed-icon' : 'task-open-icon',
              ),
              size: _CalendarItemRow.height,
              color: task.color ?? colorScheme.primary,
            ),
            const SizedBox(width: 6),
            if (time != null) ...[
              Text(
                time,
                style: TextStyle(
                  color: textColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  decoration: task.completed
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BirthdayRow extends StatelessWidget {
  const _BirthdayRow({required this.birthday, required this.day});

  final _Birthday birthday;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final label = birthday.labelOn(day);
    final age = birthday.ageOn(day);

    return Semantics(
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: _CalendarItemRow.height,
        child: Row(
          children: [
            _BirthdayCakeIcon(
              age: age,
              size: _CalendarItemRow.height,
              color: colorScheme.onSurface,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BirthdayCakeIcon extends StatelessWidget {
  const _BirthdayCakeIcon({
    required this.age,
    required this.size,
    required this.color,
  });

  final int? age;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ageText = age == null || age! > 999 ? null : '$age';

    return SizedBox.square(
      key: const ValueKey('birthday-cake-icon'),
      dimension: size,
      child: CustomPaint(
        painter: _BirthdayCakePainter(color: color),
        child: ageText == null
            ? null
            : Padding(
                padding: EdgeInsets.fromLTRB(
                  size * 0.12,
                  size * 0.38,
                  size * 0.12,
                  size * 0.06,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    ageText,
                    style: TextStyle(
                      color: color,
                      fontSize: 9,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _BirthdayCakePainter extends CustomPainter {
  const _BirthdayCakePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.07;
    final candle = Paint()..color = color;
    final flame = Paint()..color = const Color(0xFFFF9800);

    // Square cake body.
    canvas.drawRRect(
      RRect.fromLTRBR(
        s * 0.06,
        s * 0.32,
        s * 0.94,
        s * 0.96,
        Radius.circular(s * 0.12),
      ),
      stroke,
    );

    // Three small candles with flames.
    for (final x in [0.28, 0.5, 0.72]) {
      canvas.drawRect(
        Rect.fromLTRB(s * (x - 0.035), s * 0.14, s * (x + 0.035), s * 0.32),
        candle,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(s * x, s * 0.07),
          width: s * 0.09,
          height: s * 0.13,
        ),
        flame,
      );
    }
  }

  @override
  bool shouldRepaint(_BirthdayCakePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
