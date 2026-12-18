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
}
