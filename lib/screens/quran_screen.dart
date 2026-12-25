import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../constants/theme.dart';
import '../providers/theme_provider.dart';
import '../services/quran_service.dart';
import '../widgets/app_widgets.dart';
import 'quran_reader_screen.dart';

const quranArabicFont = 'AmiriQuran';

/// The Quran tab: last read, then the surahs or the 30 juz.
class QuranScreen extends StatefulWidget {
  const QuranScreen({super.key});

  @override
  State<QuranScreen> createState() => _QuranScreenState();
}

enum _ListMode { surah, juz }

class _QuranScreenState extends State<QuranScreen> {
  late Future<List<Surah>> _surahs = QuranService.load();
  _ListMode _mode = _ListMode.surah;

  @override
  void initState() {
    super.initState();
    QuranService.loadLastRead();
  }

  void _open(List<Surah> surahs, QuranPosition position) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuranReaderScreen(
          surahs: surahs,
          surahNumber: position.surah,
          ayah: position.ayah,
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
        child: FutureBuilder<List<Surah>>(
          future: _surahs,
          builder: (context, snapshot) {
            final surahs = snapshot.data;
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _buildHeader(appTheme),
                ),
                if (snapshot.hasError)
                  SliverToBoxAdapter(
                    child: _buildError(appTheme),
                  )
                else if (surahs == null)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(AppSpacing.xl),
                      child: Center(
                        child: CircularProgressIndicator(),
                      ),
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<QuranPosition?>(
                      valueListenable: QuranService.lastRead,
                      builder: (context, position, _) => position == null
                          ? const SizedBox.shrink()
                          : _LastReadCard(
                              appTheme: appTheme,
                              surah: surahs[position.surah - 1],
                              position: position,
                              onContinue: () => _open(
                                surahs,
                                position,
                              ),
                            ),
                    ),
                  ),
                  if (_mode == _ListMode.surah)
                    SliverList.builder(
                      itemCount: surahs.length,
                      itemBuilder: (context, index) => _SurahTile(
                        appTheme: appTheme,
                        surah: surahs[index],
                        onTap: () => _open(
                          surahs,
                          (surah: index + 1, ayah: 1),
                        ),
                      ),
                    )
                  else
                    SliverList.builder(
                      itemCount: juzStarts.length,
                      itemBuilder: (context, index) => _JuzTile(
                        appTheme: appTheme,
                        juz: index + 1,
                        surah: surahs[juzStarts[index].surah - 1],
                        start: juzStarts[index],
                        onTap: () => _open(
                          surahs,
                          juzStarts[index],
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: _buildAttribution(appTheme),
                  ),
                ],
              ],
            );
          },
        ),
      ),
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
          Container(
            decoration: BoxDecoration(
              color: appTheme.toggleTrackBg,
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.all(3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ModeButton(
                  label: 'Surah',
                  isActive: _mode == _ListMode.surah,
                  appTheme: appTheme,
                  onTap: () => setState(() => _mode = _ListMode.surah),
                ),
                _ModeButton(
                  label: 'Juz',
                  isActive: _mode == _ListMode.juz,
                  appTheme: appTheme,
                  onTap: () => setState(() => _mode = _ListMode.juz),
                ),
              ],
            ),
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
            onTap: () => setState(() => _surahs = QuranService.load()),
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
        'Footnote numbers are removed. Font: Amiri Quran, SIL Open Font License.',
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

class _LastReadCard extends StatelessWidget {
  final AppTheme appTheme;
  final Surah surah;
  final QuranPosition position;
  final VoidCallback onContinue;

  const _LastReadCard({
    required this.appTheme,
    required this.surah,
    required this.position,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onContinue,
      child: ThemedCard(
        appTheme: appTheme,
        borderRadius: 16,
        margin: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: appTheme.accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.bookmark_outline,
                size: 18,
                color: appTheme.accent,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LAST READ',
                    style: appTheme.labelSmall(appTheme.textMute),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${surah.latinName} · Ayah ${position.ayah}',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: appTheme.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Juz ${juzOf(position)}',
                    style: appTheme.bodySmall(appTheme.textMute),
                  ),
                ],
              ),
            ),
            BorderIconButton(
              appTheme: appTheme,
              label: 'CONTINUE',
              onTap: onContinue,
            ),
          ],
        ),
      ),
    );
  }
}

class _NumberBadge extends StatelessWidget {
  final AppTheme appTheme;
  final int number;

  const _NumberBadge({
    required this.appTheme,
    required this.number,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: appTheme.rowIconBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$number',
        style: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: appTheme.textDim,
        ),
      ),
    );
  }
}

class _QuranTile extends StatelessWidget {
  final AppTheme appTheme;
  final int number;
  final String title;
  final String subtitle;
  final String arabic;
  final VoidCallback onTap;

  const _QuranTile({
    required this.appTheme,
    required this.number,
    required this.title,
    required this.subtitle,
    required this.arabic,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: 10,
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
            _NumberBadge(
              appTheme: appTheme,
              number: number,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: appTheme.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appTheme.bodySmall(appTheme.textMute),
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
                fontSize: 22,
                color: appTheme.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SurahTile extends StatelessWidget {
  final AppTheme appTheme;
  final Surah surah;
  final VoidCallback onTap;

  const _SurahTile({
    required this.appTheme,
    required this.surah,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _QuranTile(
      appTheme: appTheme,
      number: surah.number,
      title: surah.latinName,
      subtitle: '${surah.meaning} · ${surah.ayahs.length} ayahs · '
          '${surah.meccan ? 'Meccan' : 'Medinan'}',
      arabic: surah.arabicName,
      onTap: onTap,
    );
  }
}

class _JuzTile extends StatelessWidget {
  final AppTheme appTheme;
  final int juz;
  final Surah surah;
  final QuranPosition start;
  final VoidCallback onTap;

  const _JuzTile({
    required this.appTheme,
    required this.juz,
    required this.surah,
    required this.start,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _QuranTile(
      appTheme: appTheme,
      number: juz,
      title: 'Juz $juz',
      subtitle: 'Starts at ${surah.latinName} ${start.ayah}',
      arabic: surah.arabicName,
      onTap: onTap,
    );
  }
}

class _ModeButton extends StatelessWidget {
  final String label;
  final bool isActive;
  final AppTheme appTheme;
  final VoidCallback onTap;

  const _ModeButton({
    required this.label,
    required this.isActive,
    required this.appTheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: isActive ? appTheme.toggleThumbBg : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          boxShadow: isActive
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
          label,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: isActive ? appTheme.accent : appTheme.textMute,
          ),
        ),
      ),
    );
  }
}
