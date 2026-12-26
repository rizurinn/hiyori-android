part of '../app_shell.dart';

/// Imported subtitle lines over the video, in the chosen languages and place.
class SubtitleOverlay extends StatelessWidget {
  const SubtitleOverlay({
    super.key,
    required this.state,
    this.topInset = 0,
    this.bottomInset = 0,
  });

  final AppState state;

  /// Room the visible player controls need at either edge.
  final double topInset;
  final double bottomInset;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ValueListenableBuilder<int>(
      valueListenable: state.positionNotifier,
      builder: (context, positionMs, _) {
        final japanese = <Widget>[];
        final translated = <Widget>[];
        for (final cue in state.activeCuesFor(positionMs)) {
          final index = state.cues.indexOf(cue);
          final translation = state.subtitleLanguages == 'ja'
              ? null
              : state.translationForCue(index);
          if (state.subtitleLanguages != 'id' || translation == null) {
            japanese.add(
              IgnorePointer(
                child: Text(
                  cue.text,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: _style(20, Colors.white),
                ),
              ),
            );
          }
          if (translation != null) {
            translated.add(
              TranslationText(
                state: state,
                cueIndex: index,
                text: translation,
                textAlign: TextAlign.center,
                style: _style(17, const Color(0xFFFFE9A8)),
              ),
            );
          }
        }
        final top = switch (state.subtitlePlacement) {
          'top' => [...japanese, ...translated],
          'split' => japanese,
          _ => const <Widget>[],
        };
        final bottom = switch (state.subtitlePlacement) {
          'top' => const <Widget>[],
          'split' => translated,
          _ => [...japanese, ...translated],
        };
        final edge = box.maxHeight * state.subtitleBottomPadding;
        const move = Duration(milliseconds: 150);
        return Stack(
          children: [
            if (top.isNotEmpty)
              AnimatedPositioned(
                duration: move,
                left: 14,
                right: 14,
                top: max(edge, topInset),
                child: _block(top, box, Alignment.topCenter, topInset),
              ),
            if (bottom.isNotEmpty)
              AnimatedPositioned(
                duration: move,
                left: 14,
                right: 14,
                bottom: max(edge, bottomInset),
                child: _block(bottom, box, Alignment.bottomCenter, bottomInset),
              ),
          ],
        );
      },
    ),
  );

  TextStyle _style(double size, Color color) => TextStyle(
    color: color,
    fontSize: size * state.subtitleScale,
    fontWeight: FontWeight.w700,
    shadows: const [
      Shadow(color: Colors.black, blurRadius: 6),
      Shadow(color: Colors.black, offset: Offset(1, 1)),
    ],
  );

  /// Long or stacked lines shrink instead of covering more than half the picture, or, while the
  /// controls are up ([inset] > 0), instead of running under the play button in the middle.
  Widget _block(
    List<Widget> lines,
    BoxConstraints box,
    Alignment alignment,
    double inset,
  ) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: max(
            24,
            box.maxHeight * 0.5 - (inset > 0 ? inset + 34 : 0),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: SizedBox(
            width: max(1, box.maxWidth - 28),
            child: Column(
              key: const Key('subtitle-cue-stack'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: lines,
            ),
          ),
        ),
      );
}

/// A translated line; with [AppState.blurTranslation] it stays blurred until tapped.
class TranslationText extends StatelessWidget {
  const TranslationText({
    super.key,
    required this.state,
    required this.cueIndex,
    required this.text,
    required this.style,
    this.textAlign,
  });

  final AppState state;
  final int cueIndex;
  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final line = Text(text, textAlign: textAlign, style: style);
    if (!state.blurTranslation || state.revealedCues.contains(cueIndex)) {
      return line;
    }
    return Semantics(
      button: true,
      label: 'Tampilkan terjemahan',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => state.reveal(cueIndex),
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
          child: line,
        ),
      ),
    );
  }
}
