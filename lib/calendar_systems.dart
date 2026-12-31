/// Date labels in other calendars (Settings > Calendar type).
///
/// Labeling only: every calendar names the same Gregorian day, so events,
/// pickers and week numbers stay Gregorian. Mirrored in Kotlin
/// `CalendarSystems.kt` (home screen widgets) with the same keys, algorithms
/// and results; change both together.
library;

import 'dart:math' as math;

/// The saved key is [name]; Kotlin `CalendarSystem.key` uses the same strings.
enum CalendarSystem {
  gregorian('Gregorian'),
  fixed13('13-month fixed'),
  chinese('Chinese lunisolar'),
  hebrew('Hebrew'),
  islamic('Islamic (Hijri)'),
  solarHijri('Solar Hijri'),
  saka('Sáka'),
  buddhist('Buddhist'),
  japanese('Japanese era'),
  bangla('Bangla'),
  geez('Geʽez'),
  panchanga('Panchanga'),

  /// 13-month fixed with Year Day on the March equinox. Not in the Calendar
  /// type list: Settings > Year Day picks it for [fixed13].
  fixed13Equinox('Spring Equinox Calendar');

  const CalendarSystem(this.label);

  final String label;

  /// The Calendar type choices ([fixed13Equinox] is a [fixed13] variant).
  static List<CalendarSystem> get choices =>
      values.where((system) => system != fixed13Equinox).toList();

  bool get isFixed13 => this == fixed13 || this == fixed13Equinox;
}

/// A day in a [CalendarSystem]. [month] counts from the calendar's first
/// month. [leap] marks a Chinese leap month or a Panchanga adhika month.
/// 13-month fixed: day 29 of month 6 is Leap Day, of another month Year Day
/// (month 13, or with the Spring Equinox variant the month it falls in).
/// Panchanga: [day] is the tithi at sunrise, 1-15 Shukla, 16-30 Krishna.
/// Gregorian, Buddhist and Japanese era keep the Gregorian year, month, day.
typedef SystemDate = ({int year, int month, int day, bool leap});

/// "Dec 19", "Sol 12", "Leap Day", "Kis 9", "M11 10", "Mrg S10".
String shortDateLabel(DateTime date, CalendarSystem system) {
  final day = systemDateOf(date, system);
  return _fixedSpecialDay(day, system) ??
      '${_monthName(day, system, short: true)} ${_dayLabel(day, system, short: true)}';
}

/// "December 19, 2026", "Kislev 9, 5787", "Month 11 Day 11, Bing-wu (Horse)",
/// "Margashirsha Shukla 10, VS 2083".
String longDateLabel(DateTime date, CalendarSystem system) {
  final day = systemDateOf(date, system);
  final monthDay =
      _fixedSpecialDay(day, system) ??
      '${_monthName(day, system, short: false)} ${_dayLabel(day, system, short: false)}';
  return '$monthDay, ${_yearLabel(day, system)}';
}

/// Month title for the month picker: "December 2026", "Sol 2026", "Tevet
/// 5787", "Month 11 Bing-wu (Horse)", "Adhika Jyeshtha VS 2083".
String monthTitle(DateTime date, CalendarSystem system) {
  final day = systemDateOf(date, system);
  return '${_monthName(day, system, short: false)} ${_yearLabel(day, system)}';
}

/// Day number in a month grid: "19", "LD" / "YD" (13-month fixed) or the
/// Panchanga tithi "S10" / "K3".
String dayNumberLabel(DateTime date, CalendarSystem system) {
  final day = systemDateOf(date, system);
  if (system.isFixed13 && day.day == 29) {
    return day.month == 6 ? 'LD' : 'YD';
  }
  return _dayLabel(day, system, short: true);
}

/// Same for every day of one month in [system] (year, month and leap flag).
int monthKeyOf(DateTime date, CalendarSystem system) {
  final day = systemDateOf(date, system);
  return (day.year * 100 + day.month) * 2 + (day.leap ? 1 : 0);
}

/// First (Gregorian) day of the month in [system] that contains [date].
DateTime monthStartOf(DateTime date, CalendarSystem system) {
  if (system == CalendarSystem.gregorian ||
      system == CalendarSystem.buddhist ||
      system == CalendarSystem.japanese) {
    return DateTime(date.year, date.month);
  }
  // Months are at most 31 days; walk back while the month stays the same.
  final month = monthKeyOf(date, system);
  var first = DateTime(date.year, date.month, date.day);
  for (var step = 0; step < 40; step++) {
    final previous = DateTime(first.year, first.month, first.day - 1);
    if (monthKeyOf(previous, system) != month) break;
    first = previous;
  }
  return first;
}

/// First day of the month [offset] months after the month that starts on
/// [monthStart] in [system].
DateTime addMonths(DateTime monthStart, int offset, CalendarSystem system) {
  if (system == CalendarSystem.gregorian ||
      system == CalendarSystem.buddhist ||
      system == CalendarSystem.japanese) {
    return DateTime(monthStart.year, monthStart.month + offset);
  }
  var start = monthStart;
  for (var i = 0; i < offset.abs(); i++) {
    if (offset < 0) {
      start = monthStartOf(
        DateTime(start.year, start.month, start.day - 1),
        system,
      );
    } else {
      // Walk to the first day of the next month (Pagume has only 5 or 6).
      final month = monthKeyOf(start, system);
      do {
        start = DateTime(start.year, start.month, start.day + 1);
      } while (monthKeyOf(start, system) == month);
    }
  }
  return start;
}

SystemDate systemDateOf(DateTime date, CalendarSystem system) {
  final y = date.year, m = date.month, d = date.day;
  final rd = _rd(y, m, d);
  return switch (system) {
    CalendarSystem.gregorian ||
    CalendarSystem.buddhist ||
    CalendarSystem.japanese => (year: y, month: m, day: d, leap: false),
    CalendarSystem.fixed13 => _fixedDate(y, rd, springEquinox: false),
    CalendarSystem.fixed13Equinox => _fixedDate(y, rd, springEquinox: true),
    CalendarSystem.chinese => _chineseDate(rd + _jdnFromRd, y),
    CalendarSystem.hebrew => _hebrewDate(rd, y),
    CalendarSystem.islamic => _islamicDate(rd),
    CalendarSystem.solarHijri => _solarHijriDate(rd),
    CalendarSystem.saka => _sakaDate(rd, y),
    CalendarSystem.bangla => _banglaDate(rd, y),
    CalendarSystem.geez => _geezDate(rd),
    CalendarSystem.panchanga => _panchangaDate(rd + _jdnFromRd, y, m),
  };
}

/// Fixed day number (R.D.): day 1 is Monday, January 1, 1 (Gregorian).
int _rd(int year, int month, int day) =>
    DateTime.utc(year, month, day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay +
    719163;

/// Julian day number (at noon) = R.D. + 1721425.
const _jdnFromRd = 1721425;

bool _isGregorianLeap(int year) =>
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

/// Walks [lengths] from the first month; [dayOfYear] counts from 0.
SystemDate _walkMonths(int year, int dayOfYear, List<int> lengths) {
  var month = 0;
  var day = dayOfYear;
  while (month < lengths.length - 1 && day >= lengths[month]) {
    day -= lengths[month];
    month++;
  }
  return (year: year, month: month + 1, day: day + 1, leap: false);
}

String? _fixedSpecialDay(SystemDate date, CalendarSystem system) =>
    system.isFixed13 && date.day == 29
    ? (date.month == 6 ? 'Leap Day' : 'Year Day')
    : null;

String _dayLabel(
  SystemDate date,
  CalendarSystem system, {
  required bool short,
}) {
  if (system == CalendarSystem.chinese && !short) return 'Day ${date.day}';
  if (system != CalendarSystem.panchanga) return '${date.day}';
  final shukla = date.day <= 15;
  final tithi = shukla ? date.day : date.day - 15;
  return short
      ? '${shukla ? 'S' : 'K'}$tithi'
      : '${shukla ? 'Shukla' : 'Krishna'} $tithi';
}

String _monthName(
  SystemDate date,
  CalendarSystem system, {
  required bool short,
}) {
  final full = switch (system) {
    CalendarSystem.gregorian ||
    CalendarSystem.buddhist ||
    CalendarSystem.japanese => _gregorianMonths[date.month - 1],
    CalendarSystem.fixed13 ||
    CalendarSystem.fixed13Equinox => _fixedMonths[date.month - 1],
    CalendarSystem.chinese =>
      short
          ? '${date.leap ? 'LM' : 'M'}${date.month}'
          : '${date.leap ? 'Leap Month' : 'Month'} ${date.month}',
    CalendarSystem.hebrew =>
      (_hebrewLeap(date.year) ? _hebrewLeapMonths : _hebrewMonths)[date.month -
          1],
    CalendarSystem.islamic => _islamicMonths[date.month - 1],
    CalendarSystem.solarHijri => _solarHijriMonths[date.month - 1],
    CalendarSystem.saka => _sakaMonths[date.month - 1],
    CalendarSystem.bangla => _banglaMonths[date.month - 1],
    CalendarSystem.geez => _geezMonths[date.month - 1],
    CalendarSystem.panchanga => _panchangaMonths[date.month - 1],
  };
  if (system == CalendarSystem.chinese) return full;
  final name = short ? _shortName(full, system) : full;
  if (system == CalendarSystem.panchanga && date.leap) {
    return short ? 'A.$name' : 'Adhika $name';
  }
  return name;
}

String _shortName(String full, CalendarSystem system) => switch (system) {
  CalendarSystem.islamic => _islamicShortMonths[_islamicMonths.indexOf(full)],
  CalendarSystem.hebrew when full.startsWith('Adar ') =>
    full == 'Adar I' ? 'Ad1' : 'Ad2',
  CalendarSystem.bangla when full == 'Asharh' => 'Asa',
  CalendarSystem.saka ||
  CalendarSystem.panchanga when full == 'Ashadha' => 'Asa',
  CalendarSystem.saka ||
  CalendarSystem.panchanga when full == 'Ashvin' => 'Asv',
  // Not "Mar", which reads as March.
  CalendarSystem.panchanga when full == 'Margashirsha' => 'Mrg',
  _ => full.substring(0, math.min(3, full.length)),
};

String _yearLabel(SystemDate date, CalendarSystem system) {
  final year = date.year;
  switch (system) {
    case CalendarSystem.chinese:
      final cycle = (year - 4) % 60;
      return '${_stems[cycle % 10]}-${_branches[cycle % 12].toLowerCase()} '
          '(${_animals[cycle % 12]})';
    case CalendarSystem.islamic:
      return '$year AH';
    case CalendarSystem.solarHijri:
      return '$year AP';
    case CalendarSystem.saka:
      return '$year SE';
    case CalendarSystem.buddhist:
      return '${year + 543} BE';
    case CalendarSystem.japanese:
      final key = year * 10000 + date.month * 100 + date.day;
      for (final (start, era) in _japaneseEras.reversed) {
        if (key >= start) return '$era ${year - start ~/ 10000 + 1}';
      }
      return '$year';
    case CalendarSystem.bangla:
      return '$year BS';
    case CalendarSystem.geez:
      return '$year EC';
    case CalendarSystem.panchanga:
      return 'VS $year';
    case CalendarSystem.gregorian ||
        CalendarSystem.fixed13 ||
        CalendarSystem.fixed13Equinox ||
        CalendarSystem.hebrew:
      return '$year';
  }
}

const _gregorianMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

// 13-month fixed (International Fixed Calendar).

const _fixedMonths = [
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

/// 13 months of 28 days. Leap Day (after June 28 in leap years) and Year Day
/// belong to no month: day 29 of month 6 and of the month Year Day follows.
/// International Fixed Calendar: Year Day is the last day, after December 28.
/// Spring Equinox Calendar: Year Day is the (UTC) day of the March equinox,
/// between winter and spring, so later days read one day earlier.
SystemDate _fixedDate(int year, int rd, {required bool springEquinox}) {
  final newYear = _rd(year, 1, 1);
  final dayOfYear = rd - newYear + 1;
  final leap = _isGregorianLeap(year);
  final yearDay = springEquinox
      ? _marchEquinoxRd(year) - newYear + 1
      : (leap ? 366 : 365);
  if (dayOfYear == yearDay) {
    var before = yearDay - 1;
    if (leap && before >= 169) before--;
    return (year: year, month: (before - 1) ~/ 28 + 1, day: 29, leap: false);
  }
  // Day 1-364 of the 13 months, and 169 for Leap Day in leap years.
  var day = dayOfYear > yearDay ? dayOfYear - 1 : dayOfYear;
  if (leap && day == 169) {
    return (year: year, month: 6, day: 29, leap: false);
  }
  if (leap && day > 169) day--;
  return (
    year: year,
    month: (day - 1) ~/ 28 + 1,
    day: (day - 1) % 28 + 1,
    leap: false,
  );
}

/// Periodic terms (A, B, C) of the equinox time (Meeus, Table 27.C).
const _equinoxTerms = [
  (485, 324.96, 1934.136),
  (203, 337.23, 32964.467),
  (199, 342.08, 20.186),
  (182, 27.85, 445267.112),
  (156, 73.14, 45036.886),
  (136, 171.52, 22518.443),
  (77, 222.54, 65928.934),
  (74, 296.72, 3034.906),
  (70, 243.58, 9037.513),
  (58, 119.81, 33718.147),
  (52, 297.17, 150.678),
  (50, 21.02, 2281.226),
  (45, 247.54, 29929.562),
  (44, 325.15, 31555.956),
  (29, 60.93, 4443.417),
  (18, 155.12, 67555.328),
  (17, 288.79, 4562.452),
  (16, 198.04, 62894.029),
  (14, 199.76, 31436.921),
  (12, 95.39, 14577.848),
  (12, 287.11, 31931.756),
  (12, 320.81, 34777.259),
  (9, 227.73, 1222.114),
  (8, 15.45, 16859.074),
];

/// R.D. of the UTC day of the March equinox of [year] (Meeus, chapter 27;
/// within about a minute for 1000-3000).
// shortcut: the 1000-2000 polynomial also serves years before 1000, where
// the day can be off; add Meeus' -1000..1000 table if those years matter.
int _marchEquinoxRd(int year) {
  final double jde0;
  if (year >= 2000) {
    final y = (year - 2000) / 1000;
    jde0 =
        2451623.80984 +
        365242.37404 * y +
        0.05169 * y * y -
        0.00411 * y * y * y -
        0.00057 * y * y * y * y;
  } else {
    final y = year / 1000;
    jde0 =
        1721139.29189 +
        365242.13740 * y +
        0.06134 * y * y +
        0.00111 * y * y * y -
        0.00071 * y * y * y * y;
  }
  final t = (jde0 - 2451545) / 36525;
  final w = (35999.373 * t - 2.47) * _degree;
  final dl = 1 + 0.0334 * math.cos(w) + 0.0007 * math.cos(2 * w);
  var sum = 0.0;
  for (final (a, b, c) in _equinoxTerms) {
    sum += a * math.cos((b + c * t) * _degree);
  }
  // Terrestrial time to UT: Delta T in seconds (Espenak & Meeus 2005-2050,
  // else the long-term parabola).
  final dy = year - 2000.0, u = (year - 1820) / 100;
  final deltaT = year >= 2005 && year <= 2050
      ? 62.92 + 0.32217 * dy + 0.005589 * dy * dy
      : -20 + 32 * u * u;
  final jd = jde0 + 0.00001 * sum / dl - deltaT / 86400;
  return (jd + 0.5).floor() - _jdnFromRd;
}

// Chinese lunisolar: Ho Ngoc Duc's astronomical algorithm at UTC+8.

const _stems = [
  'Jia',
  'Yi',
  'Bing',
  'Ding',
  'Wu',
  'Ji',
  'Geng',
  'Xin',
  'Ren',
  'Gui',
];
const _branches = [
  'Zi',
  'Chou',
  'Yin',
  'Mao',
  'Chen',
  'Si',
  'Wu',
  'Wei',
  'Shen',
  'You',
  'Xu',
  'Hai', //
];
const _animals = [
  'Rat', 'Ox', 'Tiger', 'Rabbit', 'Dragon', 'Snake', 'Horse', 'Goat', //
  'Monkey', 'Rooster', 'Dog', 'Pig',
];

const _degree = math.pi / 180;

double _mod360(double degrees) => degrees - 360 * (degrees / 360).floor();

/// Julian day (UT) of the [k]th new moon after January 1900 (Meeus).
double _newMoon(int k) {
  final t = k / 1236.85, t2 = t * t, t3 = t2 * t;
  final mean =
      2415020.75933 +
      29.53058868 * k +
      0.0001178 * t2 -
      0.000000155 * t3 +
      0.00033 * math.sin((166.56 + 132.87 * t - 0.009173 * t2) * _degree);
  final m =
      (359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3) * _degree;
  final mp =
      (306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3) *
      _degree;
  final f =
      (21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3) * _degree;
  final c =
      (0.1734 - 0.000393 * t) * math.sin(m) +
      0.0021 * math.sin(2 * m) -
      0.4068 * math.sin(mp) +
      0.0161 * math.sin(2 * mp) -
      0.0004 * math.sin(3 * mp) +
      0.0104 * math.sin(2 * f) -
      0.0051 * math.sin(m + mp) -
      0.0074 * math.sin(m - mp) +
      0.0004 * math.sin(2 * f + m) -
      0.0004 * math.sin(2 * f - m) -
      0.0006 * math.sin(2 * f + mp) +
      0.0010 * math.sin(2 * f - mp) +
      0.0005 * math.sin(2 * mp + m);
  final deltaT = t < -11
      ? 0.001 +
            0.000839 * t +
            0.0002261 * t2 -
            0.00000845 * t3 -
            0.000000081 * t * t3
      : -0.000278 + 0.000265 * t + 0.000262 * t2;
  return mean + c - deltaT;
}

/// Apparent-enough tropical longitude of the sun in degrees (Meeus, low precision).
double _sunLongitude(double jd) {
  final t = (jd - 2451545.0) / 36525, t2 = t * t;
  final m =
      (357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t * t2) *
      _degree;
  final l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2;
  final dl =
      (1.914600 - 0.004817 * t - 0.000014 * t2) * math.sin(m) +
      (0.019993 - 0.000101 * t) * math.sin(2 * m) +
      0.000290 * math.sin(3 * m);
  return _mod360(l0 + dl);
}

const _chinaOffset = 8 / 24;

int _chineseNewMoonDay(int k) => (_newMoon(k) + 0.5 + _chinaOffset).floor();

/// Sun's 30-degree sector (0..11) at the start of local day [jdn].
int _chineseSunSector(int jdn) =>
    (_sunLongitude(jdn - 0.5 - _chinaOffset) / 30).floor();

/// Start of the lunar month containing the winter solstice of [year].
int _chineseMonth11(int year) {
  final k = ((_rd(year, 12, 31) + _jdnFromRd - 2415021) / 29.530588853).floor();
  final newMoon = _chineseNewMoonDay(k);
  return _chineseSunSector(newMoon) >= 9 ? _chineseNewMoonDay(k - 1) : newMoon;
}

/// Months after month 11 [a11] until the first month without a principal term.
int _chineseLeapOffset(int a11) {
  final k = ((a11 - 2415021.076998695) / 29.530588853 + 0.5).floor();
  var i = 1;
  var sector = _chineseSunSector(_chineseNewMoonDay(k + i));
  int last;
  do {
    last = sector;
    i++;
    sector = _chineseSunSector(_chineseNewMoonDay(k + i));
  } while (sector != last && i < 14);
  return i - 1;
}

/// [year] is the Gregorian year in which the lunar year starts.
SystemDate _chineseDate(int jdn, int gregorianYear) {
  var k = ((jdn - 2415021.076998695) / 29.530588853).floor();
  // The mean-moon guess can be a month off near a new moon.
  while (_chineseNewMoonDay(k) > jdn) {
    k--;
  }
  while (_chineseNewMoonDay(k + 1) <= jdn) {
    k++;
  }
  final monthStart = _chineseNewMoonDay(k);
  var a11 = _chineseMonth11(gregorianYear);
  var b11 = a11;
  int year;
  if (a11 >= monthStart) {
    year = gregorianYear;
    a11 = _chineseMonth11(gregorianYear - 1);
  } else {
    year = gregorianYear + 1;
    b11 = _chineseMonth11(gregorianYear + 1);
  }
  final diff = (monthStart - a11) ~/ 29;
  var month = diff + 11;
  var leap = false;
  if (b11 - a11 > 365) {
    final leapDiff = _chineseLeapOffset(a11);
    if (diff >= leapDiff) {
      month = diff + 10;
      leap = diff == leapDiff;
    }
  }
  if (month > 12) month -= 12;
  if (month >= 11 && diff < 4) year -= 1;
  return (year: year, month: month, day: jdn - monthStart + 1, leap: leap);
}

// Hebrew (arithmetic, Calendrical Calculations). Months count from Tishrei.

const _hebrewMonths = [
  'Tishrei', 'Heshvan', 'Kislev', 'Tevet', 'Shevat', 'Adar', //
  'Nisan', 'Iyar', 'Sivan', 'Tammuz', 'Av', 'Elul',
];
const _hebrewLeapMonths = [
  'Tishrei', 'Heshvan', 'Kislev', 'Tevet', 'Shevat', 'Adar I', 'Adar II', //
  'Nisan', 'Iyar', 'Sivan', 'Tammuz', 'Av', 'Elul',
];

bool _hebrewLeap(int year) => (7 * year + 1) % 19 < 7;

int _hebrewElapsedDays(int year) {
  final months = (235 * year - 234) ~/ 19;
  final parts = 12084 + 13753 * months;
  final days = 29 * months + parts ~/ 25920;
  return (3 * (days + 1)) % 7 < 3 ? days + 1 : days;
}

/// R.D. of 1 Tishrei of [year].
int _hebrewNewYear(int year) {
  final previous = _hebrewElapsedDays(year - 1);
  final current = _hebrewElapsedDays(year);
  final next = _hebrewElapsedDays(year + 1);
  final correction = next - current == 356
      ? 2
      : current - previous == 382
      ? 1
      : 0;
  return -1373427 + current + correction;
}

SystemDate _hebrewDate(int rd, int gregorianYear) {
  var year = gregorianYear + 3761;
  if (rd < _hebrewNewYear(year)) year--;
  final start = _hebrewNewYear(year);
  final length = _hebrewNewYear(year + 1) - start;
  return _walkMonths(year, rd - start, [
    30,
    length % 10 == 5 ? 30 : 29,
    length % 10 == 3 ? 29 : 30,
    29,
    30,
    if (_hebrewLeap(year)) ...[30, 29] else 29,
    30,
    29,
    30,
    29,
    30,
    29,
  ]);
}

// Islamic: tabular civil calendar (Friday epoch, 11 leap years in 30).
// shortcut: arithmetic, can differ a day or two from sighting or Umm al-Qura;
// use a published table if users need the official dates.

const _islamicMonths = [
  'Muharram', 'Safar', 'Rabi I', 'Rabi II', 'Jumada I', 'Jumada II', //
  'Rajab', 'Shaban', 'Ramadan', 'Shawwal', 'Dhu al-Qadah', 'Dhu al-Hijjah',
];
const _islamicShortMonths = [
  'Muh', 'Saf', 'Rab1', 'Rab2', 'Jum1', 'Jum2', //
  'Raj', 'Sha', 'Ram', 'Shw', 'DhQ', 'DhH',
];
const _islamicEpoch = 227015;

/// R.D. of the first day of [month] in [year].
int _islamicMonthStart(int year, int month) =>
    29 * (month - 1) +
    (6 * month - 1) ~/ 11 +
    (year - 1) * 354 +
    (3 + 11 * year) ~/ 30 +
    _islamicEpoch;

SystemDate _islamicDate(int rd) {
  final year = (30 * (rd - _islamicEpoch) + 10646) ~/ 10631;
  final month = math.min(
    12,
    (11 * (rd - _islamicMonthStart(year, 1)) + 330) ~/ 325,
  );
  return (
    year: year,
    month: month,
    day: rd - _islamicMonthStart(year, month) + 1,
    leap: false,
  );
}

// Solar Hijri: ICU's 33-year arithmetic (8 leap years in 33).

const _solarHijriMonths = [
  'Farvardin', 'Ordibehesht', 'Khordad', 'Tir', 'Mordad', 'Shahrivar', //
  'Mehr', 'Aban', 'Azar', 'Dey', 'Bahman', 'Esfand',
];

SystemDate _solarHijriDate(int rd) {
  final days = rd + _jdnFromRd - 1948320;
  final year = 1 + (33 * days + 3) ~/ 12053;
  final dayOfYear = days - (365 * (year - 1) + (8 * year + 21) ~/ 33);
  return _walkMonths(year, dayOfYear, [
    31,
    31,
    31,
    31,
    31,
    31,
    30,
    30,
    30,
    30,
    30,
    30,
  ]);
}

// Sáka (Indian national calendar): Chaitra 1 is March 22 (21 in leap years).

const _sakaMonths = [
  'Chaitra', 'Vaishakha', 'Jyeshtha', 'Ashadha', 'Shravana', 'Bhadra', //
  'Ashvin', 'Kartika', 'Agrahayana', 'Pausha', 'Magha', 'Phalguna',
];

SystemDate _sakaDate(int rd, int gregorianYear) {
  int start(int year) => _rd(year, 3, _isGregorianLeap(year) ? 21 : 22);
  final year = rd >= start(gregorianYear) ? gregorianYear : gregorianYear - 1;
  return _walkMonths(year - 78, rd - start(year), [
    _isGregorianLeap(year) ? 31 : 30,
    31, 31, 31, 31, 31, //
    30, 30, 30, 30, 30, 30,
  ]);
}

// Bangla: Bangladesh's revised calendar (2019): Boishakh 1 is April 14.

const _banglaMonths = [
  'Boishakh', 'Joishtho', 'Asharh', 'Srabon', 'Bhadro', 'Ashwin', //
  'Kartik', 'Ogrohayon', 'Poush', 'Magh', 'Falgun', 'Choitro',
];

SystemDate _banglaDate(int rd, int gregorianYear) {
  final year = rd >= _rd(gregorianYear, 4, 14)
      ? gregorianYear
      : gregorianYear - 1;
  return _walkMonths(year - 593, rd - _rd(year, 4, 14), [
    31, 31, 31, 31, 31, 31, 30, 30, 30, 30, //
    _isGregorianLeap(year + 1) ? 30 : 29,
    30,
  ]);
}

// Geʽez (Ethiopian, Amete Mihret): 12 months of 30 days and Pagume.

const _geezMonths = [
  'Meskerem', 'Tikimt', 'Hidar', 'Tahsas', 'Tir', 'Yekatit', 'Megabit', //
  'Miyazya', 'Ginbot', 'Sene', 'Hamle', 'Nehase', 'Pagume',
];
const _geezEpoch = 2796;

SystemDate _geezDate(int rd) {
  final year = (4 * (rd - _geezEpoch) + 1463) ~/ 1461;
  final newYear = _geezEpoch - 1 + 365 * (year - 1) + year ~/ 4 + 1;
  return (
    year: year,
    month: (rd - newYear) ~/ 30 + 1,
    day: (rd - newYear) % 30 + 1,
    leap: false,
  );
}

// Japanese eras. Gregorian months and days; years count from the era start.

const _japaneseEras = [
  (18680908, 'Meiji'),
  (19120730, 'Taishō'),
  (19261225, 'Shōwa'),
  (19890108, 'Heisei'),
  (20190501, 'Reiwa'),
];

// Panchanga: amanta lunar months (new moon to new moon) named by the sun's
// sidereal sign (Lahiri) at the new moon; tithi = moon-sun elongation / 12.
// shortcut: tithi taken at 06:00 IST for all of India instead of local
// sunrise, and truncated Meeus series (minutes of error); dates within about
// an hour of a tithi change can be off by one. Use a full ephemeris and the
// user's location if exact local panchangam days are needed.

const _panchangaMonths = [
  'Chaitra', 'Vaishakha', 'Jyeshtha', 'Ashadha', 'Shravana', 'Bhadrapada', //
  'Ashvin', 'Kartika', 'Margashirsha', 'Pausha', 'Magha', 'Phalguna',
];

/// (D, M, M', F, amplitude in 1e-6 degrees) from Meeus table 47.A.
const _moonTerms = [
  (0, 0, 1, 0, 6288774), (2, 0, -1, 0, 1274027), (2, 0, 0, 0, 658314), //
  (0, 0, 2, 0, 213618), (0, 1, 0, 0, -185116), (0, 0, 0, 2, -114332),
  (2, 0, -2, 0, 58793), (2, -1, -1, 0, 57066), (2, 0, 1, 0, 53322),
  (2, -1, 0, 0, 45758), (0, 1, -1, 0, -40923), (1, 0, 0, 0, -34720),
  (0, 1, 1, 0, -30383), (2, 0, 0, -2, 15327), (0, 0, 1, 2, -12528),
  (0, 0, 1, -2, 10980), (4, 0, -1, 0, 10675), (0, 0, 3, 0, 10034),
  (4, 0, -2, 0, 8548), (2, 1, -1, 0, -7888), (2, 1, 0, 0, -6766),
  (1, 0, -1, 0, -5163), (1, 1, 0, 0, 4987), (2, -1, 1, 0, 4036),
  (2, 0, 2, 0, 3994), (4, 0, 0, 0, 3861), (2, 0, -3, 0, 3665),
  (0, 1, -2, 0, -2689), (2, 0, -1, 2, -2602), (2, -1, -2, 0, 2390),
  (1, 0, 1, 0, -2348), (2, -2, 0, 0, 2236),
];

/// Tropical longitude of the moon in degrees (Meeus chapter 47, truncated).
double _moonLongitude(double jd) {
  final t = (jd - 2451545.0) / 36525;
  final l = 218.3164477 + 481267.88123421 * t;
  final d = 297.8501921 + 445267.1114034 * t;
  final m = 357.5291092 + 35999.0502909 * t;
  final mp = 134.9633964 + 477198.8675055 * t;
  final f = 93.2720950 + 483202.0175233 * t;
  var sum =
      3958 * math.sin((119.75 + 131.849 * t) * _degree) +
      1962 * math.sin((l - f) * _degree);
  for (final (cd, cm, cmp, cf, amplitude) in _moonTerms) {
    sum +=
        amplitude * math.sin((cd * d + cm * m + cmp * mp + cf * f) * _degree);
  }
  return _mod360(l + sum / 1e6);
}

/// Sidereal sign of the sun (0 = Mesha) with the Lahiri ayanamsa.
int _siderealSign(double jd) {
  final ayanamsa = 23.857 + 1.397 * (jd - 2451545.0) / 36525;
  return (_mod360(_sunLongitude(jd) - ayanamsa) / 30).floor();
}

/// [year] is Vikram Samvat, which starts with Chaitra.
SystemDate _panchangaDate(int jdn, int gregorianYear, int gregorianMonth) {
  final sunrise = jdn - 0.5 + 0.5 / 24; // 00:30 UT is 06:00 IST.
  final elongation = _mod360(_moonLongitude(sunrise) - _sunLongitude(sunrise));
  var k = ((sunrise - 2415020.75933) / 29.53058868).floor();
  while (_newMoon(k + 1) <= sunrise) {
    k++;
  }
  while (_newMoon(k) > sunrise) {
    k--;
  }
  final sign = _siderealSign(_newMoon(k));
  final month = (sign + 1) % 12 + 1;
  return (
    year: gregorianYear + 57 - (gregorianMonth <= 4 && month >= 10 ? 1 : 0),
    month: month,
    day: (elongation / 12).floor() + 1,
    leap: sign == _siderealSign(_newMoon(k + 1)),
  );
}
