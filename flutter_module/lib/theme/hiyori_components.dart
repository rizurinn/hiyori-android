import 'package:material_ui/material_ui.dart';

import 'hiyori_tokens.dart';

/// Base UI primitives for Hiyori.
///
/// Every component reads [HiyoriTokens] and never a raw colour, so light and
/// dark come for free. Interactive components carry the full state set
/// (default, hover, focus, pressed, disabled) and expose a 48 px tap target.
/// Loading and empty/error surfaces are first-class here because every screen
/// must render them without crashing.

/// Paper, sunken or floating shell. Matches miteiru's `UI_PANEL_VARIANTS`
/// (`default` / `plain` / `live`) and adds the dark shell used by the player.
enum HiyoriCardVariant { paper, sunken, shell }

/// A section panel with an optional header rail.
///
/// The light variant reproduces miteiru's stacked-paper look: white card,
/// `blue-200` hairline, and a 2 px hard offset shadow with no blur. When
/// [onTap] is set, the card also has hover, focus and pressed states and
/// collapses its shadow while pressed.
class HiyoriSectionCard extends StatefulWidget {
  const HiyoriSectionCard({
    super.key,
    this.title,
    this.eyebrow,
    this.icon,
    this.trailing,
    this.child,
    this.footer,
    this.onTap,
    this.variant = HiyoriCardVariant.paper,
    this.dense = false,
  });

  final String? title;
  final String? eyebrow;
  final IconData? icon;
  final Widget? trailing;
  final Widget? child;
  final Widget? footer;
  final VoidCallback? onTap;
  final HiyoriCardVariant variant;
  final bool dense;

  @override
  State<HiyoriSectionCard> createState() => _HiyoriSectionCardState();
}

class _HiyoriSectionCardState extends State<HiyoriSectionCard> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    final bool interactive = widget.onTap != null;

    final Color background = switch (widget.variant) {
      HiyoriCardVariant.paper => palette.surface,
      HiyoriCardVariant.sunken => palette.surfaceSunken,
      HiyoriCardVariant.shell => palette.surfaceOverlay,
    };
    final List<BoxShadow> shadow = widget.variant == HiyoriCardVariant.shell
        ? palette.overlayShadow
        : palette.cardShadow;

    final Color borderColor = _focused
        ? palette.accent
        : _hovered && interactive
        ? palette.borderStrong
        : palette.border;
    final double borderWidth = _focused ? 2 : 1;

    final Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (widget.title != null || widget.eyebrow != null || widget.trailing != null)
          _Header(
            eyebrow: widget.eyebrow,
            title: widget.title,
            icon: widget.icon,
            trailing: widget.trailing,
            dense: widget.dense,
          ),
        if (widget.child != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              widget.dense ? HiyoriSpace.sm : HiyoriSpace.md,
              widget.dense ? HiyoriSpace.xs : HiyoriSpace.sm,
              widget.dense ? HiyoriSpace.sm : HiyoriSpace.md,
              widget.footer == null
                  ? (widget.dense ? HiyoriSpace.sm : HiyoriSpace.md)
                  : HiyoriSpace.sm,
            ),
            child: widget.child!,
          ),
        if (widget.footer != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              widget.dense ? HiyoriSpace.sm : HiyoriSpace.md,
              0,
              widget.dense ? HiyoriSpace.sm : HiyoriSpace.md,
              widget.dense ? HiyoriSpace.sm : HiyoriSpace.md,
            ),
            child: widget.footer!,
          ),
      ],
    );

    Widget card = AnimatedContainer(
      duration: HiyoriMotion.respect(context, HiyoriMotion.state),
      curve: _pressed ? HiyoriMotion.exit : HiyoriMotion.enter,
      decoration: BoxDecoration(
        color: background,
        borderRadius: HiyoriRadius.cardAll,
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: _pressed
            ? const <BoxShadow>[]
            : (_hovered && interactive && widget.variant != HiyoriCardVariant.shell
                  ? <BoxShadow>[
                      BoxShadow(
                        color: palette.shadowHard,
                        offset: const Offset(0, 3),
                        blurRadius: 0,
                      ),
                    ]
                  : shadow),
      ),
      // The transparent Material gives ListTile/InkWell descendants an ink
      // surface to paint on (Flutter asserts if the nearest Material sits
      // outside the decorated box), and the clip keeps that ink on the paper.
      child: ClipRRect(
        borderRadius: HiyoriRadius.cardAll,
        child: Material(type: MaterialType.transparency, child: content),
      ),
    );

    if (!interactive) {
      if (widget.onTap == null) return card;
    }

    card = Semantics(
      button: true,
      child: FocusableActionDetector(
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap!();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap == null
              ? null
              : (_) => setState(() => _pressed = true),
          onTapCancel: widget.onTap == null
              ? null
              : () => setState(() => _pressed = false),
          onTapUp: widget.onTap == null
              ? null
              : (_) => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: card,
        ),
      ),
    );
    return card;
  }
}

class _Header extends StatelessWidget {
  const _Header({
    this.eyebrow,
    this.title,
    this.icon,
    this.trailing,
    this.dense = false,
  });

  final String? eyebrow;
  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    final TextTheme text = tokens.text;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? HiyoriSpace.sm : HiyoriSpace.md,
        vertical: dense ? HiyoriSpace.xs : HiyoriSpace.sm,
      ),
      decoration: BoxDecoration(
        color: palette.surfaceHeader,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(HiyoriRadius.card - 1),
        ),
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 18, color: palette.textSecondary),
            const SizedBox(width: HiyoriSpace.xs),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (eyebrow != null)
                  Text(
                    eyebrow!,
                    style: (text.labelSmall ?? const TextStyle()).copyWith(
                      color: palette.textMuted,
                      letterSpacing: 0.6,
                    ),
                  ),
                if (title != null)
                  Text(
                    title!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium,
                  ),
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: HiyoriSpace.xs),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// What a badge is reporting. Colours come from the palette intents, not from
/// per-status hex values.
enum HiyoriStatus { live, ready, pending, offline, error, neutral }

/// Small state pill: `Live`, `Ready`, `Queued`, `Offline`, `Error`.
class HiyoriStatusBadge extends StatelessWidget {
  const HiyoriStatusBadge({
    super.key,
    required this.label,
    this.status = HiyoriStatus.neutral,
    this.icon,
  });

  final String label;
  final HiyoriStatus status;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;

    final (Color fg, Color bg, Color border) = switch (status) {
      HiyoriStatus.live => (palette.success, palette.successSoft, palette.successBorder),
      HiyoriStatus.ready => (palette.accent, palette.accentSoft, palette.borderStrong),
      HiyoriStatus.pending => (palette.warning, palette.warningSoft, palette.warningBorder),
      HiyoriStatus.offline => (palette.textSecondary, palette.surfaceSunken, palette.border),
      HiyoriStatus.error => (palette.danger, palette.dangerSoft, palette.dangerBorder),
      HiyoriStatus.neutral => (palette.textMuted, palette.surfaceSunken, palette.border),
    };

    final IconData? resolvedIcon = icon ?? _defaultIcon;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: HiyoriSpace.xs,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: HiyoriRadius.pillAll,
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (resolvedIcon != null) ...<Widget>[
            Icon(resolvedIcon, size: 12, color: fg),
            const SizedBox(width: HiyoriSpace.xxs),
          ],
          Text(
            label,
            style: (tokens.text.labelSmall ?? const TextStyle()).copyWith(
              color: fg,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }

  IconData? get _defaultIcon => switch (status) {
    HiyoriStatus.live => Icons.play_arrow_rounded,
    HiyoriStatus.ready => Icons.check_circle_outline_rounded,
    HiyoriStatus.pending => Icons.schedule_rounded,
    HiyoriStatus.offline => Icons.cloud_off_rounded,
    HiyoriStatus.error => Icons.error_outline_rounded,
    HiyoriStatus.neutral => null,
  };
}

/// miteiru's four pitch patterns, with the wording from
/// `main/language/pitchAccent.ts` (`PITCH_PATTERN_LABEL` / `PITCH_PATTERN_EN`).
enum PitchAccentPattern {
  heiban('平板', 'heiban (flat)'),
  atamadaka('頭高', 'atamadaka (head-high)'),
  nakadaka('中高', 'nakadaka (middle-high)'),
  odaka('尾高', 'odaka (tail-high)');

  const PitchAccentPattern(this.japaneseLabel, this.englishLabel);

  final String japaneseLabel;
  final String englishLabel;
}

/// A pitch-accent pill in miteiru's colours: emerald / rose / amber / violet,
/// the same mapping `PitchAccentSection.tsx` uses.
class HiyoriPitchAccentTag extends StatelessWidget {
  const HiyoriPitchAccentTag({
    super.key,
    required this.pattern,
    this.accentPattern,
    this.showEnglish = false,
  });

  final PitchAccentPattern pattern;

  /// The numeric accent pattern (e.g. `0`, `1`, `3`), shown before the label
  /// when the dictionary supplies one.
  final int? accentPattern;
  final bool showEnglish;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;

    final (Color fg, Color bg, Color border) = switch (pattern) {
      PitchAccentPattern.heiban => (
        palette.pitchHeiban,
        palette.pitchHeibanSoft,
        palette.pitchHeibanBorder,
      ),
      PitchAccentPattern.atamadaka => (
        palette.pitchAtamadaka,
        palette.pitchAtamadakaSoft,
        palette.pitchAtamadakaBorder,
      ),
      PitchAccentPattern.nakadaka => (
        palette.pitchNakadaka,
        palette.pitchNakadakaSoft,
        palette.pitchNakadakaBorder,
      ),
      PitchAccentPattern.odaka => (
        palette.pitchOdaka,
        palette.pitchOdakaSoft,
        palette.pitchOdakaBorder,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: HiyoriSpace.xs,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: HiyoriRadius.tagAll,
        border: Border.all(color: border),
      ),
      child: Text(
        <String>[
          if (accentPattern != null) '[$accentPattern]',
          pattern.japaneseLabel,
          if (showEnglish) pattern.englishLabel,
        ].join(' '),
        style: (tokens.text.labelSmall ?? const TextStyle()).copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Shimmering placeholder block.
///
/// Reserved in the final layout so content arrives without a jump. The shimmer
/// is a two-stop gradient sweep; with reduced motion enabled it renders a flat
/// block instead of animating.
class HiyoriSkeleton extends StatefulWidget {
  const HiyoriSkeleton({
    super.key,
    this.width,
    this.height = 14,
    this.radius = HiyoriRadius.tag,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<HiyoriSkeleton> createState() => _HiyoriSkeletonState();
}

class _HiyoriSkeletonState extends State<HiyoriSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduced) {
      if (_controller.isAnimating) _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    final BorderRadius radius = BorderRadius.circular(widget.radius);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final double t = _controller.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment(-1 + t * 2, 0),
              end: Alignment(0 + t * 2, 0),
              colors: <Color>[
                palette.skeletonBase,
                palette.skeletonHighlight,
                palette.skeletonBase,
              ],
              stops: const <double>[0.25, 0.5, 0.75],
            ),
          ),
        );
      },
    );
  }
}

/// A loading placeholder for a list of cards: three rows of title + two lines,
/// shaped like the real card so the layout does not shift on arrival.
class HiyoriSkeletonList extends StatelessWidget {
  const HiyoriSkeletonList({super.key, this.rows = 3});

  final int rows;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    return Semantics(
      label: 'Memuat',
      child: Column(
        children: List<Widget>.generate(rows, (int index) {
          return Padding(
            padding: const EdgeInsets.only(bottom: HiyoriSpace.sm),
            child: Container(
              padding: const EdgeInsets.all(HiyoriSpace.md),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: HiyoriRadius.cardAll,
                border: Border.all(color: palette.border),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  HiyoriSkeleton(width: 140, height: 16),
                  SizedBox(height: HiyoriSpace.sm),
                  HiyoriSkeleton(height: 12),
                  SizedBox(height: HiyoriSpace.xs),
                  HiyoriSkeleton(width: 220, height: 12),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Nothing-here state with a next step.
class HiyoriEmptyState extends StatelessWidget {
  const HiyoriEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_rounded,
    this.action,
    this.actionLabel = 'Muat ulang',
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final Widget? action;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(HiyoriSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: palette.surfaceSunken,
                borderRadius: HiyoriRadius.cardAll,
                border: Border.all(color: palette.border),
              ),
              child: Icon(icon, size: 26, color: palette.textMuted),
            ),
            const SizedBox(height: HiyoriSpace.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: tokens.text.titleMedium,
            ),
            const SizedBox(height: HiyoriSpace.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: tokens.text.bodyMedium?.copyWith(
                  color: palette.textMuted,
                ),
              ),
            ),
            if (action != null || onAction != null) ...<Widget>[
              const SizedBox(height: HiyoriSpace.lg),
              action ??
                  FilledButton.icon(
                    onPressed: onAction,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(actionLabel),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Failure state with a retry. [details] is collapsed to two lines so a long
/// platform exception cannot push the retry button off screen.
class HiyoriErrorState extends StatelessWidget {
  const HiyoriErrorState({
    super.key,
    required this.message,
    this.title = 'Terjadi kesalahan',
    this.details,
    this.retryLabel = 'Coba lagi',
    this.onRetry,
  });

  final String title;
  final String message;
  final String? details;
  final String retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(HiyoriSpace.xl),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.all(HiyoriSpace.lg),
          decoration: BoxDecoration(
            color: palette.dangerSoft,
            borderRadius: HiyoriRadius.cardAll,
            border: Border.all(color: palette.dangerBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.error_outline_rounded,
                    size: 20,
                    color: palette.danger,
                  ),
                  const SizedBox(width: HiyoriSpace.xs),
                  Expanded(
                    child: Text(
                      title,
                      style: tokens.text.titleMedium?.copyWith(
                        color: palette.danger,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: HiyoriSpace.xs),
              Text(
                message,
                style: tokens.text.bodyMedium?.copyWith(
                  color: palette.textSecondary,
                ),
              ),
              if (details != null) ...<Widget>[
                const SizedBox(height: HiyoriSpace.xs),
                Text(
                  details!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.text.labelMedium?.copyWith(
                    color: palette.textMuted,
                  ),
                ),
              ],
              if (onRetry != null) ...<Widget>[
                const SizedBox(height: HiyoriSpace.md),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(retryLabel),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Japanese body text with the CJK line height and font fallback chain applied,
/// so stacked furigana never clips. M3 layers ruby on top of this style.
class HiyoriJapaneseText extends StatelessWidget {
  const HiyoriJapaneseText(
    this.text, {
    super.key,
    this.size = HiyoriType.bodySize,
    this.color,
    this.textAlign,
    this.maxLines,
  });

  final String text;
  final double size;
  final Color? color;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    return Text(
      text,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: HiyoriType.family,
        fontFamilyFallback: HiyoriType.japaneseFallbacks,
        fontSize: size,
        height: HiyoriType.cjkHeight,
        color: color ?? palette.textPrimary,
      ),
      strutStyle: StrutStyle(
        fontFamily: HiyoriType.family,
        fontFamilyFallback: HiyoriType.japaneseFallbacks,
        fontSize: size,
        height: HiyoriType.cjkHeight,
        forceStrutHeight: true,
      ),
    );
  }
}
