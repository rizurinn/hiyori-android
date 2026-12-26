import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'hiyori_tokens.dart';

/// Builds the two [ThemeData] instances Hiyori runs on.
///
/// `HiyoriTheme.light()` is the miteiru study desk (paper blue), `HiyoriTheme.dark()`
/// is the cinema shell. Both register [HiyoriTokens] so widgets read
/// `HiyoriTokens.of(context).palette` instead of a constant.
abstract final class HiyoriTheme {
  static ThemeData light() => _build(HiyoriPalette.study);

  static ThemeData dark() => _build(HiyoriPalette.cinema);

  static ThemeData of(Brightness brightness) =>
      brightness == Brightness.dark ? dark() : light();

  static ThemeData _build(HiyoriPalette palette) {
    final TextTheme text = HiyoriType.textTheme(palette);
    final bool isDark = palette.brightness == Brightness.dark;

    final ColorScheme scheme =
        (isDark
                ? const ColorScheme.dark()
                : const ColorScheme.light())
            .copyWith(
              primary: palette.accent,
              onPrimary: palette.textOnAccent,
              primaryContainer: palette.accentSoft,
              onPrimaryContainer: palette.textPrimary,
              secondary: palette.accentWarm,
              onSecondary: palette.textOnAccent,
              secondaryContainer: palette.accentWarmSoft,
              onSecondaryContainer: palette.textPrimary,
              tertiary: palette.success,
              onTertiary: palette.textOnAccent,
              error: palette.danger,
              onError: isDark ? palette.canvas : palette.textOnAccent,
              surface: palette.surface,
              onSurface: palette.textPrimary,
              surfaceContainerHighest: palette.surfaceSunken,
              outline: palette.borderStrong,
              outlineVariant: palette.border,
              shadow: palette.shadowHard,
              scrim: isDark ? const Color(0xCC000000) : const Color(0x66172554),
            );

    OutlineInputBorder inputBorder(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: HiyoriRadius.buttonAll,
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.canvas,
      canvasColor: palette.canvas,
      cardColor: palette.surface,
      dividerColor: palette.border,
      dividerTheme: DividerThemeData(
        color: palette.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      textTheme: text,
      primaryTextTheme: text,
      fontFamily: HiyoriType.family,
      fontFamilyFallback: HiyoriType.japaneseFallbacks,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      extensions: <ThemeExtension<dynamic>>[
        HiyoriTokens(palette: palette, text: text),
      ],
      appBarTheme: AppBarTheme(
        backgroundColor: palette.canvas,
        surfaceTintColor: Colors.transparent,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.headlineSmall,
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: HiyoriRadius.cardAll,
          side: BorderSide(color: palette.border),
        ),
      ),
      listTileTheme: ListTileThemeData(
        textColor: palette.textPrimary,
        iconColor: palette.textSecondary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: HiyoriSpace.md,
          vertical: HiyoriSpace.xxs,
        ),
        minVerticalPadding: HiyoriSpace.sm,
        shape: const RoundedRectangleBorder(
          borderRadius: HiyoriRadius.tagAll,
        ),
      ),
      iconTheme: IconThemeData(color: palette.textSecondary, size: 20),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(
            Size(HiyoriSpace.touchTarget, HiyoriSpace.touchTarget),
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
            if (states.contains(WidgetState.disabled)) {
              return palette.textMuted.withValues(alpha: 0.45);
            }
            if (states.contains(WidgetState.selected)) return palette.accent;
            return palette.textSecondary;
          }),
          overlayColor: WidgetStatePropertyAll<Color>(
            palette.accent.withValues(alpha: isDark ? 0.16 : 0.10),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(
            Size(HiyoriSpace.touchTarget, HiyoriSpace.touchTarget),
          ),
          padding: const WidgetStatePropertyAll<EdgeInsets>(
            EdgeInsets.symmetric(horizontal: HiyoriSpace.lg),
          ),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: HiyoriRadius.buttonAll),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            text.labelLarge ?? const TextStyle(),
          ),
          backgroundColor: WidgetStateProperty.resolveWith<Color>((states) {
            if (states.contains(WidgetState.disabled)) {
              return palette.accent.withValues(alpha: 0.35);
            }
            if (states.contains(WidgetState.pressed)) {
              return Color.alphaBlend(Colors.black.withValues(alpha: 0.12),
                  palette.accent);
            }
            return palette.accent;
          }),
          foregroundColor: WidgetStatePropertyAll<Color>(palette.textOnAccent),
          overlayColor: WidgetStateProperty.resolveWith<Color>((states) {
            if (states.contains(WidgetState.focused)) {
              return palette.textOnAccent.withValues(alpha: 0.16);
            }
            return palette.textOnAccent.withValues(alpha: 0.08);
          }),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(
            Size(HiyoriSpace.touchTarget, HiyoriSpace.touchTarget),
          ),
          padding: const WidgetStatePropertyAll<EdgeInsets>(
            EdgeInsets.symmetric(horizontal: HiyoriSpace.lg),
          ),
          shape: const WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: HiyoriRadius.buttonAll),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            text.labelLarge ?? const TextStyle(),
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
            if (states.contains(WidgetState.disabled)) {
              return palette.textMuted.withValues(alpha: 0.45);
            }
            return palette.textSecondary;
          }),
          backgroundColor: WidgetStateProperty.resolveWith<Color>((states) {
            if (states.contains(WidgetState.pressed)) {
              return palette.accentSoft;
            }
            return Colors.transparent;
          }),
          overlayColor: WidgetStatePropertyAll<Color>(
            palette.accent.withValues(alpha: 0.10),
          ),
          side: WidgetStateProperty.resolveWith<BorderSide>((states) {
            if (states.contains(WidgetState.disabled)) {
              return BorderSide(color: palette.border);
            }
            if (states.contains(WidgetState.focused) ||
                states.contains(WidgetState.pressed)) {
              return BorderSide(color: palette.accent, width: 2);
            }
            return BorderSide(color: palette.borderStrong);
          }),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(
            Size(HiyoriSpace.touchTarget, HiyoriSpace.touchTarget),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle>(
            text.labelLarge ?? const TextStyle(),
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
            if (states.contains(WidgetState.disabled)) {
              return palette.textMuted.withValues(alpha: 0.45);
            }
            return palette.accent;
          }),
          overlayColor: WidgetStatePropertyAll<Color>(
            palette.accent.withValues(alpha: 0.10),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: palette.surface,
        selectedColor: palette.accentSoft,
        disabledColor: palette.surfaceSunken,
        side: BorderSide(color: palette.border),
        shape: const RoundedRectangleBorder(
          borderRadius: HiyoriRadius.pillAll,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: HiyoriSpace.sm,
          vertical: HiyoriSpace.xxs,
        ),
        labelStyle: text.labelLarge,
        secondaryLabelStyle: text.labelLarge,
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceSunken,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: HiyoriSpace.md,
          vertical: HiyoriSpace.sm,
        ),
        hintStyle: text.bodyMedium?.copyWith(color: palette.textMuted),
        labelStyle: text.labelLarge,
        errorStyle: text.labelMedium?.copyWith(color: palette.danger),
        border: inputBorder(palette.border),
        enabledBorder: inputBorder(palette.border),
        disabledBorder: inputBorder(palette.borderSubtle),
        focusedBorder: inputBorder(palette.accent, width: 2),
        errorBorder: inputBorder(palette.danger),
        focusedErrorBorder: inputBorder(palette.danger, width: 2),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.accent,
        inactiveTrackColor: palette.border,
        thumbColor: palette.accent,
        overlayColor: palette.accent.withValues(alpha: 0.12),
        trackHeight: 4,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.textOnAccent;
          }
          return palette.textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.selected)) return palette.accent;
          return palette.surfaceSunken;
        }),
        trackOutlineColor: WidgetStatePropertyAll<Color>(palette.border),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: palette.surface,
        showDragHandle: true,
        dragHandleColor: palette.borderStrong,
        shape: const RoundedRectangleBorder(
          borderRadius: HiyoriRadius.sheetTop,
        ),
        constraints: const BoxConstraints(maxWidth: 640),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: HiyoriRadius.cardAll,
        ),
        titleTextStyle: text.headlineSmall,
        contentTextStyle: text.bodyMedium,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: palette.accentSoft,
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((
          states,
        ) {
          final base = text.labelMedium ?? const TextStyle();
          return states.contains(WidgetState.selected)
              ? base.copyWith(color: palette.textPrimary)
              : base.copyWith(color: palette.textMuted);
        }),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          return IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? palette.accent
                : palette.textMuted,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.textPrimary,
        contentTextStyle: text.bodyMedium?.copyWith(color: palette.surface),
        actionTextColor: palette.accentSoft,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: HiyoriRadius.buttonAll,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.accent,
        linearTrackColor: palette.border,
        circularTrackColor: palette.border,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.textPrimary,
          borderRadius: HiyoriRadius.tagAll,
        ),
        textStyle: text.labelMedium?.copyWith(color: palette.surface),
        waitDuration: const Duration(milliseconds: 400),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll<Color>(
          palette.borderStrong.withValues(alpha: 0.7),
        ),
        thickness: const WidgetStatePropertyAll<double>(3),
        radius: const Radius.circular(HiyoriRadius.pill),
      ),
    );
  }
}

/// System bar appearance for the shell.
///
/// The app draws edge to edge (targetSdk 35), so both bars are transparent and
/// only their icon brightness follows the theme: dark icons on the pale study
/// palette, light icons on the cinema palette.
abstract final class HiyoriSystemBars {
  static SystemUiOverlayStyle of(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          dark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    );
  }
}

/// The user-facing theme preference. `system` follows the Android setting;
/// the explicit choices override it for the current session.
enum HiyoriThemeMode {  system('Ikuti sistem', ThemeMode.system),
  light('Terang', ThemeMode.light),
  dark('Gelap', ThemeMode.dark);

  const HiyoriThemeMode(this.label, this.mode);

  final String label;
  final ThemeMode mode;

  /// Maps the persisted `themeMode` string from `LocalStore` back to a mode.
  static HiyoriThemeMode fromName(String? value) => switch (value) {
    'light' => HiyoriThemeMode.light,
    'dark' => HiyoriThemeMode.dark,
    _ => HiyoriThemeMode.system,
  };
}
