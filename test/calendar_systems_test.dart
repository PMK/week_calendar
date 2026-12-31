import 'package:flutter_test/flutter_test.dart';
import 'package:week_calendar/calendar_systems.dart';

void main() {
  // Expected dates come from ICU (macOS Foundation calendars) except Bangla
  // (Bangladesh's 2019 anchors) and Panchanga (published 2026 dates).
  // Kotlin WidgetLogicTest.otherCalendarLabels checks the same table.
  const cases = <(CalendarSystem, String, String, String)>[
    (CalendarSystem.gregorian, '2026-12-19', 'Dec 19', 'December 19, 2026'),
    (CalendarSystem.fixed13, '2026-12-19', 'Dec 17', 'December 17, 2026'),
    (CalendarSystem.fixed13, '2028-06-17', 'Leap Day', 'Leap Day, 2028'),
    // Spring Equinox: Year Day on the UTC day of the March equinox (2026-03-20
    // 14:46, 2044-03-19 23:20, 2007-03-21 00:07 UTC); later days read one
    // day earlier than in the International Fixed Calendar.
    (CalendarSystem.fixed13Equinox, '2026-03-19', 'Mar 22', 'March 22, 2026'),
    (CalendarSystem.fixed13Equinox, '2026-03-20', 'Year Day', 'Year Day, 2026'),
    (CalendarSystem.fixed13Equinox, '2026-03-21', 'Mar 23', 'March 23, 2026'),
    (
      CalendarSystem.fixed13Equinox,
      '2026-12-19',
      'Dec 16',
      'December 16, 2026',
    ),
    (
      CalendarSystem.fixed13Equinox,
      '2026-12-31',
      'Dec 28',
      'December 28, 2026',
    ),
    (CalendarSystem.fixed13Equinox, '2028-06-18', 'Leap Day', 'Leap Day, 2028'),
    (CalendarSystem.fixed13Equinox, '2044-03-19', 'Year Day', 'Year Day, 2044'),
    (CalendarSystem.fixed13Equinox, '2007-03-21', 'Year Day', 'Year Day, 2007'),
    (
      CalendarSystem.chinese,
      '2026-12-19',
      'M11 11',
      'Month 11 Day 11, Bing-wu (Horse)',
    ),
    (
      CalendarSystem.chinese,
      '2026-02-17',
      'M1 1',
      'Month 1 Day 1, Bing-wu (Horse)',
    ),
    (
      CalendarSystem.chinese,
      '2023-03-22',
      'LM2 1',
      'Leap Month 2 Day 1, Gui-mao (Rabbit)',
    ),
    (CalendarSystem.hebrew, '2026-12-19', 'Tev 9', 'Tevet 9, 5787'),
    (CalendarSystem.hebrew, '2026-09-12', 'Tis 1', 'Tishrei 1, 5787'),
    (CalendarSystem.hebrew, '2024-03-11', 'Ad2 1', 'Adar II 1, 5784'),
    (CalendarSystem.islamic, '2026-12-19', 'Raj 9', 'Rajab 9, 1448 AH'),
    (CalendarSystem.islamic, '2026-02-18', 'Ram 1', 'Ramadan 1, 1447 AH'),
    (CalendarSystem.solarHijri, '2026-12-19', 'Aza 28', 'Azar 28, 1405 AP'),
    (CalendarSystem.solarHijri, '2026-03-21', 'Far 1', 'Farvardin 1, 1405 AP'),
    (CalendarSystem.solarHijri, '2026-03-20', 'Esf 29', 'Esfand 29, 1404 AP'),
    (CalendarSystem.saka, '2026-12-19', 'Agr 28', 'Agrahayana 28, 1948 SE'),
    (CalendarSystem.saka, '2024-03-21', 'Cha 1', 'Chaitra 1, 1946 SE'),
    (CalendarSystem.buddhist, '2026-12-19', 'Dec 19', 'December 19, 2569 BE'),
    (CalendarSystem.japanese, '2026-12-19', 'Dec 19', 'December 19, Reiwa 8'),
    (CalendarSystem.japanese, '2019-04-30', 'Apr 30', 'April 30, Heisei 31'),
    (CalendarSystem.japanese, '2019-05-01', 'May 1', 'May 1, Reiwa 1'),
    (CalendarSystem.bangla, '2026-12-16', 'Pou 1', 'Poush 1, 1433 BS'),
    (CalendarSystem.bangla, '2026-04-14', 'Boi 1', 'Boishakh 1, 1433 BS'),
    (CalendarSystem.bangla, '2028-02-21', 'Fal 8', 'Falgun 8, 1434 BS'),
    (CalendarSystem.geez, '2026-12-19', 'Tah 10', 'Tahsas 10, 2019 EC'),
    (CalendarSystem.geez, '2023-09-12', 'Mes 1', 'Meskerem 1, 2016 EC'),
    (
      CalendarSystem.panchanga,
      '2026-12-19',
      'Mrg S10',
      'Margashirsha Shukla 10, VS 2083',
    ),
    (
      CalendarSystem.panchanga,
      '2026-03-03',
      'Pha S15',
      'Phalguna Shukla 15, VS 2082',
    ),
    (
      CalendarSystem.panchanga,
      '2026-05-17',
      'A.Jye S1',
      'Adhika Jyeshtha Shukla 1, VS 2083',
    ),
    (
      CalendarSystem.panchanga,
      '2026-06-16',
      'Jye S2',
      'Jyeshtha Shukla 2, VS 2083',
    ),
  ];

  for (final (system, day, short, long) in cases) {
    test('${system.name} labels $day', () {
      final date = DateTime.parse(day);
      expect(shortDateLabel(date, system), short);
      expect(longDateLabel(date, system), long);
    });
  }

  test('Spring Equinox has one Year Day each year, on March 19-21', () {
    for (var year = 1900; year <= 2100; year++) {
      final yearDays = <DateTime>[];
      final labels = <String>{};
      for (
        var day = DateTime.utc(year);
        day.year == year;
        day = day.add(const Duration(days: 1))
      ) {
        final label = longDateLabel(day, CalendarSystem.fixed13Equinox);
        expect(labels.add(label), isTrue, reason: '$label twice in $year');
        if (label.startsWith('Year Day')) yearDays.add(day);
      }
      expect(yearDays, hasLength(1), reason: '$year');
      expect(yearDays.single.month, 3, reason: '$year');
      expect(yearDays.single.day, inInclusiveRange(19, 21), reason: '$year');
      expect(
        shortDateLabel(DateTime(year, 12, 31), CalendarSystem.fixed13Equinox),
        'Dec 28',
      );
    }
  });

  test('the Year Day variant is not a separate Calendar type choice', () {
    expect(
      CalendarSystem.choices,
      isNot(contains(CalendarSystem.fixed13Equinox)),
    );
    expect(CalendarSystem.choices, contains(CalendarSystem.fixed13));
    expect(CalendarSystem.fixed13Equinox.isFixed13, isTrue);
  });

  test('month starts, steps and titles follow each calendar', () {
    const fixed = CalendarSystem.fixed13;
    // Fixed December (month 13) runs Dec 3 to Year Day, Dec 31.
    expect(monthStartOf(DateTime(2026, 12, 19), fixed), DateTime(2026, 12, 3));
    expect(monthTitle(DateTime(2026, 12, 19), fixed), 'December 2026');
    expect(dayNumberLabel(DateTime(2026, 12, 31), fixed), 'YD');
    expect(addMonths(DateTime(2026, 12, 3), 1, fixed), DateTime(2027));
    expect(addMonths(DateTime(2026, 12, 3), -1, fixed), DateTime(2026, 11, 5));
    // Leap Day stays in June: fixed June 2028 is May 20 to June 17.
    expect(monthStartOf(DateTime(2028, 6, 17), fixed), DateTime(2028, 5, 20));
    expect(addMonths(DateTime(2028, 5, 20), 1, fixed), DateTime(2028, 6, 18));
    expect(dayNumberLabel(DateTime(2028, 6, 17), fixed), 'LD');

    // Spring Equinox: Year Day sits in March, which then has 29 days
    // (Feb 26 to Mar 26, 2026), and December ends on Dec 31.
    const equinox = CalendarSystem.fixed13Equinox;
    expect(monthStartOf(DateTime(2026, 3, 20), equinox), DateTime(2026, 2, 26));
    expect(monthTitle(DateTime(2026, 3, 20), equinox), 'March 2026');
    expect(dayNumberLabel(DateTime(2026, 3, 20), equinox), 'YD');
    expect(addMonths(DateTime(2026, 2, 26), 1, equinox), DateTime(2026, 3, 27));
    expect(
      monthStartOf(DateTime(2026, 12, 31), equinox),
      DateTime(2026, 12, 4),
    );
    expect(addMonths(DateTime(2026, 12, 4), 1, equinox), DateTime(2027));
    expect(dayNumberLabel(DateTime(2028, 6, 18), equinox), 'LD');

    const hebrew = CalendarSystem.hebrew;
    expect(
      monthStartOf(DateTime(2026, 12, 19), hebrew),
      DateTime(2026, 12, 11),
    );
    expect(monthTitle(DateTime(2026, 12, 19), hebrew), 'Tevet 5787');
    expect(addMonths(DateTime(2026, 12, 11), 1, hebrew), DateTime(2027, 1, 9));

    // Pagume has 5 days: Sep 6 to 10, 2026.
    const geez = CalendarSystem.geez;
    expect(addMonths(DateTime(2026, 9, 6), 1, geez), DateTime(2026, 9, 11));
    expect(addMonths(DateTime(2026, 9, 11), -1, geez), DateTime(2026, 9, 6));

    // Leap month 2 of 2023 sits between month 2 and month 3.
    const chinese = CalendarSystem.chinese;
    expect(
      addMonths(DateTime(2023, 3, 22), -1, chinese),
      DateTime(2023, 2, 20),
    );
    expect(addMonths(DateTime(2023, 3, 22), 1, chinese), DateTime(2023, 4, 20));
    expect(
      monthTitle(DateTime(2023, 3, 22), chinese),
      'Leap Month 2 Gui-mao (Rabbit)',
    );

    expect(
      dayNumberLabel(DateTime(2026, 12, 19), CalendarSystem.panchanga),
      'S10',
    );
    expect(
      addMonths(DateTime(2026, 12), 2, CalendarSystem.gregorian),
      DateTime(2027, 2),
    );
    expect(
      monthTitle(DateTime(2026, 12, 19), CalendarSystem.gregorian),
      'December 2026',
    );
  });
}
