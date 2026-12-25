import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../constants/theme.dart';
import '../providers/settings_provider.dart';
import '../providers/theme_provider.dart';
import '../services/quran_service.dart';
import 'quran_screen.dart';

/// Reads one surah, starting at [ayah]. The ayah at the top of the screen is
/// saved as the last read position.
class QuranReaderScreen extends StatefulWidget {
  final List<Surah> surahs;
  final int surahNumber;
  final int ayah;

  const QuranReaderScreen({
    super.key,
    required this.surahs,
    required this.surahNumber,
    this.ayah = 1,
  });

  @override
  State<QuranReaderScreen> createState() => _QuranReaderScreenState();
}

class _QuranReaderScreenState extends State<QuranReaderScreen> {
  late int _surahNumber = widget.surahNumber;
  late int _startAyah = widget.ayah;
  final _positions = ItemPositionsListener.create();
  Timer? _saveTimer;
  QuranPosition? _visible;

  Surah get _surah => widget.surahs[_surahNumber - 1];

  @override
  void initState() {
    super.initState();
    _positions.itemPositions.addListener(_onScroll);
    _remember((
      surah: _surahNumber,
      ayah: _startAyah,
    ));
  }

  @override
  void dispose() {
    _positions.itemPositions.removeListener(_onScroll);
    _saveTimer?.cancel();
    final visible = _visible;
    if (visible != null) QuranService.saveLastRead(visible);
    super.dispose();
  }

  /// Item 0 is the surah header, items 1..n are the ayahs, then the footer.
  void _onScroll() {
    final shown = _positions.itemPositions.value
        .where((item) => item.itemTrailingEdge > 0.02)
        .map((item) => item.index);
    if (shown.isEmpty) return;
    final top = shown.reduce((a, b) => a < b ? a : b);
    _remember((
      surah: _surahNumber,
      ayah: top.clamp(1, _surah.ayahs.length),
    ));
  }

  void _remember(QuranPosition position) {
    if (_visible == position) return;
    _visible = position;
    _saveTimer?.cancel();
    _saveTimer = Timer(
      const Duration(milliseconds: 800),
      () => QuranService.saveLastRead(position),
    );
  }

  void _openSurah(int number) {
    setState(() {
      _surahNumber = number;
      _startAyah = 1;
    });
    _remember((
      surah: number,
      ayah: 1,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final appTheme = context.watch<ThemeProvider>().theme;
    final showTranslation = context.select<SettingsProvider, bool>(
      (settings) => settings.quranTranslation,
    );
    final surah = _surah;

    return Scaffold(
      backgroundColor: appTheme.bg0,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(appTheme, surah),
            Expanded(
              child: ScrollablePositionedList.builder(
                // A new list per surah, so it opens at that surah's start.
                key: ValueKey(_surahNumber),
                itemCount: surah.ayahs.length + 2,
                initialScrollIndex: _startAyah <= 1 ? 0 : _startAyah,
                itemPositionsListener: _positions,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _SurahHeader(
                      appTheme: appTheme,
                      surah: surah,
                      bismillah: widget.surahs.first.ayahs.first.arabic,
                    );
                  }
                  if (index > surah.ayahs.length) {
                    return _buildFooter(appTheme, surah);
                  }
                  return _AyahTile(
                    appTheme: appTheme,
                    number: index,
                    ayah: surah.ayahs[index - 1],
                    juz: juzStartingAt((
                      surah: surah.number,
                      ayah: index,
                    )),
                    showTranslation: showTranslation,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(AppTheme appTheme, Surah surah) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: appTheme.line,
          ),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              Icons.arrow_back,
              color: appTheme.text,
            ),
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  surah.latinName,
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: appTheme.text,
                  ),
                ),
                Text(
                  '${surah.meaning} · ${surah.ayahs.length} ayahs',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appTheme.bodySmall(appTheme.textMute),
                ),
              ],
            ),
          ),
          Text(
            surah.arabicName,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: quranArabicFont,
              fontSize: 22,
              color: appTheme.accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(AppTheme appTheme, Surah surah) {
    if (surah.number >= widget.surahs.length) {
      return const SizedBox(height: AppSpacing.xxl);
    }
    final next = widget.surahs[surah.number];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      child: OutlinedButton.icon(
        onPressed: () => _openSurah(next.number),
        icon: Icon(
          Icons.arrow_forward,
          size: 16,
          color: appTheme.accent,
        ),
        label: Text(
          'Next · ${next.latinName}',
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: appTheme.accent,
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: BorderSide(
            color: appTheme.accent,
          ),
          padding: const EdgeInsets.symmetric(
            vertical: 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}

class _SurahHeader extends StatelessWidget {
  final AppTheme appTheme;
  final Surah surah;
  final String bismillah;

  const _SurahHeader({
    required this.appTheme,
    required this.surah,
    required this.bismillah,
  });

  @override
  Widget build(BuildContext context) {
    // Al-Fatihah's first ayah is the basmala, and At-Tawbah has none.
    final showBismillah = surah.number != 1 && surah.number != 9;
    return Container(
      margin: const EdgeInsets.all(AppSpacing.lg),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.lg,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: appTheme.cardGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: appTheme.cardBorder,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Text(
            surah.arabicName,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: quranArabicFont,
              fontSize: 34,
              color: appTheme.accent,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${surah.latinName} · ${surah.meaning}',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: appTheme.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${surah.ayahs.length} ayahs · ${surah.meccan ? 'Meccan' : 'Medinan'}',
            style: appTheme.bodySmall(appTheme.textMute),
          ),
          if (showBismillah) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              bismillah,
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: quranArabicFont,
                fontSize: 24,
                height: 1.8,
                color: appTheme.text,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AyahTile extends StatelessWidget {
  final AppTheme appTheme;
  final int number;
  final Ayah ayah;
  final int? juz;
  final bool showTranslation;

  const _AyahTile({
    required this.appTheme,
    required this.number,
    required this.ayah,
    required this.juz,
    required this.showTranslation,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: appTheme.line,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: appTheme.accent.withValues(alpha: 0.6),
                  ),
                ),
                child: Text(
                  '$number',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: appTheme.accent,
                  ),
                ),
              ),
              if (juz != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: appTheme.accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'JUZ $juz',
                    style: appTheme.labelSmall(appTheme.accent),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            ayah.arabic,
            textAlign: TextAlign.right,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: quranArabicFont,
              fontSize: 26,
              height: 2.1,
              color: appTheme.text,
            ),
          ),
          if (showTranslation) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              ayah.translation,
              style: GoogleFonts.inter(
                fontSize: 14,
                height: 1.55,
                color: appTheme.textDim,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
