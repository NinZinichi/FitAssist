import 'package:fitassist/core/utils/ph_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Today in the Philippines', () {
    test('4:30 PM world time on Dec 17 is already Dec 18 in Manila', () {
      expect(
        PhDate.today(DateTime.utc(2026, 12, 17, 16, 30)),
        PhDate.day(2026, 12, 18),
      );
    });

    test('3:59 PM world time is still the same day in Manila', () {
      expect(
        PhDate.today(DateTime.utc(2026, 12, 17, 15, 59)),
        PhDate.day(2026, 12, 17),
      );
    });

    test('exactly 4:00 PM world time is midnight in Manila (next day)', () {
      expect(
        PhDate.today(DateTime.utc(2026, 12, 17, 16)),
        PhDate.day(2026, 12, 18),
      );
    });

    test('New Year comes 8 hours earlier in Manila', () {
      expect(
        PhDate.today(DateTime.utc(2026, 12, 31, 16)),
        PhDate.day(2027, 1, 1),
      );
    });

    test('a time given in another zone still gives the Manila date', () {
      // 11 PM on Dec 17 in New York (UTC-5) = 12 noon on Dec 18 in Manila.
      final newYork = DateTime.parse('2026-12-17T23:00:00-05:00');
      expect(PhDate.today(newYork), PhDate.day(2026, 12, 18));
    });

    test('the result is a plain day (no hours)', () {
      final d = PhDate.today(DateTime.utc(2026, 6, 1, 3, 15, 27));
      expect([d.hour, d.minute, d.second, d.isUtc], [0, 0, 0, true]);
    });
  });

  group('Age and 18+', () {
    final today = PhDate.day(2026, 12, 18);

    test('turns 18 today: allowed', () {
      final b = PhDate.day(2008, 12, 18);
      expect(PhDate.ageOn(b, today), 18);
      expect(PhDate.isAdult(b, today), isTrue);
    });

    test('turns 18 tomorrow: not allowed yet', () {
      final b = PhDate.day(2008, 12, 19);
      expect(PhDate.ageOn(b, today), 17);
      expect(PhDate.isAdult(b, today), isFalse);
    });

    test('SPEC worked example age: born 2001-06-15 is 25 on 2026-12-18', () {
      expect(PhDate.ageOn(PhDate.day(2001, 6, 15), today), 25);
    });

    test(
      'born Feb 29: not 18 yet on Feb 28, 18 on Mar 1 (like the database)',
      () {
        final b = PhDate.day(2008, 2, 29);
        final feb28 = PhDate.day(2026, 2, 28);
        final mar1 = PhDate.day(2026, 3, 1);
        expect(PhDate.ageOn(b, feb28), 17);
        expect(PhDate.isAdult(b, feb28), isFalse);
        expect(PhDate.latestAdultBirthdate(feb28), PhDate.day(2008, 2, 28));
        expect(PhDate.ageOn(b, mar1), 18);
        expect(PhDate.isAdult(b, mar1), isTrue);
      },
    );

    test(
      'today is Feb 29: latest 18+ birthdate is Feb 28 of a common year',
      () {
        final leapDay = PhDate.day(2028, 2, 29);
        expect(PhDate.latestAdultBirthdate(leapDay), PhDate.day(2010, 2, 28));
        expect(PhDate.isAdult(PhDate.day(2010, 2, 28), leapDay), isTrue);
        expect(PhDate.isAdult(PhDate.day(2010, 3, 1), leapDay), isFalse);
      },
    );

    test('"18+" and "age is 18 or more" always agree for a whole year', () {
      // Every birthdate around the 18-year line, for every day of 2028
      // (a leap year), must give the same answer both ways.
      for (
        var d = PhDate.day(2028, 1, 1);
        d.year == 2028;
        d = d.add(const Duration(days: 1))
      ) {
        for (var offset = -3; offset <= 3; offset++) {
          final b = PhDate.latestAdultBirthdate(d).add(Duration(days: offset));
          expect(
            PhDate.isAdult(b, d),
            PhDate.ageOn(b, d) >= 18,
            reason: 'today $d, born $b',
          );
        }
      }
    });
  });

  test('database date text', () {
    expect(PhDate.toDb(PhDate.day(2001, 6, 5)), '2001-06-05');
    expect(PhDate.fromDb('2001-06-05'), PhDate.day(2001, 6, 5));
  });
}
