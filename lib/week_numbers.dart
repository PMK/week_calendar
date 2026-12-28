/// Week numbering rules: first day of the week (`DateTime.monday`..
/// `DateTime.sunday`) and minimal days in week 1. Android sends the rules of
/// the device region (`getWeekRules`); weeks are always Gregorian, whatever
/// the app's calendar type.
typedef WeekRules = ({int firstWeekday, int minimalDays});

/// ISO-8601: Monday start, week 1 holds the year's first Thursday.
const WeekRules isoWeekRules = (firstWeekday: DateTime.monday, minimalDays: 4);

/// First day of week 1 of [year] under [rules].
DateTime _week1Start(int year, WeekRules rules) {
  final jan1 = DateTime.utc(year);
  final start = jan1.subtract(
    Duration(days: (jan1.weekday - rules.firstWeekday + 7) % 7),
  );
  // Week 1 is the first week with at least `minimalDays` days in the year.
  return 7 - jan1.difference(start).inDays >= rules.minimalDays
      ? start
      : start.add(const Duration(days: 7));
}

/// Week number and week-based year of [date] under [rules].
({int number, int year}) weekOf(DateTime date, WeekRules rules) {
  final day = DateTime.utc(date.year, date.month, date.day);
  var year = day.year;
  if (!day.isBefore(_week1Start(year + 1, rules))) {
    year++;
  } else if (day.isBefore(_week1Start(year, rules))) {
    year--;
  }
  return (
    number: day.difference(_week1Start(year, rules)).inDays ~/ 7 + 1,
    year: year,
  );
}

/// Week of a displayed week, by its middle day: right even when the app's
/// week start differs from the rules' first day of week.
({int number, int year}) weekOfWeekStarting(
  DateTime weekStart,
  WeekRules rules,
) {
  return weekOf(
    DateTime(weekStart.year, weekStart.month, weekStart.day + 3),
    rules,
  );
}
