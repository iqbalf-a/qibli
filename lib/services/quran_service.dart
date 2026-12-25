import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One ayah: Uthmani Arabic text and the Indonesian translation.
class Ayah {
  final String arabic;
  final String translation;

  /// Tajweed rules in [arabic], as flat triples: rule index into
  /// [TajweedRule.values], then the start and end code unit offsets.
  final List<int> tajweed;

  const Ayah({
    required this.arabic,
    required this.translation,
    this.tajweed = const [],
  });
}

class Surah {
  final int number;
  final String arabicName;
  final String latinName;
  final String meaning;
  final bool meccan;
  final List<Ayah> ayahs;

  const Surah({
    required this.number,
    required this.arabicName,
    required this.latinName,
    required this.meaning,
    required this.meccan,
    required this.ayahs,
  });
}

/// A place in the Quran, 1-based.
typedef QuranPosition = ({int surah, int ayah});

/// Where each juz starts, in the standard Madani division.
const List<QuranPosition> juzStarts = [
  (surah: 1, ayah: 1),
  (surah: 2, ayah: 142),
  (surah: 2, ayah: 253),
  (surah: 3, ayah: 93),
  (surah: 4, ayah: 24),
  (surah: 4, ayah: 148),
  (surah: 5, ayah: 82),
  (surah: 6, ayah: 111),
  (surah: 7, ayah: 88),
  (surah: 8, ayah: 41),
  (surah: 9, ayah: 93),
  (surah: 11, ayah: 6),
  (surah: 12, ayah: 53),
  (surah: 15, ayah: 1),
  (surah: 17, ayah: 1),
  (surah: 18, ayah: 75),
  (surah: 21, ayah: 1),
  (surah: 23, ayah: 1),
  (surah: 25, ayah: 21),
  (surah: 27, ayah: 56),
  (surah: 29, ayah: 46),
  (surah: 33, ayah: 31),
  (surah: 36, ayah: 28),
  (surah: 39, ayah: 32),
  (surah: 41, ayah: 47),
  (surah: 46, ayah: 1),
  (surah: 51, ayah: 31),
  (surah: 58, ayah: 1),
  (surah: 67, ayah: 1),
  (surah: 78, ayah: 1),
];

/// The juz (1-30) that contains [position].
int juzOf(QuranPosition position) {
  var juz = 1;
  for (var index = 0; index < juzStarts.length; index++) {
    final start = juzStarts[index];
    final reached = position.surah > start.surah ||
        (position.surah == start.surah && position.ayah >= start.ayah);
    if (!reached) break;
    juz = index + 1;
  }
  return juz;
}

/// The juz that starts exactly at [position], or null.
int? juzStartingAt(QuranPosition position) {
  final index = juzStarts.indexOf(position);
  return index < 0 ? null : index + 1;
}

/// The surahs and the Madani page layout.
class Quran {
  final List<Surah> surahs;

  /// The first ayah of each page; page 1 starts at index 0.
  final List<QuranPosition> pageStarts;

  /// Ayahs before each surah, to turn a position into one running index.
  final List<int> _offsets;

  Quran({
    required this.surahs,
    required this.pageStarts,
  }) : _offsets = _runningTotals(surahs);

  static List<int> _runningTotals(List<Surah> surahs) {
    final offsets = <int>[];
    var total = 0;
    for (final surah in surahs) {
      offsets.add(total);
      total += surah.ayahs.length;
    }
    return offsets;
  }

  int get pageCount => pageStarts.length;

  int get ayahCount => _offsets.last + surahs.last.ayahs.length;

  /// 0-based index of [position] across the whole Quran.
  int indexOf(QuranPosition position) =>
      _offsets[position.surah - 1] + position.ayah - 1;

  QuranPosition positionAt(int index) {
    var surah = surahs.length;
    while (_offsets[surah - 1] > index) {
      surah--;
    }
    return (
      surah: surah,
      ayah: index - _offsets[surah - 1] + 1,
    );
  }

  /// The page (1-604) that shows [position].
  int pageOf(QuranPosition position) {
    final index = indexOf(position);
    var low = 0;
    var high = pageStarts.length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (indexOf(pageStarts[middle]) <= index) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low + 1;
  }

  /// The ayahs on [page], in reading order.
  List<QuranPosition> ayahsOn(int page) {
    final start = indexOf(pageStarts[page - 1]);
    final end = page < pageCount ? indexOf(pageStarts[page]) : ayahCount;
    return [
      for (var index = start; index < end; index++) positionAt(index),
    ];
  }

  Surah surahOf(QuranPosition position) => surahs[position.surah - 1];

  Ayah ayahAt(QuranPosition position) =>
      surahOf(position).ayahs[position.ayah - 1];
}

/// Parses assets/quran/quran.json. Top-level so it can run in an isolate.
Quran parseQuran(String raw) {
  final data = jsonDecode(raw) as Map<String, dynamic>;
  final surahs = data['surahs'] as List;
  return Quran(
    surahs: [
      for (final surah in surahs.cast<Map<String, dynamic>>())
        Surah(
          number: surah['n'] as int,
          arabicName: surah['ar'] as String,
          latinName: surah['latin'] as String,
          meaning: surah['id'] as String,
          meccan: surah['type'] == 'meccan',
          ayahs: [
            for (final ayah in (surah['ayahs'] as List).cast<List>())
              Ayah(
                arabic: ayah[0] as String,
                translation: ayah[1] as String,
                tajweed: ayah.length > 2 ? (ayah[2] as List).cast<int>() : const [],
              ),
          ],
        ),
    ],
    pageStarts: [
      for (final start in (data['pages'] as List).cast<List>())
        (
          surah: start[0] as int,
          ayah: start[1] as int,
        ),
    ],
  );
}

class QuranService {
  static const asset = 'assets/quran/quran.json';
  static const _lastReadKey = 'quran_last_read';

  static Future<Quran>? _quran;

  /// The Quran text and pages, read and parsed once.
  static Future<Quran> load({AssetBundle? bundle}) {
    return _quran ??= _load(bundle ?? rootBundle).catchError((Object error) {
      // Let a later visit try again.
      _quran = null;
      throw error;
    });
  }

  static Future<Quran> _load(AssetBundle bundle) async {
    final raw = await bundle.loadString(
      asset,
      cache: false,
    );
    return compute(parseQuran, raw);
  }

  /// The ayah the reader last showed at the top, once [loadLastRead] ran.
  static final lastRead = ValueNotifier<QuranPosition?>(null);

  static Future<void> loadLastRead() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastReadKey);
    if (raw == null) return;
    try {
      final saved = jsonDecode(raw) as Map<String, dynamic>;
      lastRead.value = (
        surah: saved['surah'] as int,
        ayah: saved['ayah'] as int,
      );
    } catch (_) {}
  }

  static Future<void> saveLastRead(QuranPosition position) async {
    if (lastRead.value == position) return;
    lastRead.value = position;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _lastReadKey,
      jsonEncode({
        'surah': position.surah,
        'ayah': position.ayah,
      }),
    );
  }

  @visibleForTesting
  static void reset() {
    _quran = null;
    lastRead.value = null;
  }
}
