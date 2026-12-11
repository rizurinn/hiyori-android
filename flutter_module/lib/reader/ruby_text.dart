import 'package:material_ui/material_ui.dart';

import '../theme/hiyori.dart';

/// One ruby run: [text] is the surface slice, [reading] its kana annotation.
///
/// Runs arrive from the native segmenter, which aligns the reading to the kanji
/// runs only, so kana never gets furigana over it.
@immutable
class RubyRun {
  const RubyRun({required this.text, required this.reading});

  final String text;
  final String reading;

  factory RubyRun.fromMap(Map<Object?, Object?> map) => RubyRun(
    text: map['text']?.toString() ?? '',
    reading: map['reading']?.toString() ?? '',
  );

  bool get hasReading => reading.isNotEmpty;
}

/// A single token rendered as an atomic ruby unit.
///
/// The ruby slot is always reserved (an empty box when furigana is off or the run
/// is kana), so toggling furigana never reflows the sentence or shifts the line
/// the learner is reading. Width comes from the surface text, never the
/// annotation: a long reading can never widen the token.
class RubyWord extends StatelessWidget {
  const RubyWord({
    super.key,
    required this.surface,
    this.runs = const <RubyRun>[],
    this.size = 22,
    this.showFurigana = true,
    this.rubyScale = HiyoriType.furiganaScale,
    this.color,
    this.furiganaColor,
  });

  final String surface;
  final List<RubyRun> runs;
  final double size;
  final bool showFurigana;

  /// Furigana size as a fraction of the surface size (Settings › Ruby scale).
  final double rubyScale;
  final Color? color;
  final Color? furiganaColor;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    final double furiganaSize = size * rubyScale;
    // The slot grows with the chosen ruby scale, never with the toggle, so
    // furigana can neither clip nor reflow the sentence when switched on.
    final double slotHeight =
        size * (rubyScale > HiyoriType.furiganaScale ? rubyScale * 1.15 : HiyoriType.furiganaBoxEm);
    final TextStyle surfaceStyle = TextStyle(
      fontFamily: HiyoriType.family,
      fontFamilyFallback: HiyoriType.japaneseFallbacks,
      fontSize: size,
      height: 1.15,
      fontWeight: FontWeight.w600,
      color: color ?? palette.textPrimary,
    );
    final TextStyle rubyStyle = TextStyle(
      fontFamily: HiyoriType.family,
      fontFamilyFallback: HiyoriType.japaneseFallbacks,
      fontSize: furiganaSize,
      height: 1.1,
      letterSpacing: furiganaSize * HiyoriType.furiganaTracking,
      fontWeight: HiyoriType.furiganaWeight,
      color: furiganaColor ?? palette.furigana,
    );

    final bool drawRuby = showFurigana && runs.any((run) => run.hasReading);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          height: slotHeight,
          child: drawRuby
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: runs
                      .map(
                        (run) => Text(
                          run.reading,
                          style: rubyStyle,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                        ),
                      )
                      .toList(growable: false),
                )
              : null,
        ),
        Text(surface, style: surfaceStyle, maxLines: 1, softWrap: false),
      ],
    );
  }
}

/// A tokenised cue line: atomic ruby words laid out in a [Wrap], each tappable.
///
/// Wrapping happens between tokens, never inside one, so a kanji and its
/// furigana can never be split across lines.
class TokenizedCueText extends StatelessWidget {
  const TokenizedCueText({
    super.key,
    required this.tokens,
    this.onTap,
    this.size = 22,
    this.showFurigana = true,
    this.rubyScale = HiyoriType.furiganaScale,
    this.spacing = 2,
    this.runSpacing = 4,
    this.selectedIndex,
    this.color,
  });

  final List<CueToken> tokens;
  final ValueChanged<CueToken>? onTap;
  final double size;
  final bool showFurigana;
  final double rubyScale;
  final double spacing;
  final double runSpacing;
  final int? selectedIndex;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    return Wrap(
      spacing: spacing,
      runSpacing: runSpacing,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: tokens.map((token) {
        final bool selected = selectedIndex == token.startOffset;
        final Widget word = RubyWord(
          surface: token.surface,
          runs: token.ruby,
          size: size,
          showFurigana: showFurigana,
          rubyScale: rubyScale,
          color: color,
        );
        return Semantics(
          label: token.reading.isEmpty
              ? token.surface
              : '${token.surface}, ${token.reading}',
          button: onTap != null,
          child: InkWell(
            borderRadius: BorderRadius.circular(HiyoriRadius.tag),
            onTap: onTap == null ? null : () => onTap!(token),
            child: Container(
              constraints: const BoxConstraints(minWidth: 16),
              padding: EdgeInsets.symmetric(
                horizontal: token.surface.length > 1 ? 3 : 1,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: selected ? palette.accentSoft : null,
                borderRadius: BorderRadius.circular(HiyoriRadius.tag),
              ),
              child: word,
            ),
          ),
        );
      }).toList(growable: false),
    );
  }
}

/// One tappable word in a cue: the segmenter's output in render-ready form.
@immutable
class CueToken {
  const CueToken({
    required this.surface,
    this.reading = '',
    this.baseForm = '',
    this.partOfSpeech = 'other',
    this.startOffset = 0,
    this.endOffset = 0,
    this.pitchAccent = const <int>[],
    this.ruby = const <RubyRun>[],
  });

  final String surface;
  final String reading;
  final String baseForm;
  final String partOfSpeech;
  final int startOffset;
  final int endOffset;
  final List<int> pitchAccent;
  final List<RubyRun> ruby;

  factory CueToken.fromMap(Map<Object?, Object?> map) => CueToken(
    surface: map['surface']?.toString() ?? '',
    reading: map['reading']?.toString() ?? '',
    baseForm: map['baseForm']?.toString() ?? '',
    partOfSpeech: map['partOfSpeech']?.toString() ?? 'other',
    startOffset: (map['startOffset'] as num?)?.toInt() ?? 0,
    endOffset: (map['endOffset'] as num?)?.toInt() ?? 0,
    pitchAccent: (map['pitchAccent'] as List<Object?>? ?? const <Object?>[])
        .whereType<num>()
        .map((value) => value.toInt())
        .toList(growable: false),
    ruby: (map['ruby'] as List<Object?>? ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(RubyRun.fromMap)
        .toList(growable: false),
  );
}
