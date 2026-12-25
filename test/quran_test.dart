import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qibli/services/quran_service.dart';

void main() {
  final quran = parseQuran(File(QuranService.asset).readAsStringSync());
  final surahs = quran.surahs;

  test('bundled Quran text is complete', () {
    expect(surahs.length, 114);
    expect(surahs.fold<int>(0, (sum, surah) => sum + surah.ayahs.length), 6236);
    expect(surahs[1].latinName, 'Al-Baqarah');
    expect(surahs[1].ayahs.length, 286);
    expect(surahs[1].meccan, isFalse);
    expect(surahs.last.ayahs.length, 6);
  });

  test('asset uses Unicode open tanween and has no stray footnote numbers', () {
    final legacy = RegExp('[\u0656\u0657\u065e]');
    final footnote = RegExp(r'\d\)');
    for (final surah in surahs) {
      for (final ayah in surah.ayahs) {
        expect(legacy.hasMatch(ayah.arabic), isFalse, reason: '${surah.number}');
        expect(footnote.hasMatch(ayah.translation), isFalse, reason: '${surah.number}');
      }
    }
    // Al-Baqarah 2:3 had "menginfakkan6)".
    expect(surahs[1].ayahs[2].translation, contains('menginfakkan sebagian'));
  });

  test('juz boundaries follow the Madani division', () {
    expect(juzStarts.length, 30);
    expect(juzOf((surah: 1, ayah: 1)), 1);
    expect(juzOf((surah: 2, ayah: 141)), 1);
    expect(juzOf((surah: 2, ayah: 142)), 2);
    expect(juzOf((surah: 77, ayah: 50)), 29);
    expect(juzOf((surah: 114, ayah: 6)), 30);
    expect(juzStartingAt((surah: 2, ayah: 253)), 3);
    expect(juzStartingAt((surah: 2, ayah: 254)), isNull);
    for (final start in juzStarts) {
      expect(start.ayah, lessThanOrEqualTo(surahs[start.surah - 1].ayahs.length));
    }
  });

  test('Madani pages cover every ayah once', () {
    expect(quran.pageCount, 604);
    expect(quran.ayahCount, 6236);
    expect(quran.ayahsOn(1).length, 7);
    expect(quran.pageOf((surah: 1, ayah: 7)), 1);
    expect(quran.pageOf((surah: 2, ayah: 1)), 2);
    expect(quran.pageOf((surah: 2, ayah: 142)), 22);
    expect(quran.pageOf((surah: 2, ayah: 255)), 42);
    expect(quran.pageOf((surah: 114, ayah: 6)), 604);
    // The last page holds Al-Ikhlas, Al-Falaq and An-Nas.
    expect(quran.ayahsOn(604).length, 4 + 5 + 6);
    var total = 0;
    for (var page = 1; page <= quran.pageCount; page++) {
      final ayahs = quran.ayahsOn(page);
      expect(quran.pageOf(ayahs.first), page);
      expect(quran.pageOf(ayahs.last), page);
      total += ayahs.length;
    }
    expect(total, 6236);
    expect(quran.positionAt(quran.indexOf((surah: 2, ayah: 255))), (surah: 2, ayah: 255));
  });
}
