import 'package:flutter/painting.dart';

import 'quran_service.dart';

/// The tajweed rules in the Quran asset, in the order of their indices
/// there (see tool/quran/tajweed.py).
enum TajweedRule {
  ghunnah(TajweedGroup.ghunnah),
  ikhfa(TajweedGroup.ikhfa),
  ikhfaShafawi(TajweedGroup.ikhfa),
  idghaamGhunnah(TajweedGroup.idgham),
  idghaamShafawi(TajweedGroup.idgham),
  idghaamNoGhunnah(TajweedGroup.idghamNoGhunnah),
  idghaamMutajanisayn(TajweedGroup.idghamNoGhunnah),
  idghaamMutaqaribayn(TajweedGroup.idghamNoGhunnah),
  iqlab(TajweedGroup.iqlab),
  qalqalah(TajweedGroup.qalqalah),
  madd2(TajweedGroup.madd2),
  madd246(TajweedGroup.madd2),
  maddMunfasil(TajweedGroup.madd45),
  maddMuttasil(TajweedGroup.madd45),
  madd6(TajweedGroup.madd6),
  hamzatWasl(TajweedGroup.silent),
  lamShamsiyyah(TajweedGroup.silent),
  silent(TajweedGroup.silent);

  final TajweedGroup group;

  const TajweedRule(this.group);
}

/// Rules that share a color.
enum TajweedGroup {
  ghunnah(
    'Ghunnah',
    Color(0xFFFB923C),
    Color(0xFFC2410C),
  ),
  ikhfa(
    'Ikhfa',
    Color(0xFFC084FC),
    Color(0xFF7E22CE),
  ),
  idgham(
    'Idgham',
    Color(0xFF4ADE80),
    Color(0xFF15803D),
  ),
  idghamNoGhunnah(
    'Idgham without ghunnah',
    Color(0xFF2DD4BF),
    Color(0xFF0F766E),
  ),
  iqlab(
    'Iqlab',
    Color(0xFFF472B6),
    Color(0xFFBE185D),
  ),
  qalqalah(
    'Qalqalah',
    Color(0xFF38BDF8),
    Color(0xFF0369A1),
  ),
  madd2(
    'Madd 2',
    Color(0xFFFACC15),
    Color(0xFFA16207),
  ),
  madd45(
    'Madd 4–5',
    Color(0xFFF87171),
    Color(0xFFDC2626),
  ),
  madd6(
    'Madd 6',
    Color(0xFFDC2626),
    Color(0xFF7F1D1D),
  ),
  silent(
    'Not pronounced',
    Color(0xFF7D8590),
    Color(0xFFA8A29E),
  );

  final String label;
  final Color _dark;
  final Color _light;

  const TajweedGroup(this.label, this._dark, this._light);

  /// The group's color on a dark or a light background.
  Color color({
    required bool dark,
  }) {
    return dark ? _dark : _light;
  }
}

final _groupsOf = Expando<List<TajweedGroup?>>();

/// The group of each code unit of [ayah]'s Arabic, or null.
List<TajweedGroup?> _groups(Ayah ayah) {
  return _groupsOf[ayah] ??= () {
    final groups = List<TajweedGroup?>.filled(ayah.arabic.length, null);
    final marks = ayah.tajweed;
    for (var i = 0; i + 2 < marks.length; i += 3) {
      final rule = marks[i];
      if (rule < 0 || rule >= TajweedRule.values.length) continue;
      final end = marks[i + 2].clamp(0, groups.length);
      for (var at = marks[i + 1]; at < end; at++) {
        groups[at] = TajweedRule.values[rule].group;
      }
    }
    return groups;
  }();
}

/// [ayah]'s Arabic from [start] to [end], split into runs, with each run
/// of a tajweed rule colored. Runs outside a rule take the parent style.
List<TextSpan> tajweedSpans(
  Ayah ayah, {
  required bool dark,
  int start = 0,
  int? end,
}) {
  final text = ayah.arabic;
  final stop = end ?? text.length;
  final groups = _groups(ayah);
  final spans = <TextSpan>[];
  var from = start;
  while (from < stop) {
    final group = groups[from];
    var to = from + 1;
    while (to < stop && groups[to] == group) {
      to++;
    }
    spans.add(
      TextSpan(
        text: text.substring(from, to),
        style: group == null
            ? null
            : TextStyle(
                color: group.color(
                  dark: dark,
                ),
              ),
      ),
    );
    from = to;
  }
  return spans;
}
