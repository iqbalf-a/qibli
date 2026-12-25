import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../constants/theme.dart';
import '../providers/settings_provider.dart';
import '../providers/theme_provider.dart';
import '../services/quran_service.dart';
import '../widgets/app_widgets.dart';
import 'quran_screen.dart';

/// Reads the Quran from [position], one ayah per row or by mushaf page.
/// The ayah at the top of the screen, or the first ayah of the page, is
/// saved as the last read position.
class QuranReaderScreen extends StatefulWidget {
  final Quran quran;
  final QuranPosition position;

  const QuranReaderScreen({
    super.key,
    required this.quran,
    required this.position,
  });

  @override
  State<QuranReaderScreen> createState() => _QuranReaderScreenState();
}

class _QuranReaderScreenState extends State<QuranReaderScreen> {
  /// Where the current mode opened; it changes only when the mode or the
  /// surah changes, so scrolling never rebuilds the list.
  late QuranPosition _opened = widget.position;

  /// The ayah being read now.
  late QuranPosition _position = widget.position;
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    _scheduleSave();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    QuranService.saveLastRead(_position);
    super.dispose();
  }

  void _onRead(QuranPosition position) {
    if (position == _position) return;
    final surahChanged = position.surah != _position.surah;
    _position = position;
    _scheduleSave();
    // The title shows the surah being read.
    if (surahChanged) setState(() {});
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    final position = _position;
    _saveTimer = Timer(
      const Duration(milliseconds: 800),
      () => QuranService.saveLastRead(position),
    );
  }

  void _setPageMode(bool pageMode) {
    setState(() => _opened = _position);
    context.read<SettingsProvider>().updateQuranPageMode(pageMode);
  }

  void _openSurah(int number) {
    setState(() {
      _position = (
        surah: number,
        ayah: 1,
      );
      _opened = _position;
    });
    _scheduleSave();
  }

  @override
  Widget build(BuildContext context) {
    final appTheme = context.watch<ThemeProvider>().theme;
    final pageMode = context.select<SettingsProvider, bool>(
      (settings) => settings.quranPageMode,
    );
    final showTranslation = context.select<SettingsProvider, bool>(
      (settings) => settings.quranTranslation,
    );

    return Scaffold(
      backgroundColor: appTheme.bg0,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(appTheme, pageMode),
            Expanded(
              child: pageMode
                  ? _PageReader(
                      key: ValueKey('page-${widget.quran.pageOf(_opened)}'),
                      quran: widget.quran,
                      appTheme: appTheme,
                      initialPage: widget.quran.pageOf(_opened),
                      onRead: _onRead,
                    )
                  : _AyahReader(
                      key: ValueKey('ayah-${_opened.surah}-${_opened.ayah}'),
                      quran: widget.quran,
                      appTheme: appTheme,
                      opened: _opened,
                      showTranslation: showTranslation,
                      onRead: _onRead,
                      onOpenSurah: _openSurah,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppTheme appTheme, bool pageMode) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              Icons.chevron_left,
              color: appTheme.textMute,
            ),
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Text(
              widget.quran.surahOf(_position).latinName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: appTheme.text,
              ),
            ),
          ),
          QuranModeToggle(
            appTheme: appTheme,
            labels: const ['Ayah', 'Page'],
            selected: pageMode ? 1 : 0,
            onSelect: (index) => _setPageMode(index == 1),
          ),
        ],
      ),
    );
  }
}

/// One surah, one ayah per row, with the translation when it is on.
class _AyahReader extends StatefulWidget {
  final Quran quran;
  final AppTheme appTheme;
  final QuranPosition opened;
  final bool showTranslation;
  final ValueChanged<QuranPosition> onRead;
  final ValueChanged<int> onOpenSurah;

  const _AyahReader({
    super.key,
    required this.quran,
    required this.appTheme,
    required this.opened,
    required this.showTranslation,
    required this.onRead,
    required this.onOpenSurah,
  });

  @override
  State<_AyahReader> createState() => _AyahReaderState();
}

class _AyahReaderState extends State<_AyahReader> {
  final _positions = ItemPositionsListener.create();

  Surah get _surah => widget.quran.surahOf(widget.opened);

  @override
  void initState() {
    super.initState();
    _positions.itemPositions.addListener(_onScroll);
  }

  @override
  void dispose() {
    _positions.itemPositions.removeListener(_onScroll);
    super.dispose();
  }

  /// Item 0 is the surah card, items 1..n are the ayahs, then the footer.
  void _onScroll() {
    final shown = _positions.itemPositions.value
        .where((item) => item.itemTrailingEdge > 0.02)
        .map((item) => item.index);
    if (shown.isEmpty) return;
    final top = shown.reduce((a, b) => a < b ? a : b);
    widget.onRead((
      surah: _surah.number,
      ayah: top.clamp(1, _surah.ayahs.length),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final surah = _surah;
    final appTheme = widget.appTheme;
    return ScrollablePositionedList.builder(
      itemCount: surah.ayahs.length + 2,
      initialScrollIndex: widget.opened.ayah <= 1 ? 0 : widget.opened.ayah,
      itemPositionsListener: _positions,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _SurahCard(
            appTheme: appTheme,
            surah: surah,
            bismillah: widget.quran.surahs.first.ayahs.first.arabic,
          );
        }
        if (index > surah.ayahs.length) return _buildFooter(appTheme, surah);
        return _AyahRow(
          appTheme: appTheme,
          surah: surah.number,
          number: index,
          ayah: surah.ayahs[index - 1],
          juz: juzStartingAt((
            surah: surah.number,
            ayah: index,
          )),
          showTranslation: widget.showTranslation,
        );
      },
    );
  }

  Widget _buildFooter(AppTheme appTheme, Surah surah) {
    if (surah.number >= widget.quran.surahs.length) {
      return const SizedBox(height: AppSpacing.xxl);
    }
    final next = widget.quran.surahs[surah.number];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      child: Center(
        child: BorderIconButton(
          appTheme: appTheme,
          label: 'NEXT · ${next.latinName.toUpperCase()}',
          padding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 10,
          ),
          onTap: () => widget.onOpenSurah(next.number),
        ),
      ),
    );
  }
}

/// The surah's opening card, styled like the next prayer card.
class _SurahCard extends StatelessWidget {
  final AppTheme appTheme;
  final Surah surah;
  final String bismillah;

  const _SurahCard({
    required this.appTheme,
    required this.surah,
    required this.bismillah,
  });

  @override
  Widget build(BuildContext context) {
    // Al-Fatihah's first ayah is the basmala, and At-Tawbah has none.
    final showBismillah = surah.number != 1 && surah.number != 9;
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: quranCardDecoration(appTheme),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SURAH ${surah.number}',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: appTheme.accent,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      surah.meaning,
                      style: GoogleFonts.nunito(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: appTheme.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${surah.ayahs.length} ayahs · '
                      '${surah.meccan ? 'Meccan' : 'Medinan'}',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: appTheme.textDim,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                surah.arabicName,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: quranArabicFont,
                  fontSize: 34,
                  color: appTheme.accent,
                ),
              ),
            ],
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

class _AyahRow extends StatelessWidget {
  final AppTheme appTheme;
  final int surah;
  final int number;
  final Ayah ayah;
  final int? juz;
  final bool showTranslation;

  const _AyahRow({
    required this.appTheme,
    required this.surah,
    required this.number,
    required this.ayah,
    required this.juz,
    required this.showTranslation,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
      ),
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.md,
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
              Text(
                '$surah:$number',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: appTheme.accentSoft,
                  letterSpacing: 1,
                ),
              ),
              if (juz != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '·  JUZ $juz',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: appTheme.accent,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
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
            const SizedBox(height: AppSpacing.xs),
            Text(
              ayah.translation,
              style: GoogleFonts.inter(
                fontSize: 13,
                height: 1.6,
                color: appTheme.textDim,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The 604 Madani pages, turned right to left like a mushaf.
class _PageReader extends StatefulWidget {
  final Quran quran;
  final AppTheme appTheme;
  final int initialPage;
  final ValueChanged<QuranPosition> onRead;

  const _PageReader({
    super.key,
    required this.quran,
    required this.appTheme,
    required this.initialPage,
    required this.onRead,
  });

  @override
  State<_PageReader> createState() => _PageReaderState();
}

class _PageReaderState extends State<_PageReader> {
  late final _controller = PageController(
    initialPage: widget.initialPage - 1,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: _controller,
      // Page 2 lies to the left of page 1, as in a printed mushaf.
      reverse: true,
      itemCount: widget.quran.pageCount,
      onPageChanged: (index) => widget.onRead(
        widget.quran.pageStarts[index],
      ),
      itemBuilder: (context, index) => _MushafPage(
        quran: widget.quran,
        appTheme: widget.appTheme,
        page: index + 1,
      ),
    );
  }
}

/// Arabic-Indic digits, as printed in the ayah markers.
String arabicDigits(int number) => String.fromCharCodes(
      number.toString().codeUnits.map((unit) => unit - 0x30 + 0x660),
    );

class _MushafPage extends StatelessWidget {
  final Quran quran;
  final AppTheme appTheme;
  final int page;

  const _MushafPage({
    required this.quran,
    required this.appTheme,
    required this.page,
  });

  @override
  Widget build(BuildContext context) {
    final ayahs = quran.ayahsOn(page);
    final first = ayahs.first;
    final blocks = <Widget>[];
    var run = <QuranPosition>[];

    void flush() {
      if (run.isEmpty) return;
      blocks.add(_paragraph(run));
      run = [];
    }

    for (final position in ayahs) {
      if (position.ayah == 1) {
        flush();
        blocks.add(
          _SurahBanner(
            appTheme: appTheme,
            surah: quran.surahOf(position),
            bismillah: quran.surahs.first.ayahs.first.arabic,
          ),
        );
      }
      run.add(position);
    }
    flush();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: appTheme.bg1,
          border: Border.all(
            color: appTheme.line,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'JUZ ${juzOf(first)}',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: appTheme.accentSoft,
                    letterSpacing: 1,
                  ),
                ),
                Text(
                  quran.surahOf(ayahs.last).latinName,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: appTheme.textMute,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ...blocks,
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: Text(
                '$page',
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: appTheme.textMute,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Consecutive ayahs of one surah as flowing text with ayah markers.
  Widget _paragraph(List<QuranPosition> positions) {
    return Text.rich(
      TextSpan(
        children: [
          for (final position in positions) ...[
            TextSpan(
              text: '${quran.ayahAt(position).arabic} ',
            ),
            TextSpan(
              text: '\u06dd${arabicDigits(position.ayah)} ',
              style: TextStyle(
                color: appTheme.accent,
              ),
            ),
          ],
        ],
      ),
      textAlign: TextAlign.justify,
      textDirection: TextDirection.rtl,
      style: TextStyle(
        fontFamily: quranArabicFont,
        fontSize: 23,
        height: 2.05,
        color: appTheme.text,
      ),
    );
  }
}

/// Where a surah begins on a page: its name, then the basmala.
class _SurahBanner extends StatelessWidget {
  final AppTheme appTheme;
  final Surah surah;
  final String bismillah;

  const _SurahBanner({
    required this.appTheme,
    required this.surah,
    required this.bismillah,
  });

  @override
  Widget build(BuildContext context) {
    final showBismillah = surah.number != 1 && surah.number != 9;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.sm,
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: appTheme.accent.withValues(alpha: 0.08),
              border: Border.all(
                color: appTheme.accent.withValues(alpha: 0.35),
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              surah.arabicName,
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: quranArabicFont,
                fontSize: 24,
                color: appTheme.accent,
              ),
            ),
          ),
          if (showBismillah)
            Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.sm,
              ),
              child: Text(
                bismillah,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: quranArabicFont,
                  fontSize: 22,
                  color: appTheme.text,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
