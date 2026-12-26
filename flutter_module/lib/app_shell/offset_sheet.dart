part of '../app_shell.dart';

/// `00:31,50` — fine enough to compare two offsets.
String formatFineTime(int ms) {
  final int safe = max(0, ms);
  return '${formatTime(safe)},${(safe % 1000 ~/ 10).toString().padLeft(2, '0')}';
}

String formatOffset(int ms) {
  final int size = ms.abs();
  final String sign = ms == 0 ? '' : (ms > 0 ? '+' : '−');
  return '$sign${size ~/ 1000},${(size % 1000 ~/ 10).toString().padLeft(2, '0')} dtk';
}

/// Shifts the subtitle against the sound while the video keeps playing above.
///
/// Everything reads from the state, so numbers, strip and picture move together.
class SubtitleOffsetSheet extends StatelessWidget {
  const SubtitleOffsetSheet({
    super.key,
    required this.state,
    this.playing,
    this.onTogglePlay,
  });

  final AppState state;
  final ValueListenable<bool>? playing;
  final VoidCallback? onTogglePlay;

  /// The line whose start is closest to the playhead; the previews talk about this one.
  static SubtitleCue? nearestCue(List<SubtitleCue> cues, int subtitleMs) {
    SubtitleCue? best;
    for (final SubtitleCue cue in cues) {
      if (best != null &&
          (cue.startMs - subtitleMs).abs() >=
              (best.startMs - subtitleMs).abs()) {
        if (cue.startMs > subtitleMs) break;
        continue;
      }
      best = cue;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[state, state.positionNotifier]),
    builder: (BuildContext context, _) {
      final HiyoriPalette palette = _paletteOf(context);
      final int offset = state.subtitleOffsetMs;
      final int position = max(0, state.positionNotifier.value);
      final SubtitleCue? cue = nearestCue(state.cues, position - offset);
      final TextStyle muted = TextStyle(
        fontSize: 12.5,
        color: palette.textMuted,
      );
      Widget step(int delta) {
        final int next = (offset + delta).clamp(-10000, 10000);
        final String amount = delta.abs() >= 1000
            ? '${delta.abs() ~/ 1000} dtk'
            : '${delta.abs()} ms';
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: OutlinedButton(
              key: Key('offset-$delta'),
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll<EdgeInsets>(
                  EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                ),
              ),
              onPressed: next == offset
                  ? null
                  : () => state.setSubtitleOffset(next),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  children: <Widget>[
                    Text(
                      '${delta > 0 ? '+' : '−'}$amount',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (cue != null)
                      Text(
                        'jadi ${formatFineTime(cue.startMs + next)}',
                        style: muted.copyWith(fontSize: 11.5),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            HiyoriSpace.md,
            0,
            HiyoriSpace.md,
            HiyoriSpace.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          formatOffset(offset),
                          key: const Key('offset-value'),
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        Text(switch (offset) {
                          0 => 'Subtitle memakai waktu aslinya',
                          > 0 => 'Subtitle muncul lebih lambat',
                          _ => 'Subtitle muncul lebih cepat',
                        }, style: muted),
                      ],
                    ),
                  ),
                  if (cue != null)
                    IconButton(
                      tooltip: 'Putar ulang baris ini',
                      onPressed: () => state.seekToCue(cue),
                      icon: const Icon(Icons.replay_rounded),
                    ),
                  if (playing != null)
                    ValueListenableBuilder<bool>(
                      valueListenable: playing!,
                      builder: (BuildContext context, bool on, _) => IconButton(
                        tooltip: on ? 'Jeda' : 'Putar',
                        onPressed: onTogglePlay,
                        icon: Icon(
                          on ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        ),
                      ),
                    ),
                  TextButton(
                    key: const Key('offset-reset'),
                    onPressed: offset == 0
                        ? null
                        : () => state.setSubtitleOffset(0),
                    child: const Text('Reset'),
                  ),
                ],
              ),
              const SizedBox(height: HiyoriSpace.sm),
              _OffsetStrip(state: state, position: position, nearest: cue),
              const SizedBox(height: HiyoriSpace.xs),
              Text(
                cue == null
                    ? 'Belum ada subtitle untuk digeser.'
                    : offset == 0
                    ? '「${cue.text.replaceAll('\n', ' ')}」 muncul di ${formatFineTime(cue.startMs)}'
                    : '「${cue.text.replaceAll('\n', ' ')}」 semula ${formatFineTime(cue.startMs)}, '
                          'sekarang ${formatFineTime(cue.startMs + offset)}',
                key: const Key('offset-line'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.textSecondary),
              ),
              const SizedBox(height: HiyoriSpace.sm),
              Row(
                children: <Widget>[
                  for (final int delta in const <int>[-1000, -100, 100, 1000])
                    step(delta),
                ],
              ),
              const SizedBox(height: HiyoriSpace.sm),
              FilledButton.tonal(
                key: const Key('offset-now'),
                // Further than the offset may reach: this is not the line being heard.
                onPressed: cue == null || (position - cue.startMs).abs() > 10000
                    ? null
                    : () => state.setSubtitleOffset(position - cue.startMs),
                child: Text(
                  'Baris ini terdengar sekarang (${formatFineTime(position)})',
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Eight seconds of the video around the playhead. Dragging the lines moves the subtitle.
class _OffsetStrip extends StatefulWidget {
  const _OffsetStrip({
    required this.state,
    required this.position,
    required this.nearest,
  });

  final AppState state;
  final int position;
  final SubtitleCue? nearest;

  @override
  State<_OffsetStrip> createState() => _OffsetStripState();
}

class _OffsetStripState extends State<_OffsetStrip> {
  static const int _window = 8000;
  double _dragged = 0;

  @override
  Widget build(BuildContext context) {
    final AppState state = widget.state;
    final HiyoriPalette palette = _paletteOf(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) => Semantics(
        slider: true,
        label: 'Geser subtitle',
        value: formatOffset(state.subtitleOffsetMs),
        increasedValue: formatOffset(state.subtitleOffsetMs + 100),
        decreasedValue: formatOffset(state.subtitleOffsetMs - 100),
        onIncrease: () => state.setSubtitleOffset(state.subtitleOffsetMs + 100),
        onDecrease: () => state.setSubtitleOffset(state.subtitleOffsetMs - 100),
        child: GestureDetector(
          key: const Key('offset-strip'),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) =>
              _dragged = state.subtitleOffsetMs.toDouble(),
          onHorizontalDragUpdate: (DragUpdateDetails drag) {
            _dragged += drag.delta.dx * _window / box.maxWidth;
            state.setSubtitleOffset((_dragged / 10).round() * 10, save: false);
          },
          onHorizontalDragEnd: (_) =>
              state.setSubtitleOffset(state.subtitleOffsetMs),
          child: ClipRRect(
            borderRadius: HiyoriRadius.buttonAll,
            child: CustomPaint(
              size: Size(box.maxWidth, 72),
              painter: _OffsetStripPainter(
                position: widget.position,
                window: _window,
                offset: state.subtitleOffsetMs,
                cues: state.cues,
                nearest: widget.nearest,
                palette: palette,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OffsetStripPainter extends CustomPainter {
  const _OffsetStripPainter({
    required this.position,
    required this.window,
    required this.offset,
    required this.cues,
    required this.nearest,
    required this.palette,
  });

  final int position;
  final int window;
  final int offset;
  final List<SubtitleCue> cues;
  final SubtitleCue? nearest;
  final HiyoriPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final int from = position - window ~/ 2;
    double x(int ms) => (ms - from) * size.width / window;
    void text(
      String value,
      double left,
      double top,
      Color color,
      double size,
      double width,
    ) {
      final TextPainter painter = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontSize: size,
            color: color,
            fontFamily: HiyoriType.family,
            fontFamilyFallback: HiyoriType.japaneseFallbacks,
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: max(0, width));
      painter.paint(canvas, Offset(left, top));
      painter.dispose();
    }

    canvas.drawRect(Offset.zero & size, Paint()..color = palette.surfaceSunken);
    final Paint hairline = Paint()..color = palette.border;
    for (int s = max(0, from ~/ 1000); s * 1000 <= from + window; s++) {
      canvas.drawRect(Rect.fromLTWH(x(s * 1000), 0, 1, size.height), hairline);
      if (s.isEven) {
        text(
          formatTime(s * 1000),
          x(s * 1000) + 4,
          52,
          palette.textMuted,
          11,
          48,
        );
      }
    }
    for (final SubtitleCue cue in cues) {
      final int start = cue.startMs + offset;
      if (start > from + window) break;
      if (cue.endMs + offset < from) continue;
      final bool on = identical(cue, nearest);
      final Rect bar = Rect.fromLTRB(
        x(start),
        10,
        max(x(start) + 6, x(cue.endMs + offset) - 2),
        44,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, const Radius.circular(HiyoriRadius.tag)),
        Paint()..color = on ? palette.accent : palette.borderStrong,
      );
      final double left = max(bar.left, 0) + 8;
      text(
        cue.text.replaceAll('\n', ' '),
        left,
        18,
        on ? palette.textOnAccent : palette.textPrimary,
        13,
        bar.right - left - 6,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2 - 1, 0, 2, size.height),
      Paint()..color = palette.danger,
    );
  }

  @override
  bool shouldRepaint(_OffsetStripPainter old) =>
      old.position != position ||
      old.offset != offset ||
      old.nearest != nearest ||
      old.cues != cues ||
      old.palette != palette;
}
