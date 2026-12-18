import 'package:flutter_test/flutter_test.dart';
import 'package:qibli/utils/hijri_utils.dart';

// Run with a DST time zone (CI uses TZ=Europe/Berlin) so the 23- and
// 25-hour days below actually occur.
void main() {
  test('Gregorian -> Hijri -> Gregorian round-trips for 40 years', () {
    var date = DateTime(2000, 1, 1);
    while (date.year < 2040) {
      final hijri = gregorianToHijri(date);
      expect(hijriToGregorian(hijri.year, hijri.month, hijri.day), date);
      expect(hijri.day, lessThanOrEqualTo(daysInHijriMonth(hijri.year, hijri.month)));
      date = addCalendarDays(date, 1);
    }
  });

  test('calendar days stay on the right date across DST changes', () {
    // Europe: clocks go back on 25 Oct 2026 and forward on 29 Mar 2026.
    expect(addCalendarDays(DateTime(2026, 10, 25), 1), DateTime(2026, 10, 26));
    expect(addCalendarDays(DateTime(2026, 3, 30), -1), DateTime(2026, 3, 29));
    expect(
      formatHijriDate(DateTime(2026, 10, 25), offset: 1),
      formatHijriDate(DateTime(2026, 10, 26)),
    );
  });

  test('Gregorian grid applies the Hijri offset on DST days', () {
    final cells = buildGregorianGrid(2026, 10, hijriOffset: 1);
    final oct25 = cells.firstWhere((c) => c?.gregorianDate.day == 25)!;
    final expected = gregorianToHijri(DateTime(2026, 10, 26));
    expect(oct25.hijriDate.day, expected.day);
  });

  test('Hijri and Gregorian grids agree for every Hijri offset', () {
    for (var offset = -2; offset <= 2; offset++) {
      for (var month = 1; month <= 12; month++) {
        final hijriCells = buildHijriGrid(1448, month, hijriOffset: offset)
            .whereType<CalendarCell>();
        for (final cell in hijriCells) {
          final shown = gregorianToHijri(
            addCalendarDays(cell.gregorianDate, offset),
          );
          expect(
            (shown.year, shown.month, shown.day),
            (cell.hijriDate.year, cell.hijriDate.month, cell.hijriDate.day),
          );
        }
      }
    }
  });

  test('Hijri grid starts on the weekday of its offset first day', () {
    final cells = buildHijriGrid(1448, 9, hijriOffset: 1);
    final first = cells.whereType<CalendarCell>().first;
    expect(cells.indexOf(first), first.gregorianDate.weekday % 7);
    expect(
      first.gregorianDate,
      addCalendarDays(hijriToGregorian(1448, 9, 1), -1),
    );
  });
}
