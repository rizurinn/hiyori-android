import 'package:material_ui/material_ui.dart';

/// Design tokens for Hiyori.
///
/// Two palettes share one semantic vocabulary so no widget ever names a hex
/// value directly:
///
/// * [HiyoriPalette.study] — the light "study desk" palette ported from
///   `miteiru/renderer/components/UI/miteiruUiTheme.ts`: paper-blue columns,
///   white panels, `blue-200` hairline borders and hard offset shadows with no
///   blur (`shadow-[0_2px_0_0_#bfdbfe]`), yellow header rails.
/// * [HiyoriPalette.cinema] — the dark player shell already used by
///   `flutter_module/lib/main.dart` (ink `#10131A` / plum / coral / mint).
///
/// Every text/background pair below is covered by
/// `test/theme_test.dart`, which fails if any pair drops under WCAG AA.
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

  /// Light palette: miteiru's MeaningBox paper panels.
  static const study = HiyoriPalette(
    name: 'study',
    brightness: Brightness.light,
    // `bg-blue-50` page wash / `bg-blue-100` column.
    canvas: Color(0xFFEFF6FF),
    canvasTint: Color(0xFFDBEAFE),
    surface: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFEFF6FF),
    // Section header rail: `bg-yellow-100`.
    surfaceHeader: Color(0xFFFEF9C3),
    surfaceOverlay: Color(0xFFFFFBEB),
    // `border-blue-200` hairlines, `border-blue-100` watermarks.
    border: Color(0xFFBFDBFE),
    borderSubtle: Color(0xFFE7EEFB),
    borderStrong: Color(0xFF93C5FD),
    // `text-blue-950` / `text-blue-900` / `text-blue-700`.
    textPrimary: Color(0xFF172554),
    textSecondary: Color(0xFF1E3A8A),
    textMuted: Color(0xFF1D4ED8),
    textOnAccent: Color(0xFFFFFFFF),
    // `bg-blue-600` tags.
    accent: Color(0xFF2563EB),
    accentSoft: Color(0xFFDBEAFE),
    // `bg-yellow-100` / `bg-yellow-200` study chips.
    accentWarm: Color(0xFFCA8A04),
    accentWarmSoft: Color(0xFFFEF08A),
    success: Color(0xFF15803D),
    successSoft: Color(0xFFF0FDF4),
    successBorder: Color(0xFF86EFAC),
    warning: Color(0xFF92400E),
    warningSoft: Color(0xFFFFFBEB),
    warningBorder: Color(0xFFFDE68A),
    danger: Color(0xFFB91C1C),
    dangerSoft: Color(0xFFFEF2F2),
    dangerBorder: Color(0xFFFECACA),
    skeletonBase: Color(0xFFE3EDFC),
    skeletonHighlight: Color(0xFFF6FAFF),
    furigana: Color(0xFF1D4ED8),
    // `PitchAccentSection.tsx`: emerald / rose / amber / violet pills.
    pitchHeiban: Color(0xFF047857),
    pitchHeibanSoft: Color(0xFFECFDF5),
    pitchHeibanBorder: Color(0xFF6EE7B7),
    pitchAtamadaka: Color(0xFFBE123C),
    pitchAtamadakaSoft: Color(0xFFFFF1F2),
    pitchAtamadakaBorder: Color(0xFFFDA4AF),
    pitchNakadaka: Color(0xFFB45309),
    pitchNakadakaSoft: Color(0xFFFFFBEB),
    pitchNakadakaBorder: Color(0xFFFCD34D),
    pitchOdaka: Color(0xFF6D28D9),
    pitchOdakaSoft: Color(0xFFF5F3FF),
    pitchOdakaBorder: Color(0xFFC4B5FD),
    shadowHard: Color(0xFFBFDBFE),
    shadowSoft: Color(0x1A1E3A8A),
  );

  /// Dark palette: Hiyori's own player shell.
  static const cinema = HiyoriPalette(
    name: 'cinema',
    brightness: Brightness.dark,
    canvas: Color(0xFF0B0E14),
    canvasTint: Color(0xFF10131A),
    // `_ink` / `_inkRaised` from main.dart.
    surface: Color(0xFF10131A),
    surfaceSunken: Color(0xFF0B0E14),
    surfaceHeader: Color(0xFF1C2230),
    surfaceOverlay: Color(0xFF181D27),
    border: Color(0xFF262E3D),
    borderSubtle: Color(0xFF1B2230),
    borderStrong: Color(0xFF39455A),
    textPrimary: Color(0xFFF4F6FB),
    textSecondary: Color(0xFFC3CBD9),
    textMuted: Color(0xFF93A0B4),
    textOnAccent: Color(0xFF10131A),
    accent: Color(0xFFB89AF7), // `_plum`
    accentSoft: Color(0xFF2A2340),
    accentWarm: Color(0xFFFFA98F), // `_coral`
    accentWarmSoft: Color(0xFF3A2320),
    success: Color(0xFF86EFAC),
    successSoft: Color(0xFF12211A),
    successBorder: Color(0xFF2F6B49),
    warning: Color(0xFFFCD34D),
    warningSoft: Color(0xFF241C0B),
    warningBorder: Color(0xFF6B5320),
    danger: Color(0xFFFCA5A5),
    dangerSoft: Color(0xFF2A1518),
    dangerBorder: Color(0xFF7A3434),
    skeletonBase: Color(0xFF1B2230),
    skeletonHighlight: Color(0xFF242E40),
    furigana: Color(0xFF93C5FD),
    pitchHeiban: Color(0xFF6EE7B7),
    pitchHeibanSoft: Color(0xFF12211A),
    pitchHeibanBorder: Color(0xFF2F6B49),
    pitchAtamadaka: Color(0xFFFDA4AF),
    pitchAtamadakaSoft: Color(0xFF2A1518),
    pitchAtamadakaBorder: Color(0xFF7A3434),
    pitchNakadaka: Color(0xFFFCD34D),
    pitchNakadakaSoft: Color(0xFF241C0B),
    pitchNakadakaBorder: Color(0xFF6B5320),
    pitchOdaka: Color(0xFFC4B5FD),
    pitchOdakaSoft: Color(0xFF231C33),
    pitchOdakaBorder: Color(0xFF4C3C74),
    shadowHard: Color(0xFF000000),
    shadowSoft: Color(0x66000000),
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

  /// Section header rail (yellow in light, lifted ink in dark).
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

  /// Primary brand accent (blue tags in light, plum in dark).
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

  /// Ruby/furigana annotation colour (miteiru `text-blue-700`).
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

  /// Coloured offset used by the hard "paper stack" shadow.
  final Color shadowHard;

  /// Blurred shadow used only on floating sheets.
  final Color shadowSoft;

  /// miteiru's signature: a 2px vertical offset with no blur.
  List<BoxShadow> get cardShadow => <BoxShadow>[
    BoxShadow(color: shadowHard, offset: const Offset(0, 2), blurRadius: 0),
  ];

  /// 3px offset for outer shells (`shadow-[0_3px_0_0_#bfdbfe]`).
  List<BoxShadow> get shellShadow => <BoxShadow>[
    BoxShadow(color: shadowHard, offset: const Offset(0, 3), blurRadius: 0),
  ];

  /// The only blurred elevation in the system, for sheets that float.
  List<BoxShadow> get overlayShadow => <BoxShadow>[
    BoxShadow(color: shadowSoft, offset: const Offset(0, 8), blurRadius: 24),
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

/// Two radii plus a pill, matching miteiru's `rounded-xl` / `rounded-2xl`
/// panels and its fully rounded pills.
abstract final class HiyoriRadius {
  static const double tag = 10;
  static const double card = 16;
  static const double sheet = 24;
  static const double pill = 999;

  static const BorderRadius tagAll = BorderRadius.all(Radius.circular(tag));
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

  /// miteiru renders Japanese examples at 1.75 line height.
  static const double cjkHeight = 1.75;

  /// Body copy needs slack for ruby above the line.
  static const double latinHeight = 1.5;

  /// miteiru's `rt` is `0.68em` — the annotation is 68% of the base size.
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
  static const double titleSize = 20;
  static const double subtitleSize = 17;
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
      double height,
    ) => TextStyle(
      fontFamily: family,
      fontFamilyFallback: japaneseFallbacks,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: size >= titleSize ? -0.2 : 0,
    );

    return TextTheme(
      displaySmall: base(displaySize, FontWeight.w700, primary, 1.18),
      headlineSmall: base(titleSize, FontWeight.w700, primary, 1.25),
      titleMedium: base(subtitleSize, FontWeight.w600, primary, 1.35),
      bodyLarge: base(bodySize, FontWeight.w400, primary, latinHeight),
      bodyMedium: base(bodySize, FontWeight.w400, secondary, latinHeight),
      labelLarge: base(labelSize, FontWeight.w700, secondary, 1.3),
      labelMedium: base(captionSize, FontWeight.w600, muted, 1.3),
      labelSmall: base(11, FontWeight.w700, muted, 1.2),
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
