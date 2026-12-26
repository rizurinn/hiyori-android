import 'package:material_ui/material_ui.dart';

/// Design tokens for Hiyori.
///
/// Two palettes share one semantic vocabulary so no widget ever names a hex
/// value directly:
///
/// * [HiyoriPalette.study] — the light default. Warm off-white paper, ink text,
///   one deep-green accent. Flat surfaces, 1 px hairlines, no coloured rails
///   and no offset shadows: hierarchy comes from type weight and spacing, not
///   from decoration.
/// * [HiyoriPalette.cinema] — the dark shell: near-black ink, the same accent
///   lifted to mint for contrast, hairline borders.
///
/// Every text/background pair below is covered by `test/theme_test.dart`, which
/// fails if any pair drops under WCAG AA.
@immutable
class HiyoriPalette {
  const HiyoriPalette({
    required this.name,
    required this.brightness,
    required this.canvas,
    required this.canvasTint,
    required this.surface,
    required this.surfaceSunken,
    required this.surfaceHeader,
    required this.surfaceOverlay,
    required this.border,
    required this.borderSubtle,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textOnAccent,
    required this.accent,
    required this.accentSoft,
    required this.accentWarm,
    required this.accentWarmSoft,
    required this.success,
    required this.successSoft,
    required this.successBorder,
    required this.warning,
    required this.warningSoft,
    required this.warningBorder,
    required this.danger,
    required this.dangerSoft,
    required this.dangerBorder,
    required this.skeletonBase,
    required this.skeletonHighlight,
    required this.furigana,
    required this.pitchHeiban,
    required this.pitchHeibanSoft,
    required this.pitchHeibanBorder,
    required this.pitchAtamadaka,
    required this.pitchAtamadakaSoft,
    required this.pitchAtamadakaBorder,
    required this.pitchNakadaka,
    required this.pitchNakadakaSoft,
    required this.pitchNakadakaBorder,
    required this.pitchOdaka,
    required this.pitchOdakaSoft,
    required this.pitchOdakaBorder,
    required this.shadowHard,
    required this.shadowSoft,
  });

  /// Light palette: warm paper, ink text, one green accent.
  ///
  /// Deliberately low-chroma. The accent is the only saturated colour on a
  /// screen, so a status pill or a pitch-accent tag reads as information
  /// instead of decoration.
  static const study = HiyoriPalette(
    name: 'linen',
    brightness: Brightness.light,
    canvas: Color(0xFFFAF9F7),
    canvasTint: Color(0xFFF3F1EC),
    surface: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFF5F4F1),
    // Only a hair off the card: the luminance step separates the header, not a
    // coloured rail.
    surfaceHeader: Color(0xFFFCFBF9),
    surfaceOverlay: Color(0xFFFFFFFF),
    border: Color(0xFFE6E3DD),
    borderSubtle: Color(0xFFEFEDE8),
    borderStrong: Color(0xFFD3CFC7),
    textPrimary: Color(0xFF1C1B19),
    textSecondary: Color(0xFF45423C),
    textMuted: Color(0xFF6B6660),
    textOnAccent: Color(0xFFFFFFFF),
    accent: Color(0xFF1F5C4A),
    accentSoft: Color(0xFFE7EFEA),
    accentWarm: Color(0xFF8A5A12),
    accentWarmSoft: Color(0xFFFAF3E6),
    success: Color(0xFF1F6B3F),
    successSoft: Color(0xFFEDF5F0),
    successBorder: Color(0xFFBFD8C7),
    warning: Color(0xFF7A4A12),
    warningSoft: Color(0xFFFBF3E7),
    warningBorder: Color(0xFFE8D9BD),
    danger: Color(0xFFA32F2F),
    dangerSoft: Color(0xFFFAEDED),
    dangerBorder: Color(0xFFE2BFBF),
    skeletonBase: Color(0xFFF0EEE9),
    skeletonHighlight: Color(0xFFFAF9F7),
    furigana: Color(0xFF34614F),
    pitchHeiban: Color(0xFF1F6B3F),
    pitchHeibanSoft: Color(0xFFEDF5F0),
    pitchHeibanBorder: Color(0xFFBFD8C7),
    pitchAtamadaka: Color(0xFFA32F2F),
    pitchAtamadakaSoft: Color(0xFFFAEDED),
    pitchAtamadakaBorder: Color(0xFFE2BFBF),
    pitchNakadaka: Color(0xFF8A5A12),
    pitchNakadakaSoft: Color(0xFFFAF3E6),
    pitchNakadakaBorder: Color(0xFFE4D3B4),
    pitchOdaka: Color(0xFF4B3F72),
    pitchOdakaSoft: Color(0xFFF2F0F8),
    pitchOdakaBorder: Color(0xFFCFC7E3),
    shadowHard: Color(0xFF000000),
    shadowSoft: Color(0x0F1C1B19),
  );

  /// Dark palette: near-black ink, mint accent.
  static const cinema = HiyoriPalette(
    name: 'cinema',
    brightness: Brightness.dark,
    canvas: Color(0xFF131313),
    canvasTint: Color(0xFF171717),
    surface: Color(0xFF1A1A1A),
    surfaceSunken: Color(0xFF151515),
    surfaceHeader: Color(0xFF1F1F1F),
    surfaceOverlay: Color(0xFF202020),
    border: Color(0xFF2E2E2E),
    borderSubtle: Color(0xFF242424),
    borderStrong: Color(0xFF414141),
    textPrimary: Color(0xFFF2F0EC),
    textSecondary: Color(0xFFC9C6C0),
    textMuted: Color(0xFFA3A099),
    textOnAccent: Color(0xFF0F1512),
    accent: Color(0xFF7FBFA4),
    accentSoft: Color(0xFF1E2A24),
    accentWarm: Color(0xFFE5B678),
    accentWarmSoft: Color(0xFF241D12),
    success: Color(0xFF84D2A2),
    successSoft: Color(0xFF16231A),
    successBorder: Color(0xFF2F6B49),
    warning: Color(0xFFE5B678),
    warningSoft: Color(0xFF241D12),
    warningBorder: Color(0xFF6B5320),
    danger: Color(0xFFE88E8E),
    dangerSoft: Color(0xFF261616),
    dangerBorder: Color(0xFF7A3434),
    skeletonBase: Color(0xFF1F1F1F),
    skeletonHighlight: Color(0xFF262626),
    furigana: Color(0xFF9CC9B2),
    pitchHeiban: Color(0xFF84D2A2),
    pitchHeibanSoft: Color(0xFF16231A),
    pitchHeibanBorder: Color(0xFF2F6B49),
    pitchAtamadaka: Color(0xFFE88E8E),
    pitchAtamadakaSoft: Color(0xFF261616),
    pitchAtamadakaBorder: Color(0xFF7A3434),
    pitchNakadaka: Color(0xFFE5B678),
    pitchNakadakaSoft: Color(0xFF241D12),
    pitchNakadakaBorder: Color(0xFF6B5320),
    pitchOdaka: Color(0xFFB6A8E0),
    pitchOdakaSoft: Color(0xFF1E1B2A),
    pitchOdakaBorder: Color(0xFF4C4370),
    shadowHard: Color(0xFF000000),
    shadowSoft: Color(0x99000000),
  );

  final String name;
  final Brightness brightness;

  /// Page background (behind every scroll view).
  final Color canvas;

  /// Second stop of the page wash / column background.
  final Color canvasTint;

  /// Card and panel background.
  final Color surface;

  /// Inset wells, code blocks, unfilled tracks.
  final Color surfaceSunken;

  /// Section header background, one hair off [surface].
  final Color surfaceHeader;

  /// Sheets, menus and overlays above [surface].
  final Color surfaceOverlay;

  final Color border;
  final Color borderSubtle;
  final Color borderStrong;

  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textOnAccent;

  /// The one saturated colour on a screen.
  final Color accent;
  final Color accentSoft;

  /// Warm accent (study chips, active sentence marker).
  final Color accentWarm;
  final Color accentWarmSoft;

  final Color success;
  final Color successSoft;
  final Color successBorder;
  final Color warning;
  final Color warningSoft;
  final Color warningBorder;
  final Color danger;
  final Color dangerSoft;
  final Color dangerBorder;

  final Color skeletonBase;
  final Color skeletonHighlight;

  /// Ruby/furigana annotation colour.
  final Color furigana;

  /// Pitch-accent pills, one triple per pattern (see [PitchAccentPattern]).
  final Color pitchHeiban;
  final Color pitchHeibanSoft;
  final Color pitchHeibanBorder;
  final Color pitchAtamadaka;
  final Color pitchAtamadakaSoft;
  final Color pitchAtamadakaBorder;
  final Color pitchNakadaka;
  final Color pitchNakadakaSoft;
  final Color pitchNakadakaBorder;
  final Color pitchOdaka;
  final Color pitchOdakaSoft;
  final Color pitchOdakaBorder;

  /// The ink used by the (rare) blurred shadow. Flat cards no longer paint a
  /// coloured offset, so this is only read by [overlayShadow].
  final Color shadowHard;

  /// The single soft shadow used by floating sheets.
  final Color shadowSoft;

  /// Cards are flat: the hairline border carries the edge.
  List<BoxShadow> get cardShadow => const <BoxShadow>[];

  /// The same flat treatment, kept so callers never branch on variant.
  List<BoxShadow> get shellShadow => const <BoxShadow>[];

  /// The only elevation in the system, for sheets that float.
  List<BoxShadow> get overlayShadow => <BoxShadow>[
    BoxShadow(color: shadowSoft, offset: const Offset(0, 6), blurRadius: 20),
  ];

  Color get focusRing => accent;

  /// Muted fill that recolours the same tokens at a lower emphasis.
  HiyoriPalette get quiet => this;
}

/// 4px spacing scale. Named by role, not by pixel count, so rhythm changes
/// stay in one place.
abstract final class HiyoriSpace {
  /// 4 — icon-to-label.
  static const double xxs = 4;

  /// 8 — inside a chip.
  static const double xs = 8;

  /// 12 — between chips.
  static const double sm = 12;

  /// 16 — card padding, list gutter.
  static const double md = 16;

  /// 20 — section padding.
  static const double lg = 20;

  /// 28 — between sections.
  static const double xl = 28;

  /// 40 — page top padding.
  static const double xxl = 40;

  /// Minimum touch target (Material and WCAG 2.2 both want 44–48).
  static const double touchTarget = 48;
}

/// Three radii and a pill. Small on purpose: on a phone a 16 px corner already
/// reads as a bubble, so panels sit at 10 and controls at 8.
abstract final class HiyoriRadius {
  static const double tag = 8;
  static const double button = 12;
  static const double card = 16;
  static const double sheet = 20;
  static const double pill = 999;

  static const BorderRadius tagAll = BorderRadius.all(Radius.circular(tag));
  static const BorderRadius buttonAll = BorderRadius.all(
    Radius.circular(button),
  );
  static const BorderRadius cardAll = BorderRadius.all(Radius.circular(card));
  static const BorderRadius sheetTop = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

/// Motion budget: feedback is 120–240 ms, layout 240–400 ms. Everything
/// reverses to [Curves.easeInCubic] on exit and is skipped entirely when
/// `MediaQuery.disableAnimations` is true (see [HiyoriMotion.of]).
abstract final class HiyoriMotion {
  /// 120 ms — colour, opacity, focus ring.
  static const Duration feedback = Duration(milliseconds: 120);

  /// 200 ms — press scale, chip selection.
  static const Duration state = Duration(milliseconds: 200);

  /// 320 ms — sheet and panel entrance.
  static const Duration layout = Duration(milliseconds: 320);

  /// 400 ms — screen transition.
  static const Duration screen = Duration(milliseconds: 400);

  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
  static const Curve move = Curves.easeInOutCubic;

  /// `Duration.zero` when the platform asks for reduced motion, so callers can
  /// pass the result straight into an `AnimatedContainer`/`AnimationController`.
  static Duration respect(BuildContext context, Duration duration) {
    final MediaQueryData? query = MediaQuery.maybeOf(context);
    final bool reduced =
        query?.disableAnimations == true ||
        (query?.accessibleNavigation ?? false);
    return reduced ? Duration.zero : duration;
  }
}

/// One display face (the platform UI face) and one text face (the same family,
/// scaled) on a six-step scale, plus the CJK metrics that keep ruby from
/// clipping. Hiyori ships no bundled fonts: Android's `sans-serif` resolves to
/// Roboto for Latin and Noto Sans CJK for Japanese, and the fallback chain
/// covers OEM and desktop previews.
abstract final class HiyoriType {
  static const String family = 'sans-serif';
  static const String displayFamily = 'sans-serif';

  /// Japanese fallbacks, in priority order. `Noto Sans CJK JP` is what Android
  /// uses; the others cover previewers and OEM skins.
  static const List<String> japaneseFallbacks = <String>[
    'Noto Sans CJK JP',
    'Noto Sans JP',
    'Hiragino Sans',
    'Yu Gothic',
    'Meiryo',
  ];

  /// Japanese body copy needs slack for ruby above the line.
  static const double cjkHeight = 1.75;

  /// Latin body copy.
  static const double latinHeight = 1.5;

  /// The annotation is 68% of the base size.
  static const double furiganaScale = 0.68;

  /// Height of the ruby line box in `em`: 68% size on a 1.15 line box.
  static const double furiganaBoxEm = furiganaScale * 1.15;

  /// Breathing room between the ruby box and the line above it, in `em`.
  static const double furiganaGapEm = 0.05;

  /// Extra height, in `em`, that a ruby-carrying line must add on top of
  /// [cjkHeight] so the annotation never clips: the part of the ruby box that
  /// pokes past the half-leading of the line box.
  static const double furiganaExtraEm =
      furiganaBoxEm + furiganaGapEm - (cjkHeight - 1) / 2;

  /// `letter-spacing: 0.02em` on furigana, expressed as a fraction so it can be
  /// scaled to any size.
  static const double furiganaTracking = 0.02;

  static const FontWeight furiganaWeight = FontWeight.w600;

  static const double displaySize = 26;
  static const double titleSize = 18;
  static const double subtitleSize = 16;
  static const double bodySize = 15;
  static const double labelSize = 13;
  static const double captionSize = 12;

  /// Line height a Japanese paragraph needs so stacked ruby never collides.
  static double cjkLineHeight(double fontSize) =>
      (fontSize * (cjkHeight + furiganaExtraEm)).ceilToDouble();

  static TextStyle furiganaStyle(double baseSize, Color color) => TextStyle(
    fontSize: baseSize * furiganaScale,
    height: 1.15,
    fontWeight: furiganaWeight,
    letterSpacing: baseSize * furiganaScale * furiganaTracking,
    color: color,
  );

  /// The full text theme. `height` is set per role so a Japanese title and a
  /// Latin title sit on the same rhythm.
  ///
  /// Headings stop at w600 with negative tracking: heavy bold display type is
  /// the fastest way for an interface to look machine-made.
  static TextTheme textTheme(HiyoriPalette palette) {
    final Color primary = palette.textPrimary;
    final Color secondary = palette.textSecondary;
    final Color muted = palette.textMuted;

    TextStyle base(
      double size,
      FontWeight weight,
      Color color,
      double height, {
      double tracking = 0,
    }) => TextStyle(
      fontFamily: family,
      fontFamilyFallback: japaneseFallbacks,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: tracking,
    );

    return TextTheme(
      displaySmall: base(
        displaySize,
        FontWeight.w600,
        primary,
        1.16,
        tracking: -0.6,
      ),
      headlineSmall: base(
        titleSize,
        FontWeight.w600,
        primary,
        1.3,
        tracking: -0.3,
      ),
      titleMedium: base(
        subtitleSize,
        FontWeight.w600,
        primary,
        1.35,
        tracking: -0.15,
      ),
      bodyLarge: base(bodySize, FontWeight.w400, primary, latinHeight),
      bodyMedium: base(bodySize, FontWeight.w400, secondary, latinHeight),
      labelLarge: base(labelSize, FontWeight.w500, secondary, 1.3),
      labelMedium: base(captionSize, FontWeight.w500, muted, 1.3),
      labelSmall: base(11, FontWeight.w500, muted, 1.2, tracking: 0.4),
    );
  }
}

/// Wraps a [HiyoriPalette] so any widget can read tokens through the theme.
@immutable
class HiyoriTokens extends ThemeExtension<HiyoriTokens> {
  const HiyoriTokens({
    required this.palette,
    required this.text,
  });

  final HiyoriPalette palette;
  final TextTheme text;

  static HiyoriTokens of(BuildContext context) {
    final HiyoriTokens? tokens = maybeOf(context);
    if (tokens != null) return tokens;
    // A widget rendered outside HiyoriTheme (a test harness, a tool preview)
    // still gets the palette that matches the ambient brightness.
    final HiyoriPalette fallback =
        Theme.of(context).brightness == Brightness.dark
        ? HiyoriPalette.cinema
        : HiyoriPalette.study;
    return HiyoriTokens(
      palette: fallback,
      text: HiyoriType.textTheme(fallback),
    );
  }

  static HiyoriTokens? maybeOf(BuildContext context) =>
      Theme.of(context).extension<HiyoriTokens>();

  @override
  HiyoriTokens copyWith({HiyoriPalette? palette, TextTheme? text}) =>
      HiyoriTokens(palette: palette ?? this.palette, text: text ?? this.text);

  @override
  HiyoriTokens lerp(ThemeExtension<HiyoriTokens>? other, double t) {
    if (other is! HiyoriTokens) return this;
    // Theme switches swap instantly; interpolating a palette mid-flight would
    // pass through colours that fail contrast.
    return t < 0.5 ? this : other;
  }
}
