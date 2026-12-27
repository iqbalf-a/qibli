import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../constants/theme.dart';
import '../providers/settings_provider.dart';
import '../services/quran_service.dart';
import '../services/tajweed.dart';
import '../widgets/app_widgets.dart';
import 'quran_reading_sheet.dart';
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
    final appTheme = watchQuranReadingTheme(context);
    final pageMode = context.select<SettingsProvider, bool>(
      (settings) => settings.quranPageMode,
    );
    final showTranslation = context.select<SettingsProvider, bool>(
      (settings) => settings.quranTranslation,
    );
    final textScale = context.select<SettingsProvider, double>(
      (settings) => settings.quranTextScale,
    );
    final tajweed = context.select<SettingsProvider, bool>(
      (settings) => settings.quranTajweed,
    );

    // The reading theme may be light in a dark app, or the other way.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: appTheme.isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: appTheme.isDark ? Brightness.dark : Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: appTheme.bg0,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(appTheme),
              Expanded(
                child: pageMode
                    ? _PageReader(
                        key: ValueKey('page-${widget.quran.pageOf(_opened)}'),
                        quran: widget.quran,
                        appTheme: appTheme,
                        initialPage: widget.quran.pageOf(_opened),
                        textScale: textScale,
                        tajweed: tajweed,
                        onRead: _onRead,
                      )
                    : _AyahReader(
                        key: ValueKey('ayah-${_opened.surah}-${_opened.ayah}'),
                        quran: widget.quran,
                        appTheme: appTheme,
                        opened: _opened,
                        showTranslation: showTranslation,
                        textScale: textScale,
                        tajweed: tajweed,
                        onRead: _onRead,
                        onOpenSurah: _openSurah,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(AppTheme appTheme) {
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
          IconButton(
            icon: Icon(
              Icons.tune_rounded,
              color: appTheme.textDim,
            ),
            tooltip: 'Reading settings',
            onPressed: () => showQuranReadingSheet(
              context: context,
              ayah: widget.quran.ayahAt(_position),
              onPageMode: _setPageMode,
            ),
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
  final double textScale;
  final bool tajweed;
  final ValueChanged<QuranPosition> onRead;
  final ValueChanged<int> onOpenSurah;

  const _AyahReader({
    super.key,
    required this.quran,
    required this.appTheme,
    required this.opened,
    required this.showTranslation,
    required this.textScale,
    required this.tajweed,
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
          textScale: widget.textScale,
          tajweed: widget.tajweed,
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
  final double textScale;
  final bool tajweed;

  const _AyahRow({
    required this.appTheme,
    required this.surah,
    required this.number,
    required this.ayah,
    required this.juz,
    required this.showTranslation,
    required this.textScale,
    required this.tajweed,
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
          Text.rich(
            TextSpan(
              text: tajweed ? null : ayah.arabic,
              children: tajweed
                  ? tajweedSpans(
                      ayah,
                      dark: appTheme.isDark,
                    )
                  : null,
            ),
            textAlign: TextAlign.right,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: quranArabicFont,
              fontSize: quranAyahFont * textScale,
              height: 2.1,
              color: appTheme.text,
            ),
          ),
          if (showTranslation) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              ayah.translation,
              style: GoogleFonts.inter(
                fontSize: quranTranslationFont * textScale,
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
  final double textScale;
  final bool tajweed;
  final ValueChanged<QuranPosition> onRead;

  const _PageReader({
    super.key,
    required this.quran,
    required this.appTheme,
    required this.initialPage,
    required this.textScale,
    required this.tajweed,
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
        textScale: widget.textScale,
        tajweed: widget.tajweed,
      ),
    );
  }
}

/// Arabic-Indic digits, as printed in the ayah markers.
String arabicDigits(int number) => String.fromCharCodes(
      number.toString().codeUnits.map((unit) => unit - 0x30 + 0x660),
    );

/// A surah banner, or consecutive ayahs of one surah shown as one paragraph.
typedef _PageBlock = ({Surah? banner, List<QuranPosition> ayahs});

/// The largest and smallest Arabic size a page may use.
const _maxPageFont = 24.0;
const _minPageFont = 12.0;

/// One mushaf page. The Arabic size is chosen so the whole page fits on
/// screen and the page ends with its last ayah marker, as in print.
class _MushafPage extends StatelessWidget {
  final Quran quran;
  final AppTheme appTheme;
  final int page;

  /// 1 fits the page to the screen; larger sizes scroll down the page.
  final double textScale;
  final bool tajweed;

  const _MushafPage({
    required this.quran,
    required this.appTheme,
    required this.page,
    required this.textScale,
    required this.tajweed,
  });

  List<_PageBlock> _blocks(List<QuranPosition> ayahs) {
    final blocks = <_PageBlock>[];
    var run = <QuranPosition>[];
    for (final position in ayahs) {
      if (position.ayah == 1) {
        if (run.isNotEmpty) {
          blocks.add((
            banner: null,
            ayahs: run,
          ));
        }
        run = [];
        blocks.add((
          banner: quran.surahOf(position),
          ayahs: const [],
        ));
      }
      run.add(position);
    }
    if (run.isNotEmpty) {
      blocks.add((
        banner: null,
        ayahs: run,
      ));
    }
    return blocks;
  }

  @override
  Widget build(BuildContext context) {
    final ayahs = quran.ayahsOn(page);
    final blocks = _blocks(ayahs);
    final layout = _PageLayout(
      quran: quran,
      appTheme: appTheme,
      base: DefaultTextStyle.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      tajweed: tajweed,
    );

    return Padding(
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
                  'JUZ ${juzOf(ayahs.first)}',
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
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final fitted = layout.fitFont(
                    blocks,
                    box.maxWidth,
                    box.maxHeight,
                  );
                  final font = fitted * textScale;
                  final height = layout.height(blocks, font, box.maxWidth);
                  final children = [
                    for (final block in blocks)
                      if (block.banner case final surah?)
                        layout.banner(surah, font)
                      else
                        ...layout.lines(block.ayahs, font, box.maxWidth),
                  ];
                  // A larger text size, a very small screen or a large
                  // system text size can overflow; scroll then, not clip.
                  if (height > box.maxHeight) {
                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    );
                  }
                  // A full page spreads its lines over the whole height, as
                  // in print; a short one, like the last page, sits centered.
                  return Column(
                    mainAxisAlignment: textScale == 1 && fitted < _maxPageFont
                        ? MainAxisAlignment.spaceBetween
                        : MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  );
                },
              ),
            ),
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
}

/// A word of a page, with the ayah marker after it when it ends an ayah.
/// [ayah] and [start] place it in its ayah, for its tajweed colors.
typedef _Word = ({String text, int? endsAyah, Ayah? ayah, int start});

/// Builds a page's banners and lines at a given Arabic size, and measures
/// them with the same styles, so the measured height is the height on
/// screen.
///
/// Like a printed mushaf, every line runs from edge to edge: the words of
/// a paragraph are split into lines of even length, and each line spreads
/// its words over the full width, the last line included.
class _PageLayout {
  final Quran quran;
  final AppTheme appTheme;
  final DefaultTextStyle base;
  final TextScaler textScaler;
  final bool tajweed;

  _PageLayout({
    required this.quran,
    required this.appTheme,
    required this.base,
    required this.textScaler,
    required this.tajweed,
  });

  static const _bannerPadding = AppSpacing.sm;
  static const _bannerInset = 6.0;
  static const _bannerBorder = 1.0;
  static const _lineHeight = 1.95;

  /// Words are measured once at this size; widths scale with the size.
  static const _referenceFont = 100.0;

  /// The least space between two words, as a share of the font size.
  static const _minGap = 0.28;

  final _widths = <String, double>{};
  double? _referenceLineHeight;

  String get _bismillah => quran.surahs.first.ayahs.first.arabic;

  TextStyle _arabic(double size, Color color, [double? height]) {
    return base.style.merge(
      TextStyle(
        fontFamily: quranArabicFont,
        fontSize: size,
        height: height,
        color: color,
      ),
    );
  }

  List<_Word> _words(List<QuranPosition> ayahs) {
    final words = <_Word>[];
    for (final position in ayahs) {
      final ayah = quran.ayahAt(position);
      final parts = ayah.arabic.split(' ');
      final last = parts.lastIndexWhere((part) => part.isNotEmpty);
      var start = 0;
      for (var i = 0; i < parts.length; i++) {
        if (parts[i].isNotEmpty) {
          words.add((
            text: parts[i],
            endsAyah: i == last ? position.ayah : null,
            ayah: ayah,
            start: start,
          ));
        }
        start += parts[i].length + 1;
      }
    }
    return words;
  }

  /// The space before an ayah marker, as a share of the font size.
  static const _markerGap = 0.18;

  /// An ayah marker's width, as a share of the font size: wider for
  /// three digits.
  static double _markerSize(int ayah) => ayah >= 100 ? 1.12 : 0.98;

  /// The word's own letters; an ayah's marker is drawn beside them.
  TextSpan _wordSpan(_Word word, double font, [double stretch = 1]) {
    return TextSpan(
      // Keep the line's height when its words are resized.
      style: _arabic(font * stretch, appTheme.text, _lineHeight / stretch),
      children: [
        if (word.ayah case final source? when tajweed)
          ...tajweedSpans(
            source,
            dark: appTheme.isDark,
            start: word.start,
            end: word.start + word.text.length,
          )
        else
          TextSpan(
            text: word.text,
          ),
      ],
    );
  }

  /// A word as laid out on a line: its letters, then the ayah's marker
  /// if the ayah ends with it.
  Widget _wordWidget(_Word word, double font, double stretch) {
    final text = Text.rich(
      _wordSpan(word, font, stretch),
      textDirection: TextDirection.rtl,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
    );
    final ayah = word.endsAyah;
    if (ayah == null) return text;
    final size = textScaler.scale(font * stretch);
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.rtl,
      // The number sits on the line's baseline, as in a printed mushaf.
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        text,
        SizedBox(
          width: size * _markerGap,
        ),
        _AyahMarker(
          number: ayah,
          size: size * _markerSize(ayah),
          color: appTheme.accent,
        ),
      ],
    );
  }

  TextPainter _painter(InlineSpan span, TextAlign align, TextScaler scaler) {
    return TextPainter(
      text: span,
      textAlign: align,
      textDirection: TextDirection.rtl,
      textScaler: scaler,
      textHeightBehavior: base.textHeightBehavior,
    );
  }

  double _scaled(double font) => textScaler.scale(font) / _referenceFont;

  double _wordWidth(_Word word, double font) {
    final width = _widths.putIfAbsent(word.text, () {
      final painter = _painter(
        _wordSpan(word, _referenceFont),
        TextAlign.start,
        TextScaler.noScaling,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    });
    final ayah = word.endsAyah;
    final marker = ayah == null ? 0.0 : (_markerGap + _markerSize(ayah)) * _referenceFont;
    return (width + marker) * _scaled(font);
  }

  double _lineHeightAt(double font) {
    final reference = _referenceLineHeight ??= () {
      final painter = _painter(
        _wordSpan(
          (
            text: _bismillah.split(' ').first,
            endsAyah: 1,
            ayah: null,
            start: 0,
          ),
          _referenceFont,
        ),
        TextAlign.start,
        TextScaler.noScaling,
      )..layout();
      final height = painter.height;
      painter.dispose();
      return height;
    }();
    return reference * _scaled(font);
  }

  /// How much a line's words may grow or shrink to fill the width, so
  /// that little of it is left to the spaces, as a printed mushaf
  /// stretches its letters rather than its spaces.
  static const _minStretch = 0.92;
  static const _maxStretch = 1.08;

  /// The size factor for words of total [words] width and [gaps] of
  /// space on a line [width] wide.
  double _stretch(double words, double gaps, double width) {
    return ((width - gaps) / words).clamp(_minStretch, _maxStretch);
  }

  /// A line's word size, rounded to a quarter point.
  double _lineFont(double font, double stretch) {
    final size = (font * stretch * 4).floorToDouble() / 4;
    return size < font * _minStretch ? font * _minStretch : size;
  }

  /// Splits [words] into as few lines as fit [width], then shares the
  /// words out so those lines are as even as possible. Returns where each
  /// line starts, plus the end.
  List<int> _breaks(List<_Word> words, double font, double width) {
    final count = words.length;
    final widths = [for (final word in words) _wordWidth(word, font)];
    final gap = textScaler.scale(font) * _minGap;

    // The fewest lines: fill each line as far as it goes, letting its
    // words shrink as far as they may.
    var lineCount = 1;
    var sum = 0.0;
    var inLine = 0;
    for (var i = 0; i < count; i++) {
      final fits = (sum + widths[i]) * _minStretch + inLine * gap <= width;
      if (inLine == 0 || fits) {
        sum += widths[i];
        inLine++;
      } else {
        lineCount++;
        sum = widths[i];
        inLine = 1;
      }
    }
    if (lineCount <= 1) return [0, count];

    // The most even split into exactly that many lines: what the words
    // cannot fill is left to the spaces, and costs most; changing the
    // word size costs a little.
    double lineCost(double sum, int gaps) {
      final spaces = gaps * gap;
      if (sum * _minStretch + spaces > width) return double.infinity;
      final stretch = _stretch(sum, spaces, width);
      final slack = width - sum * stretch - spaces;
      final change = sum * (stretch - 1);
      return slack * slack + 0.25 * change * change;
    }

    final cost = List.generate(
      lineCount + 1,
      (_) => List<double>.filled(count + 1, double.infinity),
    );
    final next = List.generate(
      lineCount + 1,
      (_) => List<int>.filled(count + 1, count),
    );
    cost[0][count] = 0;
    for (var k = 1; k <= lineCount; k++) {
      for (var start = count - 1; start >= 0; start--) {
        var sum = 0.0;
        for (var end = start + 1; end <= count; end++) {
          sum += widths[end - 1];
          var line = lineCost(sum, end - start - 1);
          if (line == double.infinity) {
            // A word too wide for any line still gets a line of its own.
            if (end > start + 1) break;
            line = 0;
          }
          final rest = cost[k - 1][end];
          if (rest == double.infinity) continue;
          if (line + rest < cost[k][start]) {
            cost[k][start] = line + rest;
            next[k][start] = end;
          }
        }
      }
    }
    if (cost[lineCount][0] == double.infinity) return [0, count];
    final breaks = [0];
    for (var k = lineCount; k > 0; k--) {
      breaks.add(next[k][breaks.last]);
    }
    return breaks;
  }

  bool _hasBismillah(Surah surah) => surah.number != 1 && surah.number != 9;

  double _textHeight(InlineSpan span, double width, TextAlign align) {
    final painter = _painter(span, align, textScaler)..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  double height(List<_PageBlock> blocks, double font, double width) {
    var total = 0.0;
    for (final block in blocks) {
      final surah = block.banner;
      if (surah == null) {
        final lineCount = _breaks(_words(block.ayahs), font, width).length - 1;
        total += lineCount * _lineHeightAt(font);
        continue;
      }
      total += 2 * (_bannerPadding + _bannerInset + _bannerBorder);
      total += _textHeight(
        TextSpan(
          text: surah.arabicName,
          style: _arabic(font * 1.05, appTheme.accent),
        ),
        width,
        TextAlign.center,
      );
      if (_hasBismillah(surah)) {
        total += _bannerPadding;
        total += _textHeight(
          TextSpan(
            text: _bismillah,
            style: _arabic(font * 0.95, appTheme.text),
          ),
          width,
          TextAlign.center,
        );
      }
    }
    return total;
  }

  /// The largest size, up to [_maxPageFont], at which the page fits.
  double fitFont(List<_PageBlock> blocks, double width, double available) {
    if (height(blocks, _maxPageFont, width) <= available) return _maxPageFont;
    var low = _minPageFont;
    var high = _maxPageFont;
    for (var step = 0; step < 10; step++) {
      final middle = (low + high) / 2;
      if (height(blocks, middle, width) <= available) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return low;
  }

  /// The lines of a paragraph, each filling the full width.
  List<Widget> lines(List<QuranPosition> ayahs, double font, double width) {
    final words = _words(ayahs);
    final breaks = _breaks(words, font, width);
    final gap = textScaler.scale(font) * _minGap;
    final result = <Widget>[];
    for (var line = 0; line + 1 < breaks.length; line++) {
      final start = breaks[line];
      final end = breaks[line + 1];
      var sum = 0.0;
      for (var i = start; i < end; i++) {
        sum += _wordWidth(words[i], font);
      }
      final stretch =
          _lineFont(font, _stretch(sum, (end - start - 1) * gap, width)) / font;
      result.add(
        Row(
          textDirection: TextDirection.rtl,
          mainAxisAlignment: end - start > 1
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.center,
          children: [
            for (var i = start; i < end; i++)
              _wordWidget(
                words[i],
                font,
                stretch,
              ),
          ],
        ),
      );
    }
    return result;
  }

  Widget banner(Surah surah, double font) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: _bannerPadding,
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              vertical: _bannerInset,
            ),
            decoration: BoxDecoration(
              color: appTheme.accent.withValues(alpha: 0.08),
              border: Border.all(
                color: appTheme.accent.withValues(alpha: 0.35),
                width: _bannerBorder,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              surah.arabicName,
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: _arabic(font * 1.05, appTheme.accent),
            ),
          ),
          if (_hasBismillah(surah))
            Padding(
              padding: const EdgeInsets.only(
                top: _bannerPadding,
              ),
              child: Text(
                _bismillah,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: _arabic(font * 0.95, appTheme.text),
              ),
            ),
        ],
      ),
    );
  }
}

/// The end of an ayah: a ring with the ayah's number, drawn rather than
/// taken from the font, whose U+06DD marker some renderers leave out.
class _AyahMarker extends StatelessWidget {
  final int number;
  final double size;
  final Color color;

  const _AyahMarker({
    required this.number,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Ayah $number',
      child: SizedBox(
        width: size,
        height: size,
        // The line's Row aligns the marker by the digits' baseline.
        child: _KnownBaseline(
          baseline: size / 2 + _AyahRingPainter.digitCentre * _AyahRingPainter.digitSize(number, size),
          child: CustomPaint(
            size: Size.square(size),
            painter: _AyahRingPainter(
              digits: arabicDigits(number),
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

class _AyahRingPainter extends CustomPainter {
  /// The middle of AmiriQuran's Arabic digits, above the baseline, as a
  /// share of the font size: their outlines run from -0.10 to 0.56 em.
  static const digitCentre = 0.23;

  static double digitSize(int number, double ring) =>
      ring * (number >= 100 ? 0.4 : 0.48);

  final String digits;
  final Color color;

  const _AyahRingPainter({
    required this.digits,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final outer = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.11
      ..color = color;
    final inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.05
      ..color = color.withValues(alpha: 0.6);
    canvas.drawCircle(centre, radius * 0.9, outer);
    canvas.drawCircle(centre, radius * 0.72, inner);
    // Four small beads on the ring, as on a printed marker.
    final bead = Paint()..color = color;
    for (final angle in [0.0, pi / 2, pi, 3 * pi / 2]) {
      canvas.drawCircle(
        centre + Offset(cos(angle), sin(angle)) * radius * 0.9,
        radius * 0.1,
        bead,
      );
    }

    // The font's line box is far taller than its digits, to make room
    // for vowel marks, so centre the digits by their outlines: put the
    // baseline below the ring's centre by the digits' half height.
    final font = digitSize(digits.length >= 3 ? 100 : 1, size.shortestSide);
    final painter = TextPainter(
      text: TextSpan(
        text: digits,
        style: TextStyle(
          fontFamily: quranArabicFont,
          fontSize: font,
          color: color,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    final baseline = painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    painter.paint(
      canvas,
      Offset(
        centre.dx - painter.width / 2,
        centre.dy + digitCentre * font - baseline,
      ),
    );
    painter.dispose();
  }

  @override
  bool shouldRepaint(_AyahRingPainter oldDelegate) =>
      oldDelegate.digits != digits || oldDelegate.color != color;
}

/// Reports [baseline] as its child's baseline, for a child that paints
/// its own text.
class _KnownBaseline extends SingleChildRenderObjectWidget {
  final double baseline;

  const _KnownBaseline({
    required this.baseline,
    super.child,
  });

  @override
  _RenderKnownBaseline createRenderObject(BuildContext context) {
    return _RenderKnownBaseline(baseline);
  }

  @override
  void updateRenderObject(BuildContext context, _RenderKnownBaseline renderObject) {
    renderObject.baseline = baseline;
  }
}

class _RenderKnownBaseline extends RenderProxyBox {
  _RenderKnownBaseline(this._baseline);

  double _baseline;

  set baseline(double value) {
    if (value == _baseline) return;
    _baseline = value;
    markNeedsLayout();
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => _baseline;
}
