import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';
import 'package:material_ui/material_ui.dart';

/// WCAG 2.2 relative luminance for an sRGB colour.
double _linear(double channel) => channel <= 0.03928
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

double luminance(Color color) =>
    0.2126 * _linear(color.r) +
    0.7152 * _linear(color.g) +
    0.0722 * _linear(color.b);

double contrastRatio(Color foreground, Color background) {
  final double a = luminance(foreground);
  final double b = luminance(background);
  final double lighter = math.max(a, b);
  final double darker = math.min(a, b);
  return (lighter + 0.05) / (darker + 0.05);
}

class _Pair {
  const _Pair(this.name, this.foreground, this.background);
  final String name;
  final Color foreground;
  final Color background;
}

void main() {
  final HiyoriPalette study = HiyoriPalette.study;
  final HiyoriPalette cinema = HiyoriPalette.cinema;

  final Map<String, List<_Pair>> pairs = <String, List<_Pair>>{
    'study': <_Pair>[
      _Pair('textPrimary on surface', study.textPrimary, study.surface),
      _Pair('textPrimary on canvas', study.textPrimary, study.canvas),
      _Pair('textPrimary on header rail', study.textPrimary, study.surfaceHeader),
      _Pair('textSecondary on surface', study.textSecondary, study.surface),
      _Pair('textSecondary on sunken', study.textSecondary, study.surfaceSunken),
      _Pair('textSecondary on canvas', study.textSecondary, study.canvas),
      _Pair('textMuted on surface', study.textMuted, study.surface),
      _Pair('textMuted on sunken', study.textMuted, study.surfaceSunken),
      _Pair('textOnAccent on accent', study.textOnAccent, study.accent),
      _Pair('accent link on surface', study.accent, study.surface),
      _Pair('accent link on canvas', study.accent, study.canvas),
      _Pair('accent on header rail', study.accent, study.surfaceHeader),
      _Pair('furigana on surface', study.furigana, study.surface),
      _Pair('success on successSoft', study.success, study.successSoft),
      _Pair('warning on warningSoft', study.warning, study.warningSoft),
      _Pair('danger on dangerSoft', study.danger, study.dangerSoft),
      _Pair('heiban on soft', study.pitchHeiban, study.pitchHeibanSoft),
      _Pair('atamadaka on soft', study.pitchAtamadaka, study.pitchAtamadakaSoft),
      _Pair('nakadaka on soft', study.pitchNakadaka, study.pitchNakadakaSoft),
      _Pair('odaka on soft', study.pitchOdaka, study.pitchOdakaSoft),
    ],
    'cinema': <_Pair>[
      _Pair('textPrimary on surface', cinema.textPrimary, cinema.surface),
      _Pair('textPrimary on canvas', cinema.textPrimary, cinema.canvas),
      _Pair('textPrimary on header rail', cinema.textPrimary, cinema.surfaceHeader),
      _Pair('textSecondary on surface', cinema.textSecondary, cinema.surface),
      _Pair('textSecondary on sunken', cinema.textSecondary, cinema.surfaceSunken),
      _Pair('textMuted on surface', cinema.textMuted, cinema.surface),
      _Pair('textMuted on header rail', cinema.textMuted, cinema.surfaceHeader),
      _Pair('textOnAccent on accent', cinema.textOnAccent, cinema.accent),
      _Pair('accent link on surface', cinema.accent, cinema.surface),
      _Pair('furigana on surface', cinema.furigana, cinema.surface),
      _Pair('success on successSoft', cinema.success, cinema.successSoft),
      _Pair('warning on warningSoft', cinema.warning, cinema.warningSoft),
      _Pair('danger on dangerSoft', cinema.danger, cinema.dangerSoft),
      _Pair('heiban on soft', cinema.pitchHeiban, cinema.pitchHeibanSoft),
      _Pair('atamadaka on soft', cinema.pitchAtamadaka, cinema.pitchAtamadakaSoft),
      _Pair('nakadaka on soft', cinema.pitchNakadaka, cinema.pitchNakadakaSoft),
      _Pair('odaka on soft', cinema.pitchOdaka, cinema.pitchOdakaSoft),
    ],
  };

  for (final MapEntry<String, List<_Pair>> entry in pairs.entries) {
    group('${entry.key} palette contrast', () {
      for (final _Pair pair in entry.value) {
        test('${pair.name} reaches AA (4.5:1)', () {
          final double ratio = contrastRatio(
            pair.foreground,
            pair.background,
          );
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '${entry.key} ${pair.name} = ${ratio.toStringAsFixed(2)}:1',
          );
        });
      }
    });
  }

  group('palette shape', () {
    test('both palettes declare their brightness', () {
      expect(study.brightness, Brightness.light);
      expect(cinema.brightness, Brightness.dark);
    });

    test('day is warm paper, night is dark, and sunlight carries its own ink', () {
      expect(study.canvas.b, lessThan(study.canvas.r));
      expect(study.canvas.computeLuminance(), greaterThan(0.9));
      expect(cinema.canvas.computeLuminance(), lessThan(0.02));
      expect(contrastRatio(study.onSun, study.sun), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(cinema.onSun, cinema.sun), greaterThanOrEqualTo(4.5));
      // The greeting has to be readable on both ends of every sky.
      for (final HiyoriSky sky in HiyoriSky.values) {
        for (final Color ground in <Color>[sky.top, sky.bottom]) {
          expect(
            contrastRatio(sky.ink, ground),
            greaterThanOrEqualTo(4.5),
            reason: sky.name,
          );
        }
      }
    });

    test('the sky follows the clock', () {
      HiyoriSky at(int hour) => HiyoriSky.at(DateTime(2026, 12, 27, hour));
      expect(<int>[3, 4, 10, 11, 14, 15, 17, 18, 23].map(at), <HiyoriSky>[
        HiyoriSky.night,
        HiyoriSky.morning,
        HiyoriSky.morning,
        HiyoriSky.day,
        HiyoriSky.day,
        HiyoriSky.evening,
        HiyoriSky.evening,
        HiyoriSky.night,
        HiyoriSky.night,
      ]);
    });

    test('cards are flat; only floating sheets carry elevation', () {
      for (final HiyoriPalette palette in <HiyoriPalette>[study, cinema]) {
        expect(palette.cardShadow, isEmpty);
        expect(palette.shellShadow, isEmpty);
        final BoxShadow sheet = palette.overlayShadow.single;
        expect(sheet.blurRadius, greaterThan(0));
        expect(sheet.offset.dy, greaterThan(0));
      }
    });
  });

  group('spacing, radii and motion', () {
    test('spacing sits on a 4px scale and meets touch minimums', () {
      const List<double> scale = <double>[
        HiyoriSpace.xxs,
        HiyoriSpace.xs,
        HiyoriSpace.sm,
        HiyoriSpace.md,
        HiyoriSpace.lg,
        HiyoriSpace.xl,
        HiyoriSpace.xxl,
      ];
      for (final double step in scale) {
        expect(step % 4, 0, reason: '$step is not a multiple of 4');
      }
      expect(scale, orderedEquals(<double>[...scale]..sort()));
      expect(HiyoriSpace.touchTarget, greaterThanOrEqualTo(44));
    });

    test('radii and motion stay inside the budget', () {
      expect(HiyoriRadius.tag, lessThan(HiyoriRadius.button));
      expect(HiyoriRadius.button, lessThan(HiyoriRadius.card));
      expect(HiyoriRadius.card, lessThan(HiyoriRadius.sheet));
      // A phone-friendly ceiling: anything above 20 px starts to read as a
      // bubble instead of a panel.
      expect(HiyoriRadius.sheet, lessThanOrEqualTo(20));
      expect(HiyoriRadius.pill, greaterThanOrEqualTo(999));

      for (final Duration duration in <Duration>[
        HiyoriMotion.feedback,
        HiyoriMotion.state,
        HiyoriMotion.layout,
        HiyoriMotion.screen,
      ]) {
        expect(duration.inMilliseconds, inInclusiveRange(120, 400));
      }
    });
  });

  group('Japanese typography metrics', () {
    test('furigana is 68% of the base size with a tight line box', () {
      const double base = 15;
      final TextStyle style = HiyoriType.furiganaStyle(
        base,
        HiyoriPalette.study.furigana,
      );
      expect(style.fontSize, closeTo(base * 0.68, 0.001));
      expect(style.height, 1.15);
      expect(style.fontWeight, FontWeight.w600);
      expect(style.letterSpacing, closeTo(base * 0.68 * 0.02, 0.0001));
    });

    test('a ruby line reserves enough height for the ruby box', () {
      for (final double size in <double>[13, 15, 17, 20, 28]) {
        final double baseLine = size * HiyoriType.cjkHeight;
        final double stylised = HiyoriType.cjkLineHeight(size);
        // The ruby box sits above the text and eats the line's half-leading
        // first; only what is left over has to come from extra line height.
        final double halfLeading = size * (HiyoriType.cjkHeight - 1) / 2;
        final double rubyBox = size * HiyoriType.furiganaBoxEm;
        final double overflow = rubyBox + size * HiyoriType.furiganaGapEm - halfLeading;
        expect(
          stylised - baseLine,
          greaterThanOrEqualTo(overflow - 1),
          reason:
              'size $size: extra ${stylised - baseLine} < ruby overflow $overflow',
        );
        expect(stylised, greaterThan(baseLine));
      }
    });

    test('text theme is built from the palette and scales monotonically', () {
      final TextTheme text = HiyoriType.textTheme(HiyoriPalette.study);
      expect(text.displaySmall!.fontSize, HiyoriType.displaySize);
      expect(text.displaySmall!.fontSize!,
          greaterThan(text.headlineSmall!.fontSize!));
      expect(text.headlineSmall!.fontSize!,
          greaterThan(text.titleMedium!.fontSize!));
      expect(text.titleMedium!.fontSize!,
          greaterThan(text.bodyLarge!.fontSize!));
      expect(text.bodyLarge!.fontSize!, greaterThan(text.labelLarge!.fontSize!));
      expect(text.labelLarge!.fontSize!, greaterThan(text.labelMedium!.fontSize!));
      expect(text.bodyLarge!.color, HiyoriPalette.study.textPrimary);
      for (final TextStyle? style in <TextStyle?>[
        text.displaySmall,
        text.bodyLarge,
        text.labelLarge,
      ]) {
        expect(style!.fontFamilyFallback, contains('Noto Sans CJK JP'));
      }
    });
  });

  group('theme wiring', () {
    test('both themes register HiyoriTokens with a matching brightness', () {
      final ThemeData light = HiyoriTheme.light();
      final ThemeData dark = HiyoriTheme.dark();

      final HiyoriTokens? lightTokens = light.extension<HiyoriTokens>();
      final HiyoriTokens? darkTokens = dark.extension<HiyoriTokens>();
      expect(lightTokens?.palette, HiyoriPalette.study);
      expect(darkTokens?.palette, HiyoriPalette.cinema);
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
    });

    test('colour scheme mirrors the semantic palette', () {
      final ThemeData light = HiyoriTheme.light();
      expect(light.colorScheme.surface, HiyoriPalette.study.surface);
      expect(light.colorScheme.onSurface, HiyoriPalette.study.textPrimary);
      expect(light.colorScheme.primary, HiyoriPalette.study.accent);
      expect(light.colorScheme.error, HiyoriPalette.study.danger);
      expect(light.scaffoldBackgroundColor, HiyoriPalette.study.canvas);
      expect(
        light.bottomSheetTheme.backgroundColor,
        HiyoriPalette.study.surface,
      );
      expect(light.navigationBarTheme.height, greaterThanOrEqualTo(64));
    });

    test('theme mode enum covers system, light and dark', () {
      expect(HiyoriThemeMode.values, hasLength(3));
      expect(HiyoriThemeMode.system.mode, ThemeMode.system);
      expect(HiyoriThemeMode.light.mode, ThemeMode.light);
      expect(HiyoriThemeMode.dark.mode, ThemeMode.dark);
      for (final HiyoriThemeMode mode in HiyoriThemeMode.values) {
        expect(mode.label, isNotEmpty);
      }
    });

    test('HiyoriTheme.of picks the palette for a brightness', () {
      expect(
        HiyoriTheme.of(Brightness.dark).extension<HiyoriTokens>()?.palette,
        HiyoriPalette.cinema,
      );
      expect(
        HiyoriTheme.of(Brightness.light).extension<HiyoriTokens>()?.palette,
        HiyoriPalette.study,
      );
    });

    test('system bars are transparent with theme-appropriate icons', () {
      final SystemUiOverlayStyle light = HiyoriSystemBars.of(Brightness.light);
      expect(light.statusBarColor, Colors.transparent);
      expect(light.statusBarIconBrightness, Brightness.dark);
      expect(light.systemNavigationBarIconBrightness, Brightness.dark);

      final SystemUiOverlayStyle dark = HiyoriSystemBars.of(Brightness.dark);
      expect(dark.statusBarColor, Colors.transparent);
      expect(dark.statusBarIconBrightness, Brightness.light);
      expect(dark.systemNavigationBarIconBrightness, Brightness.light);
    });
  });
}
