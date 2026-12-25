import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../constants/quran_reading_themes.dart';
import '../constants/theme.dart';
import '../providers/settings_provider.dart';
import '../providers/theme_provider.dart';
import '../services/quran_service.dart';
import '../services/tajweed.dart';
import 'quran_screen.dart';

/// The Quran reader's colors: the reading theme chosen in its settings,
/// or the app's theme. Rebuilds the caller when either changes.
AppTheme watchQuranReadingTheme(BuildContext context) {
  final app = context.watch<ThemeProvider>().theme;
  final key = context.select<SettingsProvider, String>(
    (settings) => settings.quranReadingTheme,
  );
  return QuranReadingTheme.fromKey(key).colors(app);
}

/// Opens the reading settings from the bottom of the screen: a preview of
/// [ayah], then the mode, the text size and the translation. Further
/// settings for the Quran screens belong here too.
Future<void> showQuranReadingSheet({
  required BuildContext context,
  required Ayah ayah,
  required ValueChanged<bool> onPageMode,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // The sheet paints itself, so it follows a change of reading theme.
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    builder: (context) => _QuranReadingSheet(
      ayah: ayah,
      onPageMode: onPageMode,
    ),
  );
}

class _QuranReadingSheet extends StatelessWidget {
  final Ayah ayah;
  final ValueChanged<bool> onPageMode;

  const _QuranReadingSheet({
    required this.ayah,
    required this.onPageMode,
  });

  @override
  Widget build(BuildContext context) {
    final appTheme = watchQuranReadingTheme(context);
    final settings = context.watch<SettingsProvider>();
    final scale = settings.quranTextScale;
    final pageMode = settings.quranPageMode;

    return Container(
      decoration: BoxDecoration(
        color: appTheme.bg1,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: appTheme.lineStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Reading Settings',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: appTheme.text,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _Preview(
                appTheme: appTheme,
                ayah: ayah,
                scale: scale,
                showTranslation: settings.quranTranslation && !pageMode,
                tajweed: settings.quranTajweed,
              ),
              const SizedBox(height: AppSpacing.lg),
              _Label(
                appTheme: appTheme,
                text: 'MODE',
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      pageMode
                          ? 'Mushaf pages, turned right to left'
                          : 'One ayah per row, with translation',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: appTheme.textDim,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  QuranModeToggle(
                    appTheme: appTheme,
                    labels: const ['Ayah', 'Page'],
                    selected: pageMode ? 1 : 0,
                    onSelect: (index) => onPageMode(index == 1),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              _Label(
                appTheme: appTheme,
                text: 'THEME',
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  for (final theme in QuranReadingTheme.values) ...[
                    if (theme != QuranReadingTheme.values.first)
                      const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _ThemeChoice(
                        selectedColors: appTheme,
                        colors: theme.colors(context.watch<ThemeProvider>().theme),
                        label: theme.label,
                        selected: settings.quranReadingTheme == theme.key,
                        onTap: () => settings.updateQuranReadingTheme(theme.key),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: _Label(
                      appTheme: appTheme,
                      text: 'TEXT SIZE',
                    ),
                  ),
                  Text(
                    '${(scale * 100).round()}%',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: appTheme.accent,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  _SizeIcon(
                    appTheme: appTheme,
                    size: 13,
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: appTheme.accent,
                        inactiveTrackColor: appTheme.bg3,
                        thumbColor: appTheme.accent,
                        overlayColor: appTheme.accent.withValues(alpha: 0.15),
                        activeTickMarkColor: appTheme.bg1.withValues(alpha: 0.6),
                        inactiveTickMarkColor: appTheme.textMute.withValues(alpha: 0.5),
                        trackHeight: 3,
                      ),
                      child: Slider(
                        value: scale,
                        min: SettingsProvider.quranTextScaleMin,
                        max: SettingsProvider.quranTextScaleMax,
                        divisions: 8,
                        semanticFormatterCallback: (value) => '${(value * 100).round()}%',
                        onChanged: settings.updateQuranTextScale,
                      ),
                    ),
                  ),
                  _SizeIcon(
                    appTheme: appTheme,
                    size: 20,
                  ),
                ],
              ),
              if (pageMode)
                Text(
                  'Each page fits the screen at 100%. Larger sizes scroll down the page.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    height: 1.5,
                    color: appTheme.textMute,
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              _SwitchRow(
                appTheme: appTheme,
                title: 'Tajweed Colors',
                subtitle: 'Color the letters of each tajweed rule',
                value: settings.quranTajweed,
                onChanged: settings.updateQuranTajweed,
              ),
              if (settings.quranTajweed) ...[
                const SizedBox(height: AppSpacing.sm),
                _TajweedLegend(
                  appTheme: appTheme,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              _SwitchRow(
                appTheme: appTheme,
                title: 'Show Translation',
                subtitle: 'Indonesian, in Ayah mode',
                value: settings.quranTranslation,
                onChanged: settings.updateQuranTranslation,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The ayah being read, at the chosen size, so a change shows at once.
class _Preview extends StatelessWidget {
  final AppTheme appTheme;
  final Ayah ayah;
  final double scale;
  final bool showTranslation;
  final bool tajweed;

  const _Preview({
    required this.appTheme,
    required this.ayah,
    required this.scale,
    required this.showTranslation,
    required this.tajweed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: appTheme.bg0,
        border: Border.all(
          color: appTheme.line,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'PREVIEW',
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: appTheme.accentSoft,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          AnimatedSize(
            duration: const Duration(milliseconds: 150),
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: quranArabicFont,
                    fontSize: quranAyahFont * scale,
                    height: 2.1,
                    color: appTheme.text,
                  ),
                ),
                if (showTranslation)
                  Text(
                    ayah.translation,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: quranTranslationFont * scale,
                      height: 1.6,
                      color: appTheme.textDim,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final AppTheme appTheme;
  final String text;

  const _Label({
    required this.appTheme,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: appTheme.textMute,
        letterSpacing: 1,
      ),
    );
  }
}

/// The small and large "A" at the ends of the size slider.
class _SizeIcon extends StatelessWidget {
  final AppTheme appTheme;
  final double size;

  const _SizeIcon({
    required this.appTheme,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 24,
      child: Text(
        'A',
        textAlign: TextAlign.center,
        style: GoogleFonts.inter(
          fontSize: size,
          fontWeight: FontWeight.w600,
          color: appTheme.textMute,
        ),
      ),
    );
  }
}

/// A setting with a title, a line under it and a switch.
class _SwitchRow extends StatelessWidget {
  final AppTheme appTheme;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.appTheme,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: appTheme.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: appTheme.textMute,
                ),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? appTheme.accent.withValues(alpha: 0.4)
                : appTheme.bg3,
          ),
          thumbColor: WidgetStateProperty.all(Colors.white),
        ),
      ],
    );
  }
}

/// What each tajweed color means.
class _TajweedLegend extends StatelessWidget {
  final AppTheme appTheme;

  const _TajweedLegend({
    required this.appTheme,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      children: [
        for (final group in TajweedGroup.values)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: group.color(
                    dark: appTheme.isDark,
                  ),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                group.label,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: appTheme.textDim,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// One reading theme: a sample of its page and ink, and its name.
class _ThemeChoice extends StatelessWidget {
  /// The colors the sheet is drawn in now.
  final AppTheme selectedColors;

  /// The colors of the theme this choice stands for.
  final AppTheme colors;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeChoice({
    required this.selectedColors,
    required this.colors,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$label theme',
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.bg1,
                border: Border.all(
                  color: selected ? selectedColors.accent : selectedColors.line,
                  width: selected ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '\u0628\u0650\u0633\u06e1\u0645\u0650',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: quranArabicFont,
                  fontSize: 20,
                  color: colors.text,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? selectedColors.accent : selectedColors.textDim,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
