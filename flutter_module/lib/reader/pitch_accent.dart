import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/hiyori.dart';

/// Classifies a Yomichan pitch pattern for a word of [moraCount] mora.
///
/// Patterns are downstep positions: `[0]` is heiban (no drop), `[1]` is
/// atamadaka (drop after the first mora), a value inside the word is nakadaka,
/// and a value equal to the mora count is odaka (the particle drops).
PitchAccentPattern? pitchPatternFor(List<int> positions, int moraCount) {
  if (positions.isEmpty || moraCount <= 0) return null;
  final int accent = positions.first;
  if (accent <= 0) return PitchAccentPattern.heiban;
  if (accent >= moraCount) return PitchAccentPattern.odaka;
  if (accent == 1) return PitchAccentPattern.atamadaka;
  return PitchAccentPattern.nakadaka;
}

/// Mora step-line diagram: the pitch contour of a word, drawn as the little
/// staircase miteiru shows next to a definition.
///
/// Low mora sit on the lower rail, high mora on the upper rail, and the accent
/// core is underlined. Every colour comes from the M1 palette, so it reads in
/// both themes without a separate style.
class PitchAccentDiagram extends StatelessWidget {
  const PitchAccentDiagram({
    super.key,
    required this.positions,
    required this.moraCount,
    this.height = 34,
  });

  final List<int> positions;
  final int moraCount;
  final double height;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    final PitchAccentPattern? pattern = pitchPatternFor(positions, moraCount);
    if (pattern == null) return const SizedBox.shrink();
    final Color accent = switch (pattern) {
      PitchAccentPattern.heiban => palette.pitchHeiban,
      PitchAccentPattern.atamadaka => palette.pitchAtamadaka,
      PitchAccentPattern.nakadaka => palette.pitchNakadaka,
      PitchAccentPattern.odaka => palette.pitchOdaka,
    };
    return Semantics(
      label: 'Pitch accent: ${pattern.englishLabel}',
      child: SizedBox(
        height: height,
        width: math.max(60, moraCount * 18.0 + 24),
        child: CustomPaint(
          painter: _PitchContourPainter(
            positions: positions,
            moraCount: moraCount,
            accent: accent,
            rail: palette.borderStrong,
          ),
        ),
      ),
    );
  }
}

class _PitchContourPainter extends CustomPainter {
  _PitchContourPainter({
    required this.positions,
    required this.moraCount,
    required this.accent,
    required this.rail,
  });

  final List<int> positions;
  final int moraCount;
  final Color accent;
  final Color rail;

  @override
  void paint(Canvas canvas, Size size) {
    final int accentMora = positions.first;
    final double step = size.width / (moraCount + 1);
    final double highY = size.height * 0.3;
    final double lowY = size.height * 0.72;
    final Paint line = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = accent;
    final Paint dot = Paint()..color = accent;
    final Paint railPaint = Paint()
      ..strokeWidth = 1
      ..color = rail.withValues(alpha: 0.35);

    bool highAt(int index) {
      if (accentMora <= 0) return index != 0; // heiban: rises, stays high
      return index < accentMora;
    }

    final Path path = Path();
    for (var i = 0; i < moraCount; i++) {
      final double x = step * (i + 1);
      final double y = highAt(i) ? highY : lowY;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    // The particle after the word drops when the accent is odaka.
    if (accentMora > 0 && accentMora <= moraCount) {
      final double x = step * (moraCount + 1);
      path.lineTo(x, lowY);
    }
    canvas.drawLine(Offset(0, lowY), Offset(size.width, lowY), railPaint);
    canvas.drawPath(path, line);
    for (var i = 0; i < moraCount; i++) {
      final double x = step * (i + 1);
      final double y = highAt(i) ? highY : lowY;
      canvas.drawCircle(Offset(x, y), 3.2, dot);
    }
  }

  @override
  bool shouldRepaint(_PitchContourPainter oldDelegate) =>
      oldDelegate.positions != positions ||
      oldDelegate.moraCount != moraCount ||
      oldDelegate.accent != accent;
}

/// Pitch pill + mora diagram, the pair the dictionary sheet shows under a word.
class PitchAccentBlock extends StatelessWidget {
  const PitchAccentBlock({
    super.key,
    required this.positions,
    required this.moraCount,
    this.showEnglish = false,
  });

  final List<int> positions;
  final int moraCount;
  final bool showEnglish;

  @override
  Widget build(BuildContext context) {
    final PitchAccentPattern? pattern = pitchPatternFor(positions, moraCount);
    if (pattern == null) return const SizedBox.shrink();
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: HiyoriSpace.xs,
      runSpacing: HiyoriSpace.xxs,
      children: <Widget>[
        HiyoriPitchAccentTag(
          pattern: pattern,
          accentPattern: positions.first,
          showEnglish: showEnglish,
        ),
        PitchAccentDiagram(positions: positions, moraCount: moraCount),
      ],
    );
  }
}
