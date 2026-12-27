import 'package:material_ui/material_ui.dart';

/// Design tokens for Hiyori.
///
/// Hiyori (日和) means fine weather. The look follows from that: warm daylight,
/// a leaf-green accent, and one sunny yellow for the next thing to press. The
/// sky over the home page is the only place with more colour.
///
/// * [HiyoriPalette.study]: day. * [HiyoriPalette.cinema]: night.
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
    required this.sun,
    required this.onSun,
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

  /// Day.
  static const study = HiyoriPalette(
    name: 'siang',
    brightness: Brightness.light,
    canvas: Color(0xFFFAF7F0),
    canvasTint: Color(0xFFF3EEE2),
    surface: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFF6F2E9),
    // Only a hair off the card: the luminance step separates the header, not a
    // coloured rail.
    surfaceHeader: Color(0xFFFFFFFF),
    surfaceOverlay: Color(0xFFFFFFFF),
    border: Color(0xFFECE6DA),
    borderSubtle: Color(0xFFF3EFE6),
    borderStrong: Color(0xFFD6CEBE),
    textPrimary: Color(0xFF1E211C),
    textSecondary: Color(0xFF464B42),
    textMuted: Color(0xFF666A5F),
    textOnAccent: Color(0xFFFFFFFF),
    accent: Color(0xFF12694F),
    accentSoft: Color(0xFFDDF1E8),
    accentWarm: Color(0xFF8A5A12),
    accentWarmSoft: Color(0xFFFAF3E6),
    sun: Color(0xFFFFC94D),
    onSun: Color(0xFF3A2A05),
    success: Color(0xFF1F6B3F),
    successSoft: Color(0xFFEDF5F0),
    successBorder: Color(0xFFBFD8C7),
    warning: Color(0xFF7A4A12),
    warningSoft: Color(0xFFFBF3E7),
    warningBorder: Color(0xFFE8D9BD),
    danger: Color(0xFFA32F2F),
    dangerSoft: Color(0xFFFAEDED),
    dangerBorder: Color(0xFFE2BFBF),
    skeletonBase: Color(0xFFF1EDE3),
    skeletonHighlight: Color(0xFFFAF7F0),
    furigana: Color(0xFF2B6A55),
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

  /// Night.
  static const cinema = HiyoriPalette(
    name: 'malam',
    brightness: Brightness.dark,
    canvas: Color(0xFF101613),
    canvasTint: Color(0xFF141B18),
    surface: Color(0xFF19211D),
    surfaceSunken: Color(0xFF131A17),
    surfaceHeader: Color(0xFF19211D),
    surfaceOverlay: Color(0xFF202A25),
    border: Color(0xFF2A352F),
    borderSubtle: Color(0xFF222C27),
    borderStrong: Color(0xFF435249),
    textPrimary: Color(0xFFEFF3EE),
    textSecondary: Color(0xFFC6CEC7),
    textMuted: Color(0xFF9CA89F),
    textOnAccent: Color(0xFF0B1712),
    accent: Color(0xFF7FD1AE),
    accentSoft: Color(0xFF1E3329),
    accentWarm: Color(0xFFE5B678),
    accentWarmSoft: Color(0xFF241D12),
    sun: Color(0xFFFFC94D),
    onSun: Color(0xFF3A2A05),
    success: Color(0xFF84D2A2),
    successSoft: Color(0xFF16231A),
    successBorder: Color(0xFF2F6B49),
    warning: Color(0xFFE5B678),
    warningSoft: Color(0xFF241D12),
    warningBorder: Color(0xFF6B5320),
    danger: Color(0xFFE88E8E),
    dangerSoft: Color(0xFF261616),
    dangerBorder: Color(0xFF7A3434),
    skeletonBase: Color(0xFF1E2723),
    skeletonHighlight: Color(0xFF27322C),
    furigana: Color(0xFF9BD3BA),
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

  /// Sunlight: the one thing to press next (play, continue). Never a text colour.
  final Color sun;
  final Color onSun;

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

/// Four radii and a pill, soft enough to feel friendly without turning panels into bubbles.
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

/// Nunito for Latin text and digits, bundled as three small Latin-only files
/// (OFL, `fonts/OFL.txt`). Japanese falls through to the phone's own Noto Sans
/// CJK, so no Japanese font is shipped.
abstract final class HiyoriType {
  static const String family = 'Nunito';
  static const String displayFamily = 'Nunito';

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

  static const double displaySize = 28;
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
      displaySmall: base(displaySize, FontWeight.w800, primary, 1.16, tracking: -0.4),
      headlineSmall: base(titleSize, FontWeight.w800, primary, 1.3, tracking: -0.2),
      titleMedium: base(subtitleSize, FontWeight.w700, primary, 1.35),
      bodyLarge: base(bodySize, FontWeight.w500, primary, latinHeight),
      bodyMedium: base(bodySize, FontWeight.w500, secondary, latinHeight),
      labelLarge: base(labelSize, FontWeight.w700, secondary, 1.3),
      labelMedium: base(captionSize, FontWeight.w600, muted, 1.3),
      labelSmall: base(11, FontWeight.w700, muted, 1.2, tracking: 0.4),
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
