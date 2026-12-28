import 'package:flutter_test/flutter_test.dart';
import 'package:week_calendar/week_numbers.dart';

void main() {
  // en-US: Sunday start, week 1 contains January 1.
  const usWeekRules = (firstWeekday: DateTime.sunday, minimalDays: 1);

  group('ISO-8601 (nl-NL)', () {
    test('the last days of 2026 are week 53 of 2026, not week 1', () {
      for (var day = 28; day <= 31; day++) {
        expect(weekOf(DateTime(2026, 12, day), isoWeekRules), (
          number: 53,
          year: 2026,
        ));
      }
      expect(weekOf(DateTime(2027, 1, 3), isoWeekRules), (
        number: 53,
        year: 2026,
      ));
      expect(weekOf(DateTime(2027, 1, 4), isoWeekRules), (
        number: 1,
        year: 2027,
      ));
      expect(weekOf(DateTime(2026, 12, 27), isoWeekRules), (
        number: 52,
        year: 2026,
      ));
    });

    test('the displayed week of Dec 28, 2026 is week 53 for both week '
        'starts', () {
      // Monday start shows Dec 28 - Jan 3, Sunday start Dec 27 - Jan 2.
      expect(weekOfWeekStarting(DateTime(2026, 12, 28), isoWeekRules), (
        number: 53,
        year: 2026,
      ));
      expect(weekOfWeekStarting(DateTime(2026, 12, 27), isoWeekRules), (
        number: 53,
        year: 2026,
      ));
    });

    test('week 1 can start in the previous year', () {
      // Jan 1, 2025 is a Wednesday: Dec 30, 2024 starts week 1 of 2025.
      expect(weekOf(DateTime(2024, 12, 30), isoWeekRules), (
        number: 1,
        year: 2025,
      ));
      expect(weekOf(DateTime(2024, 12, 29), isoWeekRules), (
        number: 52,
        year: 2024,
      ));
    });

    test('only years starting on Thursday (or leap years on Wednesday) '
        'have 53 weeks', () {
      final longYears = [
        for (var year = 2000; year <= 2040; year++)
          if (weekOf(DateTime(year, 12, 28), isoWeekRules).number == 53) year,
      ];
      expect(longYears, [2004, 2009, 2015, 2020, 2026, 2032, 2037]);
    });
  });

  group('US (en-US)', () {
    test('Dec 31, 2026 is week 1 of 2027', () {
      expect(weekOf(DateTime(2026, 12, 31), usWeekRules), (
        number: 1,
        year: 2027,
      ));
      expect(weekOf(DateTime(2026, 12, 26), usWeekRules), (
        number: 52,
        year: 2026,
      ));
      expect(weekOf(DateTime(2027, 1, 3), usWeekRules), (
        number: 2,
        year: 2027,
      ));
    });
  });

  test('minimal days 7: week 1 is the first full week', () {
    const rules = (firstWeekday: DateTime.monday, minimalDays: 7);
    // Jan 4, 2027 is the first Monday.
    expect(weekOf(DateTime(2027, 1, 4), rules), (number: 1, year: 2027));
    // Week 1 of 2026 began Jan 5 (Jan 1 was a Thursday).
    expect(weekOf(DateTime(2027, 1, 3), rules), (number: 52, year: 2026));
  });
}
