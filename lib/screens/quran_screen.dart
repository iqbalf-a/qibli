import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../constants/theme.dart';
import '../providers/theme_provider.dart';
import '../services/quran_service.dart';
import '../widgets/app_widgets.dart';
import 'quran_reader_screen.dart';

const quranArabicFont = 'AmiriQuran';

/// Default sizes of an ayah and its translation in the reader; the text
/// size setting scales both.
const quranAyahFont = 26.0;
const quranTranslationFont = 13.0;

/// The Quran tab: where reading continues, then the surahs or the 30 juz.
class QuranScreen extends StatefulWidget {
  const QuranScreen({super.key});

  @override
  State<QuranScreen> createState() => _QuranScreenState();
}

enum _ListMode { surah, juz }

class _QuranScreenState extends State<QuranScreen> {
  late Future<Quran> _quran = QuranService.load();
  _ListMode _mode = _ListMode.surah;

  @override
  void initState() {
    super.initState();
    QuranService.loadLastRead();
  }

  void _open(Quran quran, QuranPosition position) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuranReaderScreen(
          quran: quran,
          position: position,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appTheme = context.watch<ThemeProvider>().theme;

    return Scaffold(
      backgroundColor: appTheme.bg0,
      body: SafeArea(
        child: FutureBuilder<Quran>(
          future: _quran,
          builder: (context, snapshot) {
            final quran = snapshot.data;
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _buildHeader(appTheme),
                ),
                if (snapshot.hasError)
                  SliverToBoxAdapter(
                    child: _buildError(appTheme),
                  )
                else if (quran == null)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(AppSpacing.xl),
                      child: Center(
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  )
                else
                  ValueListenableBuilder<QuranPosition?>(
                    valueListenable: QuranService.lastRead,
                    builder: (context, lastRead, _) => SliverMainAxisGroup(
                      slivers: [
                        SliverToBoxAdapter(
                          child: _ReadingCard(
                            appTheme: appTheme,
                            quran: quran,
                            lastRead: lastRead,
                            onOpen: (position) => _open(
                              quran,
                              position,
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: _SectionHeader(
                            appTheme: appTheme,
                            label: _mode == _ListMode.surah ? 'SURAHS' : 'JUZ',
                            meta: _mode == _ListMode.surah ? '114 surahs' : '30 juz',
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                          ),
                          sliver: _mode == _ListMode.surah
                              ? _buildSurahList(appTheme, quran, lastRead)
                              : _buildJuzList(appTheme, quran, lastRead),
                        ),
                        SliverToBoxAdapter(
                          child: _buildAttribution(appTheme),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSurahList(AppTheme appTheme, Quran quran, QuranPosition? lastRead) {
    return SliverList.builder(
      itemCount: quran.surahs.length,
      itemBuilder: (context, index) {
        final surah = quran.surahs[index];
        return _QuranRow(
          appTheme: appTheme,
          number: surah.number,
          title: surah.latinName,
          subtitle: '${surah.meaning} · ${surah.ayahs.length} ayahs · '
              '${surah.meccan ? 'Meccan' : 'Medinan'}',
          arabic: surah.arabicName,
          highlighted: lastRead?.surah == surah.number,
          onTap: () => _open(
            quran,
            (surah: surah.number, ayah: 1),
          ),
        );
      },
    );
  }

  Widget _buildJuzList(AppTheme appTheme, Quran quran, QuranPosition? lastRead) {
    final readingJuz = lastRead == null ? null : juzOf(lastRead);
    return SliverList.builder(
      itemCount: juzStarts.length,
      itemBuilder: (context, index) {
        final start = juzStarts[index];
        final surah = quran.surahOf(start);
        return _QuranRow(
          appTheme: appTheme,
          number: index + 1,
          title: 'Juz ${index + 1}',
          subtitle: '${surah.latinName} ${start.ayah} · Page ${quran.pageOf(start)}',
          arabic: surah.arabicName,
          highlighted: readingJuz == index + 1,
          onTap: () => _open(
            quran,
            start,
          ),
        );
      },
    );
  }

  Widget _buildHeader(AppTheme appTheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Quran',
            style: GoogleFonts.inter(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: appTheme.text,
            ),
          ),
          QuranModeToggle(
            appTheme: appTheme,
            labels: const ['Surah', 'Juz'],
            selected: _mode.index,
            onSelect: (index) => setState(() => _mode = _ListMode.values[index]),
          ),
        ],
      ),
    );
  }

  Widget _buildError(AppTheme appTheme) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          Text(
            'Could not open the Quran text.',
            style: appTheme.bodyMedium(appTheme.textDim),
          ),
          const SizedBox(height: AppSpacing.sm),
          BorderIconButton(
            appTheme: appTheme,
            label: 'TRY AGAIN',
            onTap: () => setState(() => _quran = QuranService.load()),
          ),
        ],
      ),
    );
  }

  Widget _buildAttribution(AppTheme appTheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      child: Text(
        'Uthmani text and the Indonesian Ministry of Religious Affairs '
        'translation from The Noble Qur\'an Encyclopedia (quranenc.com), '
        'via quran-json by Risan Bagja Pradana, CC BY-SA 4.0. '
        'Footnote numbers are removed. Madani pages from quran-meta (MIT). '
        'Tajweed annotations by Collin Fair (quran-tajweed), CC BY 4.0, '
        'placed on this text with Tanzil.net\'s Uthmani text as a guide. '
        'Font: Amiri Quran, SIL Open Font License.',
        textAlign: TextAlign.center,
        style: GoogleFonts.inter(
          fontSize: 10,
          height: 1.5,
          color: appTheme.textMute,
        ),
      ),
    );
  }
}

/// Same card as the next prayer on Prayer: where reading continues.
class _ReadingCard extends StatelessWidget {
  final AppTheme appTheme;
  final Quran quran;
  final QuranPosition? lastRead;
  final ValueChanged<QuranPosition> onOpen;

  const _ReadingCard({
    required this.appTheme,
    required this.quran,
    required this.lastRead,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final position = lastRead ?? (surah: 1, ayah: 1);
    final surah = quran.surahOf(position);
    final progress = lastRead == null
        ? 0.0
        : (quran.indexOf(position) + 1) / quran.ayahCount;

    return GestureDetector(
      onTap: () => onOpen(position),
      child: Container(
        margin: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: quranCardDecoration(appTheme),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lastRead == null ? 'START READING' : 'LAST READ',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: appTheme.accent,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        surah.latinName,
                        style: GoogleFonts.nunito(
                          fontSize: 28,
                          fontWeight: FontWeight.w600,
                          color: appTheme.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Ayah ${position.ayah} · Juz ${juzOf(position)} · '
                        'Page ${quran.pageOf(position)}',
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
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                          backgroundColor: appTheme.bg3,
                          color: appTheme.accent,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${(progress * 100).floor()}% of the Quran',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          color: appTheme.textMute,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                BorderIconButton(
                  appTheme: appTheme,
                  label: lastRead == null ? 'OPEN' : 'CONTINUE',
                  onTap: () => onOpen(position),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The hero card decoration used across Prayer and the Quran screens.
BoxDecoration quranCardDecoration(AppTheme appTheme) {
  return BoxDecoration(
    gradient: LinearGradient(
      colors: appTheme.cardGradient,
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(
      color: appTheme.cardBorder,
    ),
    boxShadow: [
      BoxShadow(
        color: appTheme.shadow.withValues(alpha: appTheme.cardShadowOpacity),
        blurRadius: appTheme.cardShadowRadius,
        offset: Offset(
          0,
          appTheme.cardShadowOffsetY,
        ),
      ),
    ],
  );
}

/// Same as the "NOTABLE DAYS" heading on Calendar.
class _SectionHeader extends StatelessWidget {
  final AppTheme appTheme;
  final String label;
  final String meta;

  const _SectionHeader({
    required this.appTheme,
    required this.label,
    required this.meta,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: appTheme.accentSoft,
              letterSpacing: 1,
            ),
          ),
          Text(
            meta,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: appTheme.textMute,
            ),
          ),
        ],
      ),
    );
  }
}

/// A row like the Calendar lists; the one being read is highlighted.
class _QuranRow extends StatelessWidget {
  final AppTheme appTheme;
  final int number;
  final String title;
  final String subtitle;
  final String arabic;
  final bool highlighted;
  final VoidCallback onTap;

  const _QuranRow({
    required this.appTheme,
    required this.number,
    required this.title,
    required this.subtitle,
    required this.arabic,
    required this.highlighted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: 8,
          horizontal: 6,
        ),
        decoration: BoxDecoration(
          color: highlighted ? appTheme.bg3 : Colors.transparent,
          borderRadius: highlighted ? BorderRadius.circular(8) : null,
          border: Border(
            bottom: BorderSide(
              color: appTheme.line,
            ),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Text(
                '$number',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: highlighted ? appTheme.accent : appTheme.textMute,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: appTheme.text,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      color: appTheme.textMute,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              arabic,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: quranArabicFont,
                fontSize: 20,
                color: highlighted ? appTheme.accent : appTheme.textDim,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The pill toggle used by Calendar's Gregorian / Hijri switch.
class QuranModeToggle extends StatelessWidget {
  final AppTheme appTheme;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  const QuranModeToggle({
    super.key,
    required this.appTheme,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: appTheme.toggleTrackBg,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < labels.length; index++)
            GestureDetector(
              onTap: () => onSelect(index),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: index == selected ? appTheme.toggleThumbBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: index == selected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  labels[index],
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: index == selected ? appTheme.accent : appTheme.textMute,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
