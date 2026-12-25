import 'package:flutter/material.dart';

import 'theme.dart';

/// The colors of the Quran reader: the app's theme, or one of its own.
enum QuranReadingTheme {
  app('app', 'App'),
  light('light', 'Light'),
  sepia('sepia', 'Sepia'),
  dark('dark', 'Dark');

  final String key;
  final String label;

  const QuranReadingTheme(this.key, this.label);

  static QuranReadingTheme fromKey(String? key) {
    return values.firstWhere(
      (theme) => theme.key == key,
      orElse: () => app,
    );
  }

  /// The reader's colors; [app] is the theme the rest of the app uses.
  AppTheme colors(AppTheme app) {
    return switch (this) {
      QuranReadingTheme.app => app,
      QuranReadingTheme.light => _paper,
      QuranReadingTheme.sepia => _sepia,
      QuranReadingTheme.dark => _night,
    };
  }
}

/// White paper with dark ink.
const _paper = AppTheme(
  key: 'quran-light',
  name: 'Light',
  isDark: false,
  bg0: Color(0xFFFAFAF7),
  bg1: Color(0xFFFFFFFF),
  bg2: Color(0xFFEFEFEA),
  bg3: Color(0xFFE0E0DA),
  line: Color(0x14000000),
  lineStrong: Color(0x2E000000),
  text: Color(0xFF1B1B18),
  textDim: Color(0xFF3A3A36),
  textMute: Color(0xFF6B6B65),
  accent: Color(0xFF1B7A4E),
  accentSoft: Color(0xFF2E9E6B),
  accentDeep: Color(0xFFDFF0E8),
  accentGlow: Color(0x1A1B7A4E),
  shadow: Color(0xFF000000),
  swatches: [
    Color(0xFFFFFFFF),
    Color(0xFFE0E0DA),
    Color(0xFF1B7A4E),
    Color(0xFFDFF0E8),
  ],
  cardGradient: [
    Color(0xFFFFFFFF),
    Color(0xFFF1F7F3),
  ],
  cardBorder: Color(0x14000000),
  cardShadowOpacity: 0.04,
  cardShadowRadius: 4,
  cardShadowOffsetY: 1,
  cardElevation: 1,
  rowActiveBg: Color(0xFFDFF0E8),
  compassGradient: [
    Color(0xFFFFFFFF),
    Color(0xFFDFF0E8),
  ],
  calendarCardBg: Color(0xFFF6F8F6),
  navBtnBg: Color(0xFFEFEFEA),
  toggleTrackBg: Color(0xFFEFEFEA),
  toggleThumbBg: Color(0xFFDFF0E8),
  rowIconBg: Color(0xFFDFF0E8),
);

/// Cream paper with brown ink, like a printed mushaf.
const _sepia = AppTheme(
  key: 'quran-sepia',
  name: 'Sepia',
  isDark: false,
  bg0: Color(0xFFF4ECD8),
  bg1: Color(0xFFFBF4E2),
  bg2: Color(0xFFEADFC4),
  bg3: Color(0xFFDCCDA9),
  line: Color(0x1F5A4320),
  lineStrong: Color(0x385A4320),
  text: Color(0xFF3B2F1E),
  textDim: Color(0xFF5A4A33),
  textMute: Color(0xFF84725A),
  accent: Color(0xFF8B5A2B),
  accentSoft: Color(0xFFA8743F),
  accentDeep: Color(0xFFEADBC0),
  accentGlow: Color(0x1A8B5A2B),
  shadow: Color(0xFF3B2F1E),
  swatches: [
    Color(0xFFFBF4E2),
    Color(0xFFDCCDA9),
    Color(0xFF8B5A2B),
    Color(0xFFEADBC0),
  ],
  cardGradient: [
    Color(0xFFFBF4E2),
    Color(0xFFF1E5C9),
  ],
  cardBorder: Color(0x1F5A4320),
  cardShadowOpacity: 0.05,
  cardShadowRadius: 4,
  cardShadowOffsetY: 1,
  cardElevation: 1,
  rowActiveBg: Color(0xFFEADBC0),
  compassGradient: [
    Color(0xFFFBF4E2),
    Color(0xFFEADBC0),
  ],
  calendarCardBg: Color(0xFFF7EEDA),
  navBtnBg: Color(0xFFEADFC4),
  toggleTrackBg: Color(0xFFEADFC4),
  toggleThumbBg: Color(0xFFDCCDA9),
  rowIconBg: Color(0xFFEADBC0),
);

/// Near black with soft white ink, for reading at night.
const _night = AppTheme(
  key: 'quran-dark',
  name: 'Dark',
  isDark: true,
  bg0: Color(0xFF0E0E10),
  bg1: Color(0xFF17171A),
  bg2: Color(0xFF202024),
  bg3: Color(0xFF2C2C31),
  line: Color(0x1FFFFFFF),
  lineStrong: Color(0x33FFFFFF),
  text: Color(0xFFECECEC),
  textDim: Color(0xFFC4C4C4),
  textMute: Color(0xFF8A8A8F),
  accent: Color(0xFF4FC59A),
  accentSoft: Color(0xFF7AD9B5),
  accentDeep: Color(0xFF1B3A30),
  accentGlow: Color(0x334FC59A),
  shadow: Color(0xFF000000),
  swatches: [
    Color(0xFF17171A),
    Color(0xFF2C2C31),
    Color(0xFF4FC59A),
    Color(0xFF1B3A30),
  ],
  cardGradient: [
    Color(0xFF1C1C20),
    Color(0xFF17171A),
  ],
  cardBorder: Color(0x1FFFFFFF),
  cardShadowOpacity: 0.3,
  cardShadowRadius: 8,
  cardShadowOffsetY: 2,
  cardElevation: 2,
  rowActiveBg: Color(0xFF202024),
  compassGradient: [
    Color(0xFF1C1C20),
    Color(0xFF0E0E10),
  ],
  calendarCardBg: Color(0xFF17171A),
  navBtnBg: Color(0xFF202024),
  toggleTrackBg: Color(0xFF202024),
  toggleThumbBg: Color(0xFF2C2C31),
  rowIconBg: Color(0xFF202024),
);
